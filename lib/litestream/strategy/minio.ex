defmodule Litestream.Strategy.Minio do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to
  MinIO's object storage, or any other self-hosted S3-compatible
  object store.

  Include the scheme in the `:endpoint` (for example `http://localhost:9000`), as
  Litestream defaults to HTTPS. If the server uses a certificate signed by your own
  certificate authority, set `:ca_file` to the path of the CA certificate (PEM).
  """

  alias __MODULE__
  alias Litestream.Replicator

  @type t :: %Minio{
          bucket: String.t(),
          path: String.t(),
          endpoint: String.t(),
          access_key_id: String.t(),
          secret_access_key: String.t(),
          ca_file: Path.t() | nil
        }

  @required_keys [:bucket, :path, :endpoint, :access_key_id, :secret_access_key]
  @enforce_keys @required_keys
  defstruct [:ca_file | @required_keys]

  defimpl Replicator do
    def config(%Minio{} = strategy) do
      {:replica,
       [
         {"type", "s3"},
         {"bucket", strategy.bucket},
         {"path", strategy.path},
         {"endpoint", strategy.endpoint},
         {"region", "us-east-1"},
         {"access-key-id", strategy.access_key_id},
         {"secret-access-key", strategy.secret_access_key},
         {"ca-file", strategy.ca_file}
       ]}
    end

    def env_vars(_strategy), do: []
  end
end
