defmodule Litestream.Strategy.CloudflareR2 do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to
  Cloudflare's R2 object storage.
  """

  alias __MODULE__
  alias Litestream.Replicator

  @type t :: %CloudflareR2{
          bucket: String.t(),
          path: String.t(),
          account_id: String.t(),
          access_key_id: String.t(),
          secret_access_key: String.t()
        }

  @keys [:bucket, :path, :account_id, :access_key_id, :secret_access_key]
  @enforce_keys @keys
  defstruct @keys

  defimpl Replicator do
    def config(%CloudflareR2{} = strategy) do
      {:replica,
       [
         {"type", "s3"},
         {"bucket", strategy.bucket},
         {"path", strategy.path},
         {"endpoint", "#{strategy.account_id}.r2.cloudflarestorage.com"},
         {"region", "auto"},
         {"access-key-id", strategy.access_key_id},
         {"secret-access-key", strategy.secret_access_key}
       ]}
    end

    def env_vars(_strategy), do: []
  end
end
