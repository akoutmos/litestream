defmodule Litestream.S3Test do
  # Replicates to and restores from a real S3 compatible server. These tests only run when
  # LITESTREAM_TEST_S3_ENDPOINT is set. The bucket must already exist.
  #
  #   LITESTREAM_TEST_S3_ENDPOINT           e.g. https://127.0.0.1:9297
  #   LITESTREAM_TEST_S3_BUCKET             defaults to "litestream-test"
  #   LITESTREAM_TEST_S3_REGION             defaults to "us-east-1"
  #   LITESTREAM_TEST_S3_ACCESS_KEY_ID
  #   LITESTREAM_TEST_S3_SECRET_ACCESS_KEY
  #   LITESTREAM_TEST_S3_CA_FILE            optional, a CA certificate (PEM) for HTTPS endpoints
  use ExUnit.Case, async: false

  import Litestream.TestHelpers

  alias Litestream.Strategy.Minio
  alias Litestream.Strategy.ObjectStorage

  @moduletag :s3
  @moduletag :tmp_dir

  setup %{tmp_dir: tmp_dir} do
    database = Path.join(tmp_dir, "app.db")
    create_db!(database)
    insert_rows!(database, ["one", "two"])

    s3 = %{
      endpoint: System.fetch_env!("LITESTREAM_TEST_S3_ENDPOINT"),
      bucket: env("BUCKET", "litestream-test"),
      region: env("REGION", "us-east-1"),
      access_key_id: env("ACCESS_KEY_ID", "test"),
      secret_access_key: env("SECRET_ACCESS_KEY", "test"),
      ca_file: env("CA_FILE", nil)
    }

    # Every test replicates to its own prefix, so tests never see each other's files
    prefix = "litestream-elixir/#{System.system_time(:millisecond)}-#{System.unique_integer([:positive])}"

    %{database: database, s3: s3, prefix: prefix}
  end

  test "replicates with the Minio strategy (endpoint and credentials in the configuration)", ctx do
    strategy = %Minio{
      bucket: ctx.s3.bucket,
      path: "#{ctx.prefix}/minio",
      endpoint: ctx.s3.endpoint,
      access_key_id: ctx.s3.access_key_id,
      secret_access_key: ctx.s3.secret_access_key,
      ca_file: ctx.s3.ca_file
    }

    replicate_and_restore(strategy, ctx)
  end

  test "replicates with the ObjectStorage strategy (replica URL)", ctx do
    query =
      [endpoint: ctx.s3.endpoint, region: ctx.s3.region, forcePathStyle: "true"]
      |> then(fn query -> if ctx.s3.ca_file, do: query ++ ["ca-file": ctx.s3.ca_file], else: query end)
      |> URI.encode_query()

    strategy = %ObjectStorage{
      url: "s3://#{ctx.s3.bucket}/#{ctx.prefix}/object-storage?#{query}",
      access_key_id: ctx.s3.access_key_id,
      secret_access_key: ctx.s3.secret_access_key
    }

    replicate_and_restore(strategy, ctx)
  end

  defp replicate_and_restore(strategy, ctx) do
    name = :"litestream_#{System.unique_integer([:positive])}"

    start_supervised!(
      {Litestream, repo: define_repo!(ctx.database), strategy: strategy, bin_path: litestream_bin(), name: name}
    )

    assert_replicated(strategy, ctx.database, ctx.tmp_dir, ["one", "two"])

    insert_rows!(ctx.database, ["three"])
    assert_replicated(strategy, ctx.database, ctx.tmp_dir, ["one", "two", "three"])

    # Writes made right before a clean shutdown must reach the replica as well
    insert_rows!(ctx.database, ["four"])
    :ok = stop_supervised(Litestream)
    assert_replicated(strategy, ctx.database, ctx.tmp_dir, ["one", "two", "three", "four"], 5_000)
  end

  defp env(name, default) do
    case System.get_env("LITESTREAM_TEST_S3_" <> name) do
      value when value in [nil, ""] -> default
      value -> value
    end
  end
end
