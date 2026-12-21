defmodule Litestream.Strategy.ScalewayObjectStorage do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to
  Scaleway's Object Storage.
  """

  alias __MODULE__
  alias Litestream.Replicator

  @type t :: %ScalewayObjectStorage{
          bucket: String.t(),
          path: String.t(),
          region: String.t(),
          access_key_id: String.t(),
          secret_access_key: String.t()
        }

  @keys [:bucket, :path, :region, :access_key_id, :secret_access_key]
  @enforce_keys @keys
  defstruct @keys

  defimpl Replicator do
    def config(%ScalewayObjectStorage{} = strategy) do
      {:replica,
       [
         {"type", "s3"},
         {"bucket", strategy.bucket},
         {"path", strategy.path},
         {"endpoint", "s3.#{strategy.region}.scw.cloud"},
         {"region", strategy.region},
         {"access-key-id", strategy.access_key_id},
         {"secret-access-key", strategy.secret_access_key}
       ]}
    end

    def env_vars(_strategy), do: []
  end
end
