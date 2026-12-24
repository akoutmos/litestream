defmodule Litestream.StrategyTest do
  use ExUnit.Case, async: true

  alias Litestream.Replicator
  alias Litestream.Strategy

  defp settings(strategy) do
    assert {:replica, settings} = Replicator.config(strategy)
    Map.new(settings)
  end

  test "AzureBlobStorage keeps writing to the path it used with replica URLs" do
    strategy = %Strategy.AzureBlobStorage{
      account_key: "key",
      storage_account: "account",
      container_name: "container",
      path: "/my_app/db"
    }

    assert %{
             "type" => "abs",
             "account-name" => "account",
             "account-key" => "key",
             "bucket" => "container",
             "path" => "my_app/db"
           } = settings(strategy)

    assert Replicator.env_vars(strategy) == []
  end

  test "DigitalOceanSpaces uses the regional endpoint with virtual-host addressing" do
    strategy = %Strategy.DigitalOceanSpaces{
      access_key_id: "id",
      secret_access_key: "secret",
      space_name: "my-space",
      region: "nyc3",
      path: "db"
    }

    assert %{
             "type" => "s3",
             "bucket" => "my-space",
             "path" => "db",
             "endpoint" => "https://nyc3.digitaloceanspaces.com",
             "region" => "nyc3",
             "force-path-style" => false,
             "access-key-id" => "id",
             "secret-access-key" => "secret"
           } = settings(strategy)
  end

  test "LinodeObjectStorage uses the Linode endpoint and the bucket name" do
    strategy = %Strategy.LinodeObjectStorage{
      access_key_id: "id",
      secret_access_key: "secret",
      bucket: "my-bucket",
      region: "us-east-1",
      path: "/db"
    }

    assert %{
             "bucket" => "my-bucket",
             "path" => "db",
             "endpoint" => "us-east-1.linodeobjects.com",
             "region" => "us-east-1"
           } = settings(strategy)
  end

  test "SupabaseStorage uses the project's storage endpoint" do
    strategy = %Strategy.SupabaseStorage{
      access_key_id: "id",
      secret_access_key: "secret",
      bucket: "my-bucket",
      path: "db",
      project_ref: "abcdefgh"
    }

    assert %{
             "bucket" => "my-bucket",
             "endpoint" => "abcdefgh.supabase.co/storage/v1/s3"
           } = settings(strategy)
  end

  test "Tigris uses the Tigris endpoint" do
    strategy = %Strategy.Tigris{access_key_id: "id", secret_access_key: "secret", bucket: "my-bucket"}

    assert %{
             "type" => "s3",
             "bucket" => "my-bucket",
             "path" => nil,
             "endpoint" => "fly.storage.tigris.dev",
             "region" => "auto"
           } = settings(strategy)
  end

  test "Tigris accepts a path and another endpoint" do
    strategy = %Strategy.Tigris{
      access_key_id: "id",
      secret_access_key: "secret",
      bucket: "my-bucket",
      path: "/my_app/db",
      endpoint: "t3.storage.dev"
    }

    assert %{"path" => "my_app/db", "endpoint" => "t3.storage.dev", "region" => "auto"} = settings(strategy)
  end

  test "SFTP passes the password in the configuration rather than in a URL" do
    strategy = %Strategy.SFTP{user: "me", password: "p@ss:w/rd#1", host: "example.com", port: 2222, path: "backups"}

    assert %{
             "type" => "sftp",
             "host" => "example.com:2222",
             "user" => "me",
             "password" => "p@ss:w/rd#1",
             "path" => "/backups"
           } = settings(strategy)

    assert %{"host" => "example.com"} = settings(%{strategy | port: nil})
  end

  test "Minio passes the CA file only when it is set" do
    strategy = %Strategy.Minio{
      bucket: "b",
      path: "db",
      endpoint: "https://minio.local:9000",
      access_key_id: "id",
      secret_access_key: "secret"
    }

    assert %{"ca-file" => nil} = settings(strategy)
    refute Litestream.Config.command(strategy, "/db", "replicate").stdin =~ "ca-file"

    with_ca = %{strategy | ca_file: "/etc/ssl/minio-ca.pem"}
    assert %{"ca-file" => "/etc/ssl/minio-ca.pem"} = settings(with_ca)
    assert Litestream.Config.command(with_ca, "/db", "replicate").stdin =~ ~s(ca-file: "/etc/ssl/minio-ca.pem")
  end

  test "ObjectStorage passes the replica URL and the credentials" do
    strategy = %Strategy.ObjectStorage{url: "s3://bucket/db", access_key_id: "id", secret_access_key: "secret"}

    assert %{"url" => "s3://bucket/db", "access-key-id" => "id", "secret-access-key" => "secret"} =
             settings(strategy)

    assert Replicator.env_vars(strategy) == []
  end

  test "Custom requires exactly one of :config_path and :config" do
    assert Replicator.config(%Strategy.Custom{config_path: "/etc/litestream.yml"}) == {:file, "/etc/litestream.yml"}
    assert Replicator.config(%Strategy.Custom{config: "dbs: []"}) == {:yaml, "dbs: []"}

    assert_raise ArgumentError, fn -> Replicator.config(%Strategy.Custom{}) end
    assert_raise ArgumentError, fn -> Replicator.config(%Strategy.Custom{config_path: "/x", config: "dbs: []"}) end
  end
end
