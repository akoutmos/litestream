defmodule Litestream.Strategy.SupabaseStorage do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to
  Supabase Storage.
  """

  alias __MODULE__
  alias Litestream.Config
  alias Litestream.Replicator

  @type t :: %SupabaseStorage{
          access_key_id: String.t(),
          secret_access_key: String.t(),
          bucket: String.t(),
          path: String.t(),
          project_ref: String.t()
        }

  @keys [:access_key_id, :secret_access_key, :bucket, :path, :project_ref]
  @enforce_keys @keys
  defstruct @keys

  defimpl Replicator do
    def config(%SupabaseStorage{} = strategy) do
      {:replica,
       [
         {"type", "s3"},
         {"bucket", strategy.bucket},
         {"path", Config.url_path(strategy.path)},
         {"endpoint", "#{strategy.project_ref}.supabase.co/storage/v1/s3"},
         {"access-key-id", strategy.access_key_id},
         {"secret-access-key", strategy.secret_access_key}
       ]}
    end

    def env_vars(_strategy), do: []
  end
end
