defmodule Litestream.Strategy.Tigris do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to
  Fly's Tigris Object storage.

  The backups are stored in the root of the bucket, unless you set `:path`. Databases that
  share a bucket must each have their own `:path`, as they overwrite each other's backups
  otherwise.

  `:endpoint` defaults to `fly.storage.tigris.dev`. Set it to `t3.storage.dev` to use the
  endpoint that isn't specific to Fly.io.
  """

  alias __MODULE__
  alias Litestream.Config
  alias Litestream.Replicator

  @type t :: %Tigris{
          access_key_id: String.t(),
          secret_access_key: String.t(),
          bucket: String.t(),
          path: String.t() | nil,
          endpoint: String.t()
        }

  @required_keys [:access_key_id, :secret_access_key, :bucket]
  @enforce_keys @required_keys
  defstruct @required_keys ++ [path: nil, endpoint: "fly.storage.tigris.dev"]

  defimpl Replicator do
    def config(%Tigris{} = strategy) do
      {:replica,
       [
         {"type", "s3"},
         {"bucket", strategy.bucket},
         {"path", Config.url_path(strategy.path)},
         {"endpoint", strategy.endpoint},
         {"region", "auto"},
         {"access-key-id", strategy.access_key_id},
         {"secret-access-key", strategy.secret_access_key}
       ]}
    end

    def env_vars(_strategy), do: []
  end
end
