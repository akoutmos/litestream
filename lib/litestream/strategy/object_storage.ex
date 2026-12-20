defmodule Litestream.Strategy.ObjectStorage do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to any destination that
  Litestream can address with a replica URL, like AWS S3 or an S3-compatible object
  store. For example:

    * `s3://my-bucket/my_app` for AWS S3
    * `s3://my-bucket/my_app?endpoint=https://storage.example.com&region=us-east-1` for
      an S3-compatible object store

  See the [Litestream documentation](https://litestream.io/reference/config/) for the
  query parameters that the URL supports.

  If `:access_key_id` and `:secret_access_key` are not set, Litestream falls back to the
  AWS SDK's default credential chain (for example an EC2 instance profile).
  """

  alias __MODULE__
  alias Litestream.Replicator

  @type t :: %ObjectStorage{
          access_key_id: String.t() | nil,
          secret_access_key: String.t() | nil,
          url: String.t()
        }

  @enforce_keys [:url]
  defstruct [:access_key_id, :secret_access_key, :url]

  defimpl Replicator do
    def config(%ObjectStorage{} = strategy) do
      {:replica,
       [
         {"url", strategy.url},
         {"access-key-id", strategy.access_key_id},
         {"secret-access-key", strategy.secret_access_key}
       ]}
    end

    def env_vars(_strategy), do: []
  end
end
