defmodule Litestream.Strategy.Tigris do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to
  Fly's Tigris Object storage.
  """

  alias __MODULE__
  alias Litestream.Replicator

  @type t :: %Tigris{
          access_key_id: String.t(),
          secret_access_key: String.t(),
          bucket: String.t()
        }

  @keys [:access_key_id, :secret_access_key, :bucket]
  @enforce_keys @keys
  defstruct @keys

  defimpl Replicator do
    def config(%Tigris{} = strategy) do
      {:replica,
       [
         {"type", "s3"},
         {"bucket", strategy.bucket},
         {"endpoint", "fly.storage.tigris.dev"},
         {"region", "auto"},
         {"access-key-id", strategy.access_key_id},
         {"secret-access-key", strategy.secret_access_key}
       ]}
    end

    def env_vars(_strategy), do: []
  end
end
