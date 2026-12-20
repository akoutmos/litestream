defmodule Litestream.RestoreTest do
  use ExUnit.Case, async: false

  import Litestream.TestHelpers

  alias Litestream.Strategy.LocalFile
  alias Litestream.Strategy.Minio

  @moduletag :tmp_dir

  setup %{tmp_dir: tmp_dir} do
    dir = Path.join(tmp_dir, "my data & $HOME")
    File.mkdir_p!(dir)

    database = Path.join(dir, "app.db")
    create_db!(database)
    insert_rows!(database, ["one", "two"])

    strategy = %LocalFile{backup_path: Path.join(dir, "backup")}

    %{database: database, dir: dir, strategy: strategy, repo: define_repo!(database)}
  end

  # Replicates the database with the GenServer and stops it once the replica holds `rows`
  defp replicate!(ctx, rows) do
    start_supervised!({Litestream, repo: ctx.repo, strategy: ctx.strategy, bin_path: litestream_bin()})
    assert_replicated(ctx.strategy, ctx.database, ctx.tmp_dir, rows)
    :ok = stop_supervised(Litestream)
  end

  defp restore_options(ctx, extra) do
    [repo: ctx.repo, strategy: ctx.strategy, bin_path: litestream_bin()] ++ extra
  end

  test "restores the database to the path of the repo by default", ctx do
    replicate!(ctx, ["one", "two"])
    delete_db!(ctx.database)

    assert :ok = Litestream.restore(restore_options(ctx, []))
    assert read_rows!(ctx.database) == ["one", "two"]
  end

  test "restores the database to :output", ctx do
    replicate!(ctx, ["one", "two"])
    output = Path.join(ctx.tmp_dir, "elsewhere/restored.db")
    File.mkdir_p!(Path.dirname(output))

    assert :ok = Litestream.restore(restore_options(ctx, output: output, integrity_check: :quick))
    assert read_rows!(output) == ["one", "two"]
  end

  test "doesn't overwrite an existing database", ctx do
    replicate!(ctx, ["one", "two"])
    insert_rows!(ctx.database, ["only local"])

    assert {:error, {:exit_status, 1, output}} = Litestream.restore(restore_options(ctx, []))
    assert output =~ "already exists"

    assert :ok = Litestream.restore(restore_options(ctx, if_db_not_exists: true))
    assert read_rows!(ctx.database) == ["one", "two", "only local"]
  end

  test "can skip the restore when there are no backups", ctx do
    output = Path.join(ctx.tmp_dir, "restored.db")

    assert {:error, {:exit_status, 1, _output}} = Litestream.restore(restore_options(ctx, output: output))

    assert :ok = Litestream.restore(restore_options(ctx, output: output, if_replica_exists: true))
    refute File.exists?(output)
  end

  test "restores the database as it was at a point in time", ctx do
    start_supervised!({Litestream, repo: ctx.repo, strategy: ctx.strategy, bin_path: litestream_bin()})
    assert_replicated(ctx.strategy, ctx.database, ctx.tmp_dir, ["one", "two"])

    point_in_time = DateTime.utc_now()
    Process.sleep(1_100)

    insert_rows!(ctx.database, ["three"])
    assert_replicated(ctx.strategy, ctx.database, ctx.tmp_dir, ["one", "two", "three"])

    output = Path.join(ctx.tmp_dir, "point-in-time.db")
    assert :ok = Litestream.restore(restore_options(ctx, output: output, timestamp: point_in_time))
    assert read_rows!(output) == ["one", "two"]
  end

  test "accepts the same options as start_link/1", ctx do
    replicate!(ctx, ["one", "two"])
    delete_db!(ctx.database)

    options = [name: :some_name, version: Litestream.Downloader.default_version()]
    assert :ok = Litestream.restore(restore_options(ctx, options))
    assert read_rows!(ctx.database) == ["one", "two"]
  end

  test "kills Litestream when the restore takes longer than :timeout", ctx do
    # A server that accepts connections but never answers
    {:ok, socket} = :gen_tcp.listen(0, [:binary, active: false, backlog: 16, ip: {127, 0, 0, 1}])
    {:ok, port} = :inet.port(socket)

    strategy = %Minio{
      bucket: "bucket",
      path: "db",
      endpoint: "http://127.0.0.1:#{port}",
      access_key_id: "id",
      secret_access_key: "secret"
    }

    output = Path.join(ctx.tmp_dir, "restored.db")
    options = [repo: ctx.repo, strategy: strategy, bin_path: litestream_bin(), output: output, timeout: 1_000]

    assert {:error, :timeout} = Litestream.restore(options)
    refute File.exists?(output)
    refute_received {_stream, _os_pid, _data}
    refute_received {:DOWN, _os_pid, :process, _pid, _reason}
  end

  test "returns an error when the binary doesn't exist", ctx do
    bin_path = Path.join(ctx.tmp_dir, "nope/litestream")

    assert {:error, {:bin_path_not_found, ^bin_path}} =
             Litestream.restore(repo: ctx.repo, strategy: ctx.strategy, bin_path: bin_path)
  end

  test "rejects unknown and invalid options", ctx do
    assert_raise ArgumentError, ~r/unknown keys \[:if_db_not_exist\]/, fn ->
      Litestream.restore(restore_options(ctx, if_db_not_exist: true))
    end

    assert_raise ArgumentError, ~r/:integrity_check/, fn ->
      Litestream.restore(restore_options(ctx, integrity_check: :thorough))
    end

    assert_raise ArgumentError, ~r/:timestamp/, fn ->
      Litestream.restore(restore_options(ctx, timestamp: ~D[2026-01-01]))
    end

    assert_raise ArgumentError, ~r/Litestream.Replicator/, fn ->
      Litestream.restore(repo: ctx.repo, strategy: %{backup_path: "/tmp"})
    end
  end
end
