defmodule Litestream.DefaultLogger do
  @moduledoc """
  Logs what this library and Litestream are doing, based on the events in
  `Litestream.Telemetry`.

  Nothing is logged until you attach it, **including errors**. Do that in your
  `application.ex`, before the supervision tree starts and before you call
  `Litestream.restore/1`:

  ```elixir
  def start(_type, _args) do
    Litestream.DefaultLogger.attach()

    children = [
      MyApp.Repo,
      {Litestream, Application.get_env(:my_app, Litestream)},
      ...
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: MyApp.Supervisor)
  end
  ```

  ## What is logged

  | Event                                                              | Level                         |
  | ------------------------------------------------------------------ | ----------------------------- |
  | Litestream was started                                             | info                          |
  | Litestream exited unexpectedly                                     | error                         |
  | Litestream was stopped, or stops because the GenServer terminates  | info                          |
  | A call to start or stop Litestream had no effect                   | info                          |
  | A line of output from Litestream                                   | the level that Litestream set |

  All of the messages are logged by this module, so you can set its level separately from the
  rest of your application. For example, to leave out everything below a warning:

  ```elixir
  Logger.put_module_level(Litestream.DefaultLogger, :warning)
  ```

  The library that downloads the Litestream binary (`octo_fetch`) logs its downloads itself, with
  or without this logger.
  """

  require Logger

  @handler_id "litestream-default-logger"

  @events [
    [:litestream, :process, :start],
    [:litestream, :process, :exit],
    [:litestream, :process, :noop],
    [:litestream, :output]
  ]

  @doc """
  Starts logging. Returns `{:error, :already_exists}` if the logger is attached already.
  """
  @spec attach() :: :ok | {:error, :already_exists}
  def attach do
    :telemetry.attach_many(@handler_id, @events, &__MODULE__.handle_event/4, nil)
  end

  @doc """
  Stops logging. Returns `{:error, :not_found}` if the logger isn't attached.
  """
  @spec detach() :: :ok | {:error, :not_found}
  def detach do
    :telemetry.detach(@handler_id)
  end

  @doc false
  @spec handle_event([atom()], map(), map(), term()) :: :ok
  def handle_event([:litestream, :process, :start], _measurements, metadata, _config) do
    Logger.info("Litestream started replicating #{metadata.database}")
  end

  def handle_event([:litestream, :process, :exit], _measurements, %{reason: :unexpected} = metadata, _config) do
    Logger.error(
      "Litestream exited unexpectedly (#{describe(metadata.exit_status)}) and is no longer replicating " <>
        "#{metadata.database}. Call Litestream.start_litestream/1 to start it again."
    )
  end

  def handle_event([:litestream, :process, :exit], _measurements, %{reason: :stopped} = metadata, _config) do
    Logger.info(
      "Litestream was stopped (#{describe(metadata.exit_status)}) and no longer replicates #{metadata.database}"
    )
  end

  def handle_event([:litestream, :process, :exit], _measurements, %{reason: :shutdown} = metadata, _config) do
    Logger.info("Litestream is shutting down and no longer replicates #{metadata.database}")
  end

  def handle_event([:litestream, :process, :noop], _measurements, %{action: :start} = metadata, _config) do
    Logger.info("Litestream is already replicating #{metadata.database}")
  end

  def handle_event([:litestream, :process, :noop], _measurements, %{action: :stop} = metadata, _config) do
    Logger.info("Litestream is not running, so there is nothing to stop for #{metadata.database}")
  end

  def handle_event([:litestream, :output], _measurements, %{level: level, line: line}, _config) do
    Logger.log(level, line)
  end

  defp describe({:signal, signal}), do: "killed by signal #{signal}"
  defp describe({:down, reason}), do: inspect(reason)
  defp describe(code), do: "exit code #{code}"
end
