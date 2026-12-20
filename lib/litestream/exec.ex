defmodule Litestream.Exec do
  @moduledoc false

  # Runs the Litestream binary through erlexec. The binary is executed directly (never
  # through a shell), with a cleared environment, and the configuration is written to
  # its STDIN.

  require Logger

  alias Litestream.Config

  @type exit_status :: non_neg_integer() | {:signal, atom() | integer()} | {:down, term()}
  @type run_error ::
          :timeout
          | {:exit_status, exit_status(), output :: String.t()}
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
  Runs the command to completion and returns its combined output. Every line of output is
  logged as well. The process is killed if it doesn't exit within `timeout` milliseconds.
  """
  @spec run(Path.t(), Config.command(), timeout()) :: {:ok, String.t()} | {:error, run_error()}
  def run(bin_path, command, timeout) do
    case :exec.run(argv(bin_path, command), options(command)) do
      {:ok, _pid, os_pid} ->
        :ok = send_config(os_pid, command)
        await_exit(os_pid, [], deadline(timeout))

      {:error, reason} ->
        {:error, {:start_failed, reason}}
    end
  end

  @doc """
  Logs every line of output, at the level that Litestream gave it.
  """
  @spec log_output(:stdout | :stderr, binary()) :: :ok
  def log_output(stream, output) do
    output
    |> String.split("\n", trim: true)
    |> Enum.each(fn line -> Logger.log(log_level(line, stream), line) end)
  end

  defp await_exit(os_pid, output, deadline) do
    receive do
      {stream, ^os_pid, data} when stream in [:stdout, :stderr] ->
        log_output(stream, data)
        await_exit(os_pid, [output, data], deadline)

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

  defp exit_status(:normal), do: 0

  defp exit_status({:exit_status, status}) do
    case :exec.status(status) do
      {:status, code} -> code
      {:signal, signal, _core_dumped} -> {:signal, signal}
    end
  end

  defp exit_status(reason), do: {:down, reason}

  # Litestream writes all of its logs (errors included) to stdout, so the level of each
  # line is taken from the line itself. Otherwise errors would be logged as info.
  defp log_level(line, stream) do
    cond do
      line =~ "level=ERROR" or String.starts_with?(line, "Error:") -> :error
      line =~ "level=WARN" -> :warning
      line =~ "level=DEBUG" -> :debug
      line =~ "level=INFO" -> :info
      stream == :stderr -> :warning
      true -> :info
    end
  end
end
