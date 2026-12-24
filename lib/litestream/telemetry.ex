defmodule Litestream.Telemetry do
  @moduledoc """
  The [telemetry](https://hexdocs.pm/telemetry) events that this library emits. Use them to
  react when Litestream exits, for example by sending an alert or starting it again.

  This library doesn't log anything itself. `Litestream.DefaultLogger` turns these events into
  log messages.

  ## Events

  ### `[:litestream, :process, :start]`

  The Litestream process was started.

  Measurements:

    * `:system_time` - The system time when it started, in native time units.

  Metadata:

    * `:name` - The name of the `Litestream` GenServer. Pass it to functions like
      `Litestream.start_litestream/1`.
    * `:repo` - The Ecto Repo that manages the database.
    * `:database` - The path of the database.
    * `:os_pid` - The operating system's process ID of the Litestream process.

  ### `[:litestream, :process, :exit]`

  The Litestream process exited. It is not started again automatically.

  Measurements:

    * `:duration` - How long the process has been running, in native time units.

  Metadata: the same as for the start event, plus:

    * `:reason` - Why the process exited:
      * `:unexpected` - It exited by itself, or something outside of this library killed it.
        The database is not replicated until `Litestream.start_litestream/1` is called.
      * `:stopped` - It was stopped with `Litestream.stop_litestream/1`.
      * `:shutdown` - The `Litestream` GenServer is terminating, which stops the process too.
    * `:exit_status` - The exit code, or how the process was killed (see
      `t:Litestream.exit_status/0`). It is `nil` when the reason is `:shutdown`, as the
      GenServer doesn't wait for the process to exit.

  ### `[:litestream, :process, :noop]`

  `Litestream.start_litestream/1` was called while Litestream was running already, or
  `Litestream.stop_litestream/1` was called while it wasn't running.

  Measurements:

    * `:system_time` - The system time of the call, in native time units.

  Metadata: the same as for the start event (`:os_pid` is `nil` when Litestream isn't running),
  plus:

    * `:action` - The call that had no effect, `:start` or `:stop`.

  ### `[:litestream, :output]`

  Litestream wrote a line of output, which is how it logs. Litestream keeps running when it
  can't reach the storage that it replicates to, so these errors are only reported here (with
  `:error` as their `:level`) and not with an exit event.

  Measurements:

    * `:system_time` - The system time when the line was received, in native time units.

  Metadata:

    * `:line` - The line, without the newline at the end.
    * `:level` - The level that Litestream logged the line at: `:debug`, `:info`, `:warning` or
      `:error`.
    * `:stream` - Where the line was written to, `:stdout` or `:stderr`.
    * `:command` - `:replicate` for the process that the `Litestream` GenServer runs, or
      `:restore` for `Litestream.restore/1`.
    * `:name` - The name of the `Litestream` GenServer, or `nil` for `:restore`.
    * `:repo`, `:database` and `:os_pid` - The same as for the start event.

  ## Handlers run in the `Litestream` GenServer

  A handler must not call the functions of `Litestream` for the same GenServer, like
  `Litestream.start_litestream/1`. The GenServer would be calling itself, which fails, and
  telemetry detaches handlers that fail. Do that work in another process, like a `Task`.

  The output of `Litestream.restore/1` is the exception. Those handlers run in the process that
  called it.
  """

  @typedoc "Why the Litestream process exited."
  @type exit_reason :: :unexpected | :stopped | :shutdown

  @doc false
  @spec process_start(map()) :: :ok
  def process_start(metadata) do
    :telemetry.execute([:litestream, :process, :start], system_time(), metadata)
  end

  @doc false
  @spec process_exit(map(), integer(), exit_reason(), Litestream.exit_status() | nil) :: :ok
  def process_exit(metadata, started_at, reason, exit_status) do
    :telemetry.execute(
      [:litestream, :process, :exit],
      %{duration: System.monotonic_time() - started_at},
      Map.merge(metadata, %{reason: reason, exit_status: exit_status})
    )
  end

  @doc false
  @spec process_noop(map(), :start | :stop) :: :ok
  def process_noop(metadata, action) do
    :telemetry.execute([:litestream, :process, :noop], system_time(), Map.put(metadata, :action, action))
  end

  @doc false
  @spec output(map(), :stdout | :stderr, binary()) :: :ok
  def output(metadata, stream, output) do
    output
    |> String.split("\n", trim: true)
    |> Enum.each(fn line ->
      line_metadata = Map.merge(metadata, %{line: line, level: level(line, stream), stream: stream})
      :telemetry.execute([:litestream, :output], system_time(), line_metadata)
    end)
  end

  defp system_time, do: %{system_time: System.system_time()}

  # Litestream writes all of its logs (errors included) to stdout, so the level of each
  # line is taken from the line itself. Otherwise errors would be reported as info.
  defp level(line, stream) do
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
