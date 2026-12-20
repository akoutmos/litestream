defmodule Litestream.Strategy.AzureBlobStorage do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to
  Azure's blob storage.
  """

  alias __MODULE__
  alias Litestream.Config
  alias Litestream.Replicator

  @type t :: %AzureBlobStorage{
          account_key: String.t(),
          storage_account: String.t(),
          container_name: String.t(),
          path: String.t()
        }

  @keys [:account_key, :storage_account, :container_name, :path]
  @enforce_keys @keys
  defstruct @keys

  defimpl Replicator do
    def config(%AzureBlobStorage{} = strategy) do
      {:replica,
       [
         {"type", "abs"},
         {"account-name", strategy.storage_account},
         {"account-key", strategy.account_key},
         {"bucket", strategy.container_name},
         {"path", Config.url_path(strategy.path)}
       ]}
    end

    def env_vars(_strategy), do: []
  end
end
