defmodule Litestream.TestHelpers do
  @moduledoc false

  import ExUnit.Assertions

  alias Exqlite.Sqlite3
  alias Litestream.Downloader
  alias Litestream.Exec

  @bin_key {__MODULE__, :litestream_bin}

  @doc """
  Downloads the default Litestream version into `tmp/` (once) and remembers its path.
  """
  def ensure_litestream_bin! do
    bin_dir = Path.expand("../../tmp/litestream/#{Downloader.default_version()}", __DIR__)
    File.mkdir_p!(bin_dir)

    bin_path =
      case Downloader.download(bin_dir) do
        {:ok, files, []} -> Enum.find(files, &String.ends_with?(&1, "litestream"))
        {:skip, path} -> path
        other -> raise "Could not download Litestream: #{inspect(other)}"
      end

    :persistent_term.put(@bin_key, bin_path)
    bin_path
  end

  @doc "The path of the Litestream binary that the tests use."
  def litestream_bin, do: :persistent_term.get(@bin_key)

  @doc """
  Defines a module that quacks like an Ecto Repo for the given database file.
  """
  def define_repo!(database) do
    module = Module.concat(Litestream.TestRepo, "Repo#{System.unique_integer([:positive])}")

    contents =
      quote do
        def config, do: [otp_app: :litestream, database: unquote(database)]
      end

    Module.create(module, contents, Macro.Env.location(__ENV__))
    module
  end

  @doc """
  Runs a Litestream command built by `Litestream.Config.command/4`, the same way the
  `Litestream` GenServer does (no shell, configuration over STDIN, cleared environment).
  Returns `{exit_status, output}`.
  """
  def run_litestream(command, timeout \\ 30_000) do
    case Exec.run(litestream_bin(), command, timeout, %{}) do
      {:ok, output} -> {0, output}
      {:error, {:exit_status, status, output}} -> {status, output}
      {:error, reason} -> flunk("Could not run Litestream: #{inspect(reason)}")
    end
  end

  @doc """
  Restores the replica of `database` described by `strategy` into a new file in
  `output_dir` with `Litestream.restore/1`. Returns `{:ok, path}` or `{:error, reason}`.
  """
  def restore(strategy, database, output_dir) do
    output = Path.join(output_dir, "restored-#{System.unique_integer([:positive])}.db")

    options = [
      repo: repo_for(database),
      strategy: strategy,
      bin_path: litestream_bin(),
      output: output,
      timeout: 30_000
    ]

    case Litestream.restore(options) do
      :ok -> {:ok, output}
      {:error, reason} -> {:error, reason}
    end
  end

  # One repo module per database (and test process), as restores are retried a lot
  defp repo_for(database) do
    key = {__MODULE__, :repo, database}

    with nil <- Process.get(key) do
      repo = define_repo!(database)
      Process.put(key, repo)
      repo
    end
  end

  @doc """
  Restores the replica until it holds `expected_rows`, or fails the test after `timeout`.
  """
  def assert_replicated(strategy, database, output_dir, expected_rows, timeout \\ 30_000) do
    deadline = System.monotonic_time(:millisecond) + timeout
    do_assert_replicated(strategy, database, output_dir, expected_rows, deadline)
  end

  defp do_assert_replicated(strategy, database, output_dir, expected_rows, deadline) do
    result =
      case restore(strategy, database, output_dir) do
        {:ok, path} -> {:rows, read_rows!(path)}
        {:error, reason} -> {:error, reason}
      end

    cond do
      result == {:rows, expected_rows} ->
        :ok

      System.monotonic_time(:millisecond) > deadline ->
        flunk("""
        The replica never caught up with the database.
        Expected rows: #{inspect(expected_rows)}
        Last restore:  #{inspect(result)}
        """)

      true ->
        Process.sleep(500)
        do_assert_replicated(strategy, database, output_dir, expected_rows, deadline)
    end
  end

  @doc "Creates a SQLite database in WAL mode with an `items` table."
  def create_db!(path) do
    with_conn(path, fn conn ->
      :ok = Sqlite3.execute(conn, "PRAGMA journal_mode = WAL")
      :ok = Sqlite3.execute(conn, "CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT NOT NULL)")
    end)
  end

  @doc "Inserts a row per name into the `items` table."
  def insert_rows!(path, names) do
    with_conn(path, fn conn ->
      {:ok, stmt} = Sqlite3.prepare(conn, "INSERT INTO items (name) VALUES (?1)")

      for name <- names do
        :ok = Sqlite3.bind(stmt, [name])
        :done = Sqlite3.step(conn, stmt)
        :ok = Sqlite3.reset(stmt)
      end

      :ok = Sqlite3.release(conn, stmt)
    end)
  end

  @doc "Reads the names in the `items` table, in insertion order."
  def read_rows!(path) do
    with_conn(path, fn conn ->
      {:ok, stmt} = Sqlite3.prepare(conn, "SELECT name FROM items ORDER BY id")
      {:ok, rows} = Sqlite3.fetch_all(conn, stmt)
      :ok = Sqlite3.release(conn, stmt)
      List.flatten(rows)
    end)
  end

  @doc "Deletes a SQLite database and its WAL and shared memory files."
  def delete_db!(path) do
    for file <- [path, path <> "-wal", path <> "-shm"], do: File.rm_rf!(file)
    :ok
  end

  defp with_conn(path, fun) do
    {:ok, conn} = Sqlite3.open(path)

    try do
      :ok = Sqlite3.execute(conn, "PRAGMA busy_timeout = 5000")
      fun.(conn)
    after
      Sqlite3.close(conn)
    end
  end
end
