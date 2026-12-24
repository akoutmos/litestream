defmodule Litestream do
  @moduledoc """
  This GenServer module allows you to run [Litestream](https://litestream.io/) via a port in the background
  so that you can easily backup your SQLite database to an object store, a separate local file, SFTP, etc.
  `restore/1` restores the database from those backups.

  The Litestream configuration is generated from the backup strategy and handed to the
  Litestream binary over STDIN, so credentials are never written to disk or passed as
  command line arguments.

  Nothing is logged unless you attach `Litestream.DefaultLogger`. See `Litestream.Telemetry` for
  the events that you can use to react to what Litestream does.
  """

  use GenServer,
    restart: :transient,
    shutdown: 15_000

  alias Litestream.Config
  alias Litestream.Downloader
  alias Litestream.Exec
  alias Litestream.Replicator
  alias Litestream.Telemetry

  @call_timeout 10_000

  @typedoc """
  How the Litestream process exited: its exit code, the signal that killed it, or the
  reason that the OS process went down otherwise.
  """
  @type exit_status :: non_neg_integer() | {:signal, atom() | integer()} | {:down, term()}

  @typedoc "The reasons that `restore/1` can fail with."
  @type restore_error ::
          :timeout
          | {:exit_status, exit_status(), output :: String.t()}
          | {:start_failed, term()}
          | {:download_failed, term()}
          | {:bin_path_not_found, Path.t()}

  @restore_options [
    :repo,
    :strategy,
    :name,
    :bin_path,
    :version,
    :output,
    :if_db_not_exists,
    :if_replica_exists,
    :timestamp,
    :txid,
    :integrity_check,
    timeout: :infinity
  ]

  # +--------------------------------------------------------------------+
  # |                 GenServer Public API Functions                     |
  # +--------------------------------------------------------------------+

  @doc """
  The `start_link/1` function is used to start the `Litestream` GenServer. After starting the GenServer, the process
  will download the Litestream binary and start it up to begin database replication. The `Litestream` GenServer
  expects a Keyword list with the following options:

  * `:repo` - The Ecto Repo that manages the SQLite database. REQUIRED
  * `:strategy` - The Litestream backup strategy you want to use. REQUIRED
  * `:name` - The name of the GenServer process. By default it is `Litestream`. OPTIONAL
  * `:bin_path` - If you already have access to the Litestream binary, provide the path via this
                  option so that you can skip the download step. The binary must be Litestream
                  0.5.19 or newer. OPTIONAL
  * `:version` - The version of Litestream that you want to download. Must be one of the versions
                 listed in `Litestream.Downloader`. OPTIONAL
  """
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    name = Keyword.get(opts, :name, __MODULE__)

    state = %{
      name: name,
      repo: Keyword.fetch!(opts, :repo),
      strategy: fetch_strategy!(opts),
      bin_path: Keyword.get(opts, :bin_path, :download),
      version: Keyword.get(opts, :version, Downloader.default_version())
    }

    GenServer.start_link(__MODULE__, state, name: name)
  end

  @doc """
  This function will return the status of the Litestream port with either a `:down` or
  `:running` atom.

  The GenServer keeps running when the Litestream process exits by itself, and the database is
  not replicated until `start_litestream/1` is called. See `Litestream.Telemetry` for the event
  that is emitted when that happens.
  """
  @spec status(GenServer.server()) :: :running | :down
  def status(name \\ __MODULE__) do
    GenServer.call(name, :status, @call_timeout)
  end

  @doc """
  This function will cleanly stop the Litestream process, but the GenServer will still be
  running.
  """
  @spec stop_litestream(GenServer.server()) :: :ok
  def stop_litestream(name \\ __MODULE__) do
    GenServer.call(name, :stop_litestream, @call_timeout)
  end

  @doc """
  This function will start the Litestream process, if it is not currently running. If it is
  already running, then this operation is effectively a no-op.
  """
  @spec start_litestream(GenServer.server()) :: :ok
  def start_litestream(name \\ __MODULE__) do
    GenServer.call(name, :start_litestream, @call_timeout)
  end

  @doc """
  Restores the SQLite database of the `:repo` from the backups that the `:strategy` points to,
  by running `litestream restore`. It runs in the calling process and returns once the restore
  has finished.

  It accepts the same options as `start_link/1` (`:name` is ignored), so you can pass it the
  same configuration, plus these options:

  * `:output` - Where to write the restored database. Defaults to the database path of the
                `:repo`. Litestream refuses to overwrite an existing database.
  * `:if_db_not_exists` - When `true`, return `:ok` without restoring anything if the database
                          already exists. Defaults to `false`.
  * `:if_replica_exists` - When `true`, return `:ok` without restoring anything if there are no
                           backups to restore from. Defaults to `false`.
  * `:timestamp` - Restore the database as it was at this point in time (a `DateTime` or an
                   RFC 3339 string). Defaults to the latest backup.
  * `:txid` - Restore the database up to and including this transaction ID (hex encoded).
  * `:integrity_check` - Check the restored database with `:quick` or `:full`. Defaults to
                         `:none`.
  * `:timeout` - How long to wait for the restore, in milliseconds. Litestream is killed when it
                 takes longer. Defaults to `:infinity`.

  A common use is restoring the database when the application starts on a fresh machine, before
  the Repo starts:

  ```elixir
  def start(_type, _args) do
    Litestream.DefaultLogger.attach()
    litestream_opts = Application.get_env(:my_app, Litestream)

    :ok = Litestream.restore(litestream_opts ++ [if_db_not_exists: true, if_replica_exists: true])

    children = [
      MyApp.Repo,
      {Litestream, litestream_opts},
      ...
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: MyApp.Supervisor)
  end
  ```

  Returns `:ok` on success. Returns `{:error, {:exit_status, status, output}}` when Litestream
  fails, where `output` is what Litestream logged.
  """
  @spec restore(keyword()) :: :ok | {:error, restore_error()}
  def restore(opts) do
    opts = Keyword.validate!(opts, @restore_options)
    strategy = fetch_strategy!(opts)
    repo_config = Keyword.fetch!(opts, :repo).config()
    database = Path.expand(Keyword.fetch!(repo_config, :database))
    command = Config.command(strategy, database, "restore", restore_args(opts, database))
    metadata = %{command: :restore, name: nil, repo: opts[:repo], database: database}

    with {:ok, bin_path} <-
           resolve_bin_path(
             Keyword.get(opts, :bin_path, :download),
             Keyword.fetch!(repo_config, :otp_app),
             Keyword.get(opts, :version, Downloader.default_version())
           ),
         {:ok, _output} <- Exec.run(bin_path, command, opts[:timeout], metadata) do
      :ok
    end
  end

  # +------------------------------------------------------------------+
  # |                 GenServer Callback Functions                     |
  # +------------------------------------------------------------------+

  @impl true
  def init(state) do
    repo_config = state.repo.config()
    otp_app = Keyword.fetch!(repo_config, :otp_app)
    database_file = Keyword.fetch!(repo_config, :database)

    # Make sure that the process traps exits so that we can cleanly shutdown the
    # Litestream replication process
    Process.flag(:trap_exit, true)

    updated_state =
      state
      |> Map.put(:otp_app, otp_app)
      |> Map.put(:database, database_file)
      |> Map.put(:processes, %{})
      |> clear_pids()

    if state.bin_path == :download do
      {:ok, updated_state, {:continue, :download_litestream}}
    else
      unless File.exists?(state.bin_path) do
        raise "The path to the Litestream binary does not exist: #{inspect(state.bin_path)}"
      end

      {:ok, updated_state, {:continue, :start_litestream}}
    end
  end

  @impl true
  def handle_continue(:download_litestream, %{otp_app: otp_app, version: version} = state) do
    case resolve_bin_path(:download, otp_app, version) do
      {:ok, bin_path} ->
        {:noreply, Map.put(state, :bin_path, bin_path), {:continue, :start_litestream}}

      {:error, reason} ->
        {:stop, {:litestream_download_failed, reason}, state}
    end
  end

  def handle_continue(:start_litestream, state) do
    command = Config.command(state.strategy, state.database, "replicate")

    case :exec.run_link(Exec.argv(state.bin_path, command), Exec.options(command)) do
      {:ok, port_pid, os_pid} ->
        :ok = Exec.send_config(os_pid, command)

        updated_state =
          state
          |> Map.put(:port_pid, port_pid)
          |> Map.put(:os_pid, os_pid)
          |> process_started(port_pid, os_pid)

        {:noreply, updated_state}

      {:error, reason} ->
        {:stop, {:litestream_start_failed, reason}, state}
    end
  end

  @impl true
  def handle_call(:status, _from, %{os_pid: os_pid} = state) do
    if running?(os_pid) do
      {:reply, :running, state}
    else
      {:reply, :down, state}
    end
  end

  def handle_call(:start_litestream, _from, %{os_pid: os_pid} = state) do
    if running?(os_pid) do
      :ok = Telemetry.process_noop(process_metadata(state, os_pid), :start)

      {:reply, :ok, state}
    else
      {:reply, :ok, state, {:continue, :start_litestream}}
    end
  end

  def handle_call(:stop_litestream, _from, %{port_pid: port_pid, os_pid: os_pid} = state) do
    if running?(os_pid) do
      :ok = :exec.kill(port_pid, :sigterm)

      {:reply, :ok, state |> put_in([:processes, port_pid, :exit_reason], :stopped) |> clear_pids()}
    else
      :ok = Telemetry.process_noop(process_metadata(state, nil), :stop)

      {:reply, :ok, state}
    end
  end

  @impl true
  def handle_info({:EXIT, port_pid, reason}, %{port_pid: port_pid} = state) do
    {:noreply, state |> process_exited(port_pid, reason) |> clear_pids()}
  end

  # An exit from a Litestream process that was already stopped (and possibly replaced by
  # a new one via start_litestream/1) must not clear the pids of the current process.
  def handle_info({:EXIT, old_port_pid, reason}, state) do
    {:noreply, process_exited(state, old_port_pid, reason)}
  end

  # The :EXIT message already covers this
  def handle_info({:DOWN, _os_pid, _process, _pid, _reason}, state) do
    {:noreply, state}
  end

  def handle_info({stream, os_pid, output}, state) when stream in [:stdout, :stderr] do
    :ok = state |> process_metadata(os_pid) |> Map.put(:command, :replicate) |> Telemetry.output(stream, output)

    {:noreply, state}
  end

  @impl true
  def terminate(_reason, state) do
    # Litestream is linked to this process, so it is stopped right after this. Nothing waits
    # for that, so its exit status is not known.
    Enum.each(state.processes, fn {_port_pid, process} ->
      Telemetry.process_exit(process.metadata, process.started_at, :shutdown, nil)
    end)
  end

  # +------------------------------------------------------------------+
  # |                   Private Helper Functions                       |
  # +------------------------------------------------------------------+
  defp fetch_strategy!(opts) do
    strategy = Keyword.fetch!(opts, :strategy)

    if Replicator.impl_for(strategy) == nil do
      raise ArgumentError,
            "expected :strategy to implement the Litestream.Replicator protocol, got: #{inspect(strategy)}"
    end

    strategy
  end

  # Returns the path of the Litestream binary, downloading it first when needed. Each version
  # gets its own directory so that upgrading this library (or changing the :version option)
  # never reuses a previously downloaded binary of another version.
  defp resolve_bin_path(:download, otp_app, version) do
    bin_dir = Path.join([:code.priv_dir(otp_app), "litestream", "bin", version])
    File.mkdir_p!(bin_dir)

    case Downloader.download(bin_dir, override_version: version) do
      {:ok, output_files, []} ->
        case Enum.find(output_files, &String.ends_with?(&1, "litestream")) do
          nil -> {:error, {:download_failed, {:binary_not_found, output_files}}}
          bin_path -> {:ok, bin_path}
        end

      {:skip, bin_path} ->
        {:ok, bin_path}

      other ->
        {:error, {:download_failed, other}}
    end
  end

  defp resolve_bin_path(bin_path, _otp_app, _version) do
    if File.exists?(bin_path) do
      {:ok, bin_path}
    else
      {:error, {:bin_path_not_found, bin_path}}
    end
  end

  defp restore_args(opts, database) do
    flags = [
      {"-if-db-not-exists", opts[:if_db_not_exists] == true},
      {"-if-replica-exists", opts[:if_replica_exists] == true}
    ]

    values = [
      {"-timestamp", timestamp(opts[:timestamp])},
      {"-txid", opts[:txid]},
      {"-integrity-check", integrity_check(opts[:integrity_check])},
      {"-o", opts[:output] && Path.expand(opts[:output])}
    ]

    for({flag, true} <- flags, do: flag) ++
      Enum.flat_map(values, fn
        {_flag, nil} -> []
        {flag, value} -> [flag, value]
      end) ++ [database]
  end

  defp timestamp(nil), do: nil
  defp timestamp(%DateTime{} = timestamp), do: DateTime.to_iso8601(timestamp)
  defp timestamp(timestamp) when is_binary(timestamp), do: timestamp

  defp timestamp(other) do
    raise ArgumentError, "expected :timestamp to be a DateTime or an RFC 3339 string, got: #{inspect(other)}"
  end

  defp integrity_check(nil), do: nil
  defp integrity_check(mode) when mode in [:none, :quick, :full], do: Atom.to_string(mode)

  defp integrity_check(other) do
    raise ArgumentError, "expected :integrity_check to be :none, :quick or :full, got: #{inspect(other)}"
  end

  # Keeps track of every Litestream process until it has exited. There can be more than one, as
  # a stopped process may still be shutting down when the next one is started.
  defp process_started(state, port_pid, os_pid) do
    metadata = process_metadata(state, os_pid)
    process = %{metadata: metadata, started_at: System.monotonic_time(), exit_reason: :unexpected}
    :ok = Telemetry.process_start(metadata)

    put_in(state, [:processes, port_pid], process)
  end

  defp process_exited(state, port_pid, reason) do
    {process, processes} = Map.pop(state.processes, port_pid)

    if process do
      :ok =
        Telemetry.process_exit(process.metadata, process.started_at, process.exit_reason, Exec.exit_status(reason))
    end

    %{state | processes: processes}
  end

  defp process_metadata(state, os_pid) do
    state |> Map.take([:name, :repo, :database]) |> Map.put(:os_pid, os_pid)
  end

  defp running?(nil), do: false
  defp running?(os_pid), do: os_pid in :exec.which_children()

  defp clear_pids(state) do
    state
    |> Map.put(:port_pid, nil)
    |> Map.put(:os_pid, nil)
  end
end
