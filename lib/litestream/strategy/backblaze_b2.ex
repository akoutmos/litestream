defmodule Litestream.Strategy.BackblazeB2 do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to
  Backblaze's B2 object storage.
  """

  alias __MODULE__
  alias Litestream.Replicator

  @type t :: %BackblazeB2{
          bucket: String.t(),
          path: String.t(),
          endpoint: String.t(),
          access_key_id: String.t(),
          secret_access_key: String.t()
        }

  @keys [:bucket, :path, :endpoint, :access_key_id, :secret_access_key]
  @enforce_keys @keys
  defstruct @keys

  defimpl Replicator do
    def config(%BackblazeB2{} = strategy) do
      {:replica,
       [
         {"type", "s3"},
         {"bucket", strategy.bucket},
         {"path", strategy.path},
         {"endpoint", strategy.endpoint},
         {"force-path-style", true},
         {"access-key-id", strategy.access_key_id},
         {"secret-access-key", strategy.secret_access_key}
       ]}
    end

    def env_vars(_strategy), do: []
  end
end
