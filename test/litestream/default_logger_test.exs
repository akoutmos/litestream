defmodule Litestream.DefaultLoggerTest do
  # The default logger is attached in test_helper.exs
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog
  import Litestream.TestHelpers

  alias Litestream.DefaultLogger
  alias Litestream.Strategy.LocalFile
  alias Litestream.Telemetry

  require Logger

  @metadata %{name: Litestream, repo: MyApp.Repo, database: "/data/app.db", os_pid: 123}

  defp log_of(fun), do: capture_log([format: "[$level] $message\n", colors: [enabled: false]], fun)

  defp exit_log(reason, exit_status) do
    log_of(fn -> Telemetry.process_exit(@metadata, System.monotonic_time(), reason, exit_status) end)
  end

  test "can be attached once, and detached" do
    assert DefaultLogger.attach() == {:error, :already_exists}
    assert DefaultLogger.detach() == :ok
    assert DefaultLogger.detach() == {:error, :not_found}
    assert DefaultLogger.attach() == :ok
  end

  test "logs when Litestream starts" do
    assert log_of(fn -> Telemetry.process_start(@metadata) end) ==
             "[info] Litestream started replicating /data/app.db\n"
  end

  test "logs an unexpected exit as an error, and says why Litestream exited" do
    assert exit_log(:unexpected, 1) ==
             "[error] Litestream exited unexpectedly (exit code 1) and is no longer replicating /data/app.db. " <>
               "Call Litestream.start_litestream/1 to start it again.\n"

    assert exit_log(:unexpected, {:signal, :sigkill}) =~
             "[error] Litestream exited unexpectedly (killed by signal sigkill)"

    assert exit_log(:unexpected, {:signal, 64}) =~ "(killed by signal 64)"
    assert exit_log(:unexpected, {:down, {:owner_died, :oops}}) =~ "({:owner_died, :oops})"
  end

  test "logs exits that were asked for as info" do
    assert exit_log(:stopped, 0) ==
             "[info] Litestream was stopped (exit code 0) and no longer replicates /data/app.db\n"

    assert exit_log(:shutdown, nil) ==
             "[info] Litestream is shutting down and no longer replicates /data/app.db\n"
  end

  test "logs calls that have no effect" do
    assert log_of(fn -> Telemetry.process_noop(@metadata, :start) end) ==
             "[info] Litestream is already replicating /data/app.db\n"

    assert log_of(fn -> Telemetry.process_noop(@metadata, :stop) end) ==
             "[info] Litestream is not running, so there is nothing to stop for /data/app.db\n"
  end

  test "logs every line of output at the level that Litestream gave it" do
    output = """
    time=2026-12-22T12:00:00Z level=DEBUG msg=a
    time=2026-12-22T12:00:00Z level=INFO msg=b
    time=2026-12-22T12:00:00Z level=WARN msg=c

    time=2026-12-22T12:00:00Z level=ERROR msg=d
    Error: e
    f
    """

    assert log_of(fn -> Telemetry.output(@metadata, :stdout, output) end) == """
           [debug] time=2026-12-22T12:00:00Z level=DEBUG msg=a
           [info] time=2026-12-22T12:00:00Z level=INFO msg=b
           [warning] time=2026-12-22T12:00:00Z level=WARN msg=c
           [error] time=2026-12-22T12:00:00Z level=ERROR msg=d
           [error] Error: e
           [info] f
           """

    assert log_of(fn -> Telemetry.output(@metadata, :stderr, "panic: oh no") end) == "[warning] panic: oh no\n"
  end

  test "its level can be set separately with Logger.put_module_level/2" do
    :ok = Logger.put_module_level(DefaultLogger, :warning)
    on_exit(fn -> Logger.delete_module_level(DefaultLogger) end)

    log =
      log_of(fn ->
        Telemetry.process_start(@metadata)
        Telemetry.process_exit(@metadata, System.monotonic_time(), :unexpected, 1)
        Logger.info("from the application")
      end)

    refute log =~ "started replicating"
    assert log =~ "exited unexpectedly"
    assert log =~ "from the application"
  end

  @tag :tmp_dir
  test "nothing is logged when it isn't attached", %{tmp_dir: tmp_dir} do
    :ok = DefaultLogger.detach()
    on_exit(fn -> DefaultLogger.attach() end)

    database = Path.join(tmp_dir, "app.db")
    create_db!(database)
    insert_rows!(database, ["one"])

    name = :"litestream_#{System.unique_integer([:positive])}"
    strategy = %LocalFile{backup_path: Path.join(tmp_dir, "backup")}
    options = [repo: define_repo!(database), strategy: strategy, bin_path: litestream_bin(), name: name]

    log =
      capture_log(fn ->
        # Fails, as there is no backup yet
        assert {:error, {:exit_status, 1, _output}} = Litestream.restore(options)

        pid = start_supervised!({Litestream, options})
        assert_replicated(strategy, database, tmp_dir, ["one"])
        :ok = Litestream.start_litestream(name)
        :ok = Litestream.stop_litestream(name)
        :ok = Litestream.stop_litestream(name)
        :ok = Litestream.start_litestream(name)
        %{port_pid: port_pid, os_pid: os_pid} = :sys.get_state(pid)
        ref = Process.monitor(port_pid)
        :ok = :exec.kill(os_pid, 9)
        assert_receive {:DOWN, ^ref, :process, _port_pid, _reason}, 10_000
        assert Litestream.status(name) == :down
        :ok = stop_supervised(Litestream)
      end)

    assert log == ""
  end
end
