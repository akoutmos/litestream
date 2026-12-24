defmodule Litestream.TelemetryTest do
  use ExUnit.Case, async: false

  import Litestream.TestHelpers

  alias Litestream.Strategy.LocalFile
  alias Litestream.Strategy.Minio

  @moduletag :tmp_dir

  @start [:litestream, :process, :start]
  @exit [:litestream, :process, :exit]
  @noop [:litestream, :process, :noop]
  @output [:litestream, :output]

  setup %{tmp_dir: tmp_dir} do
    database = Path.join(tmp_dir, "app.db")
    create_db!(database)

    ref = :telemetry_test.attach_event_handlers(self(), [@start, @exit, @noop, @output])
    on_exit(fn -> :telemetry.detach(ref) end)

    %{
      ref: ref,
      name: :"litestream_#{System.unique_integer([:positive])}",
      repo: define_repo!(database),
      database: database,
      strategy: %LocalFile{backup_path: Path.join(tmp_dir, "backup")}
    }
  end

  defp start_litestream!(ctx) do
    start_supervised!(
      {Litestream, repo: ctx.repo, strategy: ctx.strategy, bin_path: litestream_bin(), name: ctx.name},
      restart: :temporary
    )
  end

  # Waits for the start event and returns the OS pid of the Litestream process
  defp assert_started(%{ref: ref, name: name, repo: repo, database: database}) do
    assert_receive {@start, ^ref, %{system_time: system_time}, metadata}, 10_000
    assert %{name: ^name, repo: ^repo, database: ^database, os_pid: os_pid} = metadata
    assert is_integer(system_time)
    assert os_pid in :exec.which_children()

    os_pid
  end

  test "emits an unexpected exit when the process is killed", ctx do
    %{ref: ref, name: name, repo: repo, database: database} = ctx
    start_litestream!(ctx)
    os_pid = assert_started(ctx)

    :ok = :exec.kill(os_pid, 9)

    assert_receive {@exit, ^ref, %{duration: duration}, metadata}, 10_000
    assert duration > 0

    assert metadata == %{
             name: name,
             repo: repo,
             database: database,
             os_pid: os_pid,
             reason: :unexpected,
             exit_status: {:signal, :sigkill}
           }

    # Only once per process, also when the GenServer stops later on
    :ok = stop_supervised(Litestream)
    refute_received {@exit, ^ref, _measurements, _metadata}
  end

  test "emits an unexpected exit with the exit code when Litestream fails", %{ref: ref} = ctx do
    # Litestream refuses to replicate a path that is a directory
    start_litestream!(%{ctx | repo: define_repo!(ctx.tmp_dir)})

    assert_receive {@exit, ^ref, _measurements, %{reason: :unexpected, exit_status: 1}}, 10_000
  end

  test "tells processes that were stopped on purpose apart", %{ref: ref} = ctx do
    insert_rows!(ctx.database, ["one"])
    start_litestream!(ctx)
    first = assert_started(ctx)

    # Litestream only exits with 0 once it is up and running
    assert_replicated(ctx.strategy, ctx.database, ctx.tmp_dir, ["one"])

    # The first process may still be shutting down when the second one starts
    :ok = Litestream.stop_litestream(ctx.name)
    :ok = Litestream.start_litestream(ctx.name)
    second = assert_started(ctx)
    assert_receive {@exit, ^ref, _measurements, %{os_pid: ^first, reason: :stopped, exit_status: 0}}, 15_000

    :ok = :exec.kill(second, 9)
    assert_receive {@exit, ^ref, _measurements, %{os_pid: ^second, reason: :unexpected}}, 10_000
  end

  test "emits a shutdown when the GenServer is terminated", %{ref: ref} = ctx do
    start_litestream!(ctx)
    os_pid = assert_started(ctx)

    :ok = stop_supervised(Litestream)
    assert_received {@exit, ^ref, %{duration: _}, %{os_pid: ^os_pid, reason: :shutdown, exit_status: nil}}
  end

  test "emits an event when starting or stopping has no effect", ctx do
    %{ref: ref, name: name, repo: repo, database: database} = ctx
    insert_rows!(ctx.database, ["one"])
    start_litestream!(ctx)
    os_pid = assert_started(ctx)
    assert_replicated(ctx.strategy, ctx.database, ctx.tmp_dir, ["one"])

    :ok = Litestream.start_litestream(name)
    assert_received {@noop, ^ref, %{system_time: _}, metadata}
    assert metadata == %{name: name, repo: repo, database: database, os_pid: os_pid, action: :start}

    :ok = Litestream.stop_litestream(name)
    refute_received {@noop, ^ref, _measurements, _metadata}

    :ok = Litestream.stop_litestream(name)
    assert_received {@noop, ^ref, %{system_time: _}, metadata}
    assert metadata == %{name: name, repo: repo, database: database, os_pid: nil, action: :stop}
  end

  test "emits every line that Litestream logs while replicating", ctx do
    %{ref: ref, name: name, repo: repo, database: database} = ctx
    start_litestream!(ctx)
    os_pid = assert_started(ctx)

    assert_receive {@output, ^ref, %{system_time: _}, %{line: line} = metadata}, 10_000
    refute line =~ "\n"

    assert Map.delete(metadata, :line) == %{
             name: name,
             repo: repo,
             database: database,
             os_pid: os_pid,
             command: :replicate,
             level: :info,
             stream: :stdout
           }
  end

  test "emits the errors that Litestream logs while it keeps running", %{ref: ref} = ctx do
    # Nothing listens on this port, so Litestream can't upload anything
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :ok = :gen_tcp.close(socket)

    strategy = %Minio{
      bucket: "bucket",
      path: "db",
      endpoint: "http://127.0.0.1:#{port}",
      access_key_id: "id",
      secret_access_key: "secret"
    }

    insert_rows!(ctx.database, ["one"])
    start_litestream!(%{ctx | strategy: strategy})

    assert_receive {@output, ^ref, _measurements, %{level: :error, line: line, command: :replicate}}, 30_000
    assert line =~ "connection refused"
    assert Litestream.status(ctx.name) == :running
    refute_received {@exit, ^ref, _measurements, _metadata}
  end

  test "emits every line that Litestream logs while restoring", %{ref: ref, repo: repo, database: database} = ctx do
    options = [repo: repo, strategy: ctx.strategy, bin_path: litestream_bin(), output: Path.join(ctx.tmp_dir, "out.db")]
    assert {:error, {:exit_status, 1, output}} = Litestream.restore(options)

    # The handlers run in this process, so the events are here already
    assert_received {@output, ^ref, _measurements, %{level: :error} = metadata}
    assert %{command: :restore, name: nil, repo: ^repo, database: ^database, os_pid: os_pid} = metadata
    assert is_integer(os_pid)
    assert output =~ metadata.line

    # Restoring isn't replicating, so it doesn't have these events
    refute_received {@start, ^ref, _measurements, _metadata}
    refute_received {@exit, ^ref, _measurements, _metadata}
  end

  test "a handler can start Litestream again from another process", %{ref: ref} = ctx do
    handler = "restart-#{ctx.name}"

    :ok =
      :telemetry.attach(
        handler,
        @exit,
        fn
          _event, _measurements, %{reason: :unexpected, name: name}, _config ->
            Task.start(fn -> Litestream.start_litestream(name) end)

          _event, _measurements, _metadata, _config ->
            :ok
        end,
        nil
      )

    on_exit(fn -> :telemetry.detach(handler) end)

    start_litestream!(ctx)
    first = assert_started(ctx)
    :ok = :exec.kill(first, 9)

    assert_receive {@exit, ^ref, _measurements, %{os_pid: ^first}}, 10_000
    assert assert_started(ctx) != first
    assert Litestream.status(ctx.name) == :running
  end
end
