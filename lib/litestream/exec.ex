defmodule Litestream.Exec do
  @moduledoc false

  # Runs the Litestream binary through erlexec. The binary is executed directly (never
  # through a shell), with a cleared environment, and the configuration is written to
  # its STDIN.

  alias Litestream.Config
  alias Litestream.Telemetry

  @type run_error ::
          :timeout
          | {:exit_status, Litestream.exit_status(), output :: String.t()}
          | {:start_failed, term()}

  @doc """
  The options for `:exec.run/2` and `:exec.run_link/2`. The calling process receives the
  output of the command and a `:DOWN` message when it exits.
  """
  @spec options(Config.command()) :: list()
  def options(%{stdin: stdin, env: env}) do
    [
      :monitor,
      {:env, [:clear | env]},
      {:kill_timeout, 10},
      :stdout,
      :stderr
      | if(stdin, do: [:stdin], else: [])
    ]
  end

  @doc """
  The argv for erlexec: the binary followed by the arguments of the command, as charlists.
  Passing a list (instead of a string) makes erlexec execute the binary directly instead
  of through a shell, so paths with spaces and special characters are passed untouched.
  """
  @spec argv(Path.t(), Config.command()) :: [charlist()]
  def argv(bin_path, %{args: args}), do: Enum.map([bin_path | args], &to_charlist/1)

  @doc """
  Writes the configuration of the command (if any) to the STDIN of the process and closes
  STDIN, as Litestream reads the configuration until EOF.
  """
  @spec send_config(non_neg_integer(), Config.command()) :: :ok
  def send_config(_os_pid, %{stdin: nil}), do: :ok

  def send_config(os_pid, %{stdin: stdin}) do
    :ok = :exec.send(os_pid, stdin)
    :exec.send(os_pid, :eof)
  end

  @doc """
  Runs the command to completion and returns its combined output. A telemetry event with the
  given metadata is emitted for every line of output as well. The process is killed if it
  doesn't exit within `timeout` milliseconds.
  """
  @spec run(Path.t(), Config.command(), timeout(), map()) :: {:ok, String.t()} | {:error, run_error()}
  def run(bin_path, command, timeout, metadata) do
    case :exec.run(argv(bin_path, command), options(command)) do
      {:ok, _pid, os_pid} ->
        :ok = send_config(os_pid, command)
        await_exit(os_pid, [], deadline(timeout), Map.put(metadata, :os_pid, os_pid))

      {:error, reason} ->
        {:error, {:start_failed, reason}}
    end
  end

  @doc """
  Turns the exit reason that erlexec reports for a process into its exit code or the signal
  that killed it.
  """
  @spec exit_status(term()) :: Litestream.exit_status()
  def exit_status(:normal), do: 0

  def exit_status({:exit_status, status}) do
    case :exec.status(status) do
      {:status, code} -> code
      {:signal, signal, _core_dumped} -> {:signal, signal}
    end
  end

  def exit_status(reason), do: {:down, reason}

  defp await_exit(os_pid, output, deadline, metadata) do
    receive do
      {stream, ^os_pid, data} when stream in [:stdout, :stderr] ->
        :ok = Telemetry.output(metadata, stream, data)
        await_exit(os_pid, [output, data], deadline, metadata)

      {:DOWN, ^os_pid, :process, _pid, reason} ->
        case exit_status(reason) do
          0 -> {:ok, IO.iodata_to_binary(output)}
          status -> {:error, {:exit_status, status, IO.iodata_to_binary(output)}}
        end
    after
      remaining(deadline) ->
        _ = :exec.kill(os_pid, 9)
        flush(os_pid)
        {:error, :timeout}
    end
  end

  # Waits for the killed process to go down, so that no messages about it are left behind
  # in the mailbox of the caller
  defp flush(os_pid) do
    receive do
      {stream, ^os_pid, _data} when stream in [:stdout, :stderr] -> flush(os_pid)
      {:DOWN, ^os_pid, :process, _pid, _reason} -> :ok
    after
      5_000 -> :ok
    end
  end

  defp deadline(:infinity), do: :infinity
  defp deadline(timeout), do: System.monotonic_time(:millisecond) + timeout

  defp remaining(:infinity), do: :infinity
  defp remaining(deadline), do: max(deadline - System.monotonic_time(:millisecond), 0)
end
