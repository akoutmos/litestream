defmodule Litestream.Strategy.DigitalOceanSpaces do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to
  DigitalOcean Spaces.
  """

  alias __MODULE__
  alias Litestream.Config
  alias Litestream.Replicator

  @type t :: %DigitalOceanSpaces{
          access_key_id: String.t(),
          secret_access_key: String.t(),
          space_name: String.t(),
          region: String.t(),
          path: String.t()
        }

  @keys [:access_key_id, :secret_access_key, :space_name, :region, :path]
  @enforce_keys @keys
  defstruct @keys

  defimpl Replicator do
    def config(%DigitalOceanSpaces{} = strategy) do
      {:replica,
       [
         {"type", "s3"},
         {"bucket", strategy.space_name},
         {"path", Config.url_path(strategy.path)},
         {"endpoint", "https://#{strategy.region}.digitaloceanspaces.com"},
         {"region", strategy.region},
         # Spaces is addressed virtual-host style, as it was with the replica URL
         {"force-path-style", false},
         {"access-key-id", strategy.access_key_id},
         {"secret-access-key", strategy.secret_access_key}
       ]}
    end

    def env_vars(_strategy), do: []
  end
end
