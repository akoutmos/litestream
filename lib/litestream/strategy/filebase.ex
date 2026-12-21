defmodule Litestream.Strategy.Filebase do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to
  Filebase's object storage (`s3.filebase.com`).
  """

  alias __MODULE__
  alias Litestream.Replicator

  @type t :: %Filebase{
          bucket: String.t(),
          path: String.t(),
          access_key_id: String.t(),
          secret_access_key: String.t()
        }

  @keys [:bucket, :path, :access_key_id, :secret_access_key]
  @enforce_keys @keys
  defstruct @keys

  defimpl Replicator do
    def config(%Filebase{} = strategy) do
      {:replica,
       [
         {"type", "s3"},
         {"bucket", strategy.bucket},
         {"path", strategy.path},
         {"endpoint", "s3.filebase.com"},
         {"region", "us-east-1"},
         {"access-key-id", strategy.access_key_id},
         {"secret-access-key", strategy.secret_access_key}
       ]}
    end

    def env_vars(_strategy), do: []
  end
end
