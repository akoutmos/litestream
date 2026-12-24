defmodule LitestreamTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog
  import Litestream.TestHelpers

  alias Litestream.Strategy.Custom
  alias Litestream.Strategy.LocalFile

  @moduletag :tmp_dir

  setup %{tmp_dir: tmp_dir} do
    # Spaces and shell metacharacters make sure that nothing goes through a shell
    dir = Path.join(tmp_dir, "my data & $HOME")
    File.mkdir_p!(dir)

    database = Path.join(dir, "app.db")
    create_db!(database)
    insert_rows!(database, ["one", "two"])

    %{database: database, dir: dir, name: :"litestream_#{System.unique_integer([:positive])}"}
  end

  defp start_litestream!(database, strategy, name) do
    start_supervised!(
      {Litestream, repo: define_repo!(database), strategy: strategy, bin_path: litestream_bin(), name: name}
    )
  end

  test "replicates the database and keeps replicating new writes", ctx do
    strategy = %LocalFile{backup_path: Path.join(ctx.dir, "backup")}
    start_litestream!(ctx.database, strategy, ctx.name)

    assert_replicated(strategy, ctx.database, ctx.tmp_dir, ["one", "two"])
    assert Litestream.status(ctx.name) == :running

    insert_rows!(ctx.database, ["three"])
    assert_replicated(strategy, ctx.database, ctx.tmp_dir, ["one", "two", "three"])

    # Litestream syncs once more when it is shut down cleanly with the GenServer
    insert_rows!(ctx.database, ["four"])
    :ok = stop_supervised(Litestream)
    assert_replicated(strategy, ctx.database, ctx.tmp_dir, ["one", "two", "three", "four"], 5_000)
  end

  test "can stop and restart the Litestream process", ctx do
    strategy = %LocalFile{backup_path: Path.join(ctx.dir, "backup")}
    start_litestream!(ctx.database, strategy, ctx.name)
    assert_replicated(strategy, ctx.database, ctx.tmp_dir, ["one", "two"])

    assert :ok = Litestream.stop_litestream(ctx.name)
    assert Litestream.status(ctx.name) == :down
    assert :ok = Litestream.stop_litestream(ctx.name)

    insert_rows!(ctx.database, ["written while stopped"])

    assert :ok = Litestream.start_litestream(ctx.name)
    assert Litestream.status(ctx.name) == :running
    assert :ok = Litestream.start_litestream(ctx.name)

    assert_replicated(strategy, ctx.database, ctx.tmp_dir, ["one", "two", "written while stopped"])
    assert Litestream.status(ctx.name) == :running
  end

  test "replicates with a Custom YAML configuration", ctx do
    backup_path = Path.join(ctx.dir, "custom backup")

    yaml = """
    dbs:
      - path: "#{ctx.database}"
        replica:
          type: file
          path: "#{backup_path}"
    """

    start_litestream!(ctx.database, %Custom{config: yaml}, ctx.name)

    assert_replicated(%LocalFile{backup_path: backup_path}, ctx.database, ctx.tmp_dir, ["one", "two"])
  end

  test "reports the Litestream process as down when it exits and logs why as an error", ctx do
    # Litestream refuses to replicate a path that is a directory
    strategy = %LocalFile{backup_path: Path.join(ctx.dir, "backup")}

    log =
      capture_log([level: :error], fn ->
        start_litestream!(ctx.dir, strategy, ctx.name)
        assert eventually(fn -> Litestream.status(ctx.name) == :down end)
      end)

    assert log =~ "database path is a directory"
  end

  test "logs an error when the Litestream process is killed, and can be started again", ctx do
    strategy = %LocalFile{backup_path: Path.join(ctx.dir, "backup")}
    pid = start_litestream!(ctx.database, strategy, ctx.name)
    assert_replicated(strategy, ctx.database, ctx.tmp_dir, ["one", "two"])

    log =
      capture_log([level: :error], fn ->
        :ok = :exec.kill(:sys.get_state(pid).os_pid, 9)
        assert eventually(fn -> :sys.get_state(pid).os_pid == nil end)
      end)

    assert log =~ "Litestream exited unexpectedly (killed by signal sigkill)"
    assert log =~ ctx.database
    assert Litestream.status(ctx.name) == :down

    insert_rows!(ctx.database, ["written while down"])
    assert :ok = Litestream.start_litestream(ctx.name)
    assert_replicated(strategy, ctx.database, ctx.tmp_dir, ["one", "two", "written while down"])
  end

  test "doesn't log an error when Litestream is stopped on purpose", ctx do
    strategy = %LocalFile{backup_path: Path.join(ctx.dir, "backup")}
    pid = start_litestream!(ctx.database, strategy, ctx.name)
    assert_replicated(strategy, ctx.database, ctx.tmp_dir, ["one", "two"])
    ref = Process.monitor(:sys.get_state(pid).port_pid)

    log =
      capture_log(fn ->
        assert :ok = Litestream.stop_litestream(ctx.name)
        assert_receive {:DOWN, ^ref, :process, _port_pid, _reason}, 10_000
        # Answered after the GenServer has handled the exit of the Litestream process
        assert Litestream.status(ctx.name) == :down
      end)

    assert log =~ "Litestream was stopped (exit code 0)"
    refute log =~ "exited unexpectedly"
  end

  test "rejects a strategy that doesn't implement the Replicator protocol", ctx do
    assert_raise ArgumentError, ~r/Litestream.Replicator/, fn ->
      Litestream.start_link(repo: define_repo!(ctx.database), strategy: %{backup_path: "/tmp"})
    end
  end

  defp eventually(fun, attempts \\ 50) do
    cond do
      fun.() ->
        true

      attempts == 0 ->
        false

      true ->
        Process.sleep(200)
        eventually(fun, attempts - 1)
    end
  end
end
