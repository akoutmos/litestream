defmodule Litestream.StrategyValidationTest do
  # Hands the configuration of every strategy to the real Litestream binary
  # (`litestream databases -config -`), to make sure that Litestream parses it, knows
  # every key and picks the expected replica type. No network access is needed.
  use ExUnit.Case, async: true

  import Litestream.TestHelpers

  alias Litestream.Config
  alias Litestream.Strategy

  @moduletag :tmp_dir

  # A value that would break a hand written YAML document or a shell command
  @nasty ~s(p@ss"w\\o'rd: #1 $HOME ${HOME} `id` ; é)

  defp strategies(tmp_dir) do
    [
      {"abs",
       %Strategy.AzureBlobStorage{
         account_key: @nasty,
         storage_account: "account",
         container_name: "container",
         path: "/db"
       }},
      {"s3",
       %Strategy.BackblazeB2{
         bucket: "b",
         path: "db",
         endpoint: "s3.us-west-000.backblazeb2.com",
         access_key_id: "id",
         secret_access_key: @nasty
       }},
      {"s3",
       %Strategy.CloudflareR2{
         bucket: "b",
         path: "db",
         account_id: "account",
         access_key_id: "id",
         secret_access_key: @nasty
       }},
      {"s3",
       %Strategy.DigitalOceanSpaces{
         access_key_id: "id",
         secret_access_key: @nasty,
         space_name: "space",
         region: "nyc3",
         path: "db"
       }},
      {"s3", %Strategy.Filebase{bucket: "b", path: "db", access_key_id: "id", secret_access_key: @nasty}},
      {"gs",
       %Strategy.GoogleCloudStorage{
         credentials_file_path: Path.join(tmp_dir, "creds.json"),
         bucket: "b",
         path: "db"
       }},
      {"s3",
       %Strategy.LinodeObjectStorage{
         access_key_id: "id",
         secret_access_key: @nasty,
         bucket: "b",
         region: "us-east-1",
         path: "db"
       }},
      {"file", %Strategy.LocalFile{backup_path: Path.join(tmp_dir, "backup $HOME")}},
      {"s3",
       %Strategy.Minio{
         bucket: "b",
         path: "db",
         endpoint: "http://localhost:9000",
         access_key_id: "id",
         secret_access_key: @nasty,
         ca_file: Path.join(tmp_dir, "ca.pem")
       }},
      {"nats", %Strategy.NatsJetstream{url: "nats://localhost:4222", bucket: "b"}},
      {"s3",
       %Strategy.ObjectStorage{
         url: "s3://b/db?endpoint=http://localhost:9000&region=us-east-1",
         access_key_id: "id",
         secret_access_key: @nasty
       }},
      {"s3",
       %Strategy.ScalewayObjectStorage{
         bucket: "b",
         path: "db",
         region: "fr-par",
         access_key_id: "id",
         secret_access_key: @nasty
       }},
      {"sftp", %Strategy.SFTP{user: "me", password: @nasty, host: "localhost", port: 22, path: "db"}},
      {"s3",
       %Strategy.SupabaseStorage{
         access_key_id: "id",
         secret_access_key: @nasty,
         bucket: "b",
         path: "db",
         project_ref: "ref"
       }},
      {"s3", %Strategy.Tigris{access_key_id: "id", secret_access_key: @nasty, bucket: "b"}},
      {"s3",
       %Strategy.Tigris{
         access_key_id: "id",
         secret_access_key: @nasty,
         bucket: "b",
         path: "db",
         endpoint: "https://t3.storage.dev"
       }}
    ]
  end

  test "Litestream accepts the configuration of every strategy", %{tmp_dir: tmp_dir} do
    database = Path.join([tmp_dir, "dir with spaces", "app.db"])

    for {expected_type, strategy} <- strategies(tmp_dir) do
      assert {0, output} = run_litestream(Config.command(strategy, database, "databases"))
      refute output =~ "unrecognized", "#{inspect(strategy.__struct__)}: #{output}"

      assert [_header, row] = String.split(output, "\n", trim: true),
             "#{inspect(strategy.__struct__)}: #{output}"

      assert row =~ ~r/^#{Regex.escape(database)}\s+#{expected_type}$/, "#{inspect(strategy.__struct__)}: #{output}"
    end
  end

  test "Litestream accepts a Custom YAML configuration", %{tmp_dir: tmp_dir} do
    database = Path.join(tmp_dir, "app.db")

    yaml = """
    dbs:
      - path: "#{database}"
        replica:
          url: "file://#{tmp_dir}/backup"
    """

    assert {0, output} = run_litestream(Config.command(%Strategy.Custom{config: yaml}, database, "databases"))
    assert output =~ ~r/#{Regex.escape(database)}\s+file/
  end

  test "Litestream accepts a Custom configuration file", %{tmp_dir: tmp_dir} do
    database = Path.join(tmp_dir, "app.db")
    config_path = Path.join(tmp_dir, "litestream.yml")
    File.write!(config_path, "dbs:\n  - path: #{database}\n    replica:\n      url: file://#{tmp_dir}/backup\n")

    assert {0, output} =
             run_litestream(Config.command(%Strategy.Custom{config_path: config_path}, database, "databases"))

    assert output =~ ~r/#{Regex.escape(database)}\s+file/
  end
end
