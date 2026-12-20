defmodule Litestream.Strategy.LinodeObjectStorage do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to
  Linode Object Storage.
  """

  alias __MODULE__
  alias Litestream.Config
  alias Litestream.Replicator

  @type t :: %LinodeObjectStorage{
          access_key_id: String.t(),
          secret_access_key: String.t(),
          bucket: String.t(),
          region: String.t(),
          path: String.t()
        }

  @keys [:access_key_id, :secret_access_key, :bucket, :region, :path]
  @enforce_keys @keys
  defstruct @keys

  defimpl Replicator do
    def config(%LinodeObjectStorage{} = strategy) do
      {:replica,
       [
         {"type", "s3"},
         {"bucket", strategy.bucket},
         {"path", Config.url_path(strategy.path)},
         {"endpoint", "#{strategy.region}.linodeobjects.com"},
         {"region", strategy.region},
         {"access-key-id", strategy.access_key_id},
         {"secret-access-key", strategy.secret_access_key}
       ]}
    end

    def env_vars(_strategy), do: []
  end
end
