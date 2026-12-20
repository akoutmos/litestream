defmodule Litestream.Strategy.NatsJetstream do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to a
  NATS JetStream Object Store.

  The `:url` is the address of the NATS server (for example `nats://localhost:4222`)
  and `:bucket` is the name of the object store bucket.
  """

  alias __MODULE__
  alias Litestream.Replicator

  @type t :: %NatsJetstream{
          url: String.t(),
          bucket: String.t()
        }

  @enforce_keys [:url, :bucket]
  defstruct [:url, :bucket]

  defimpl Replicator do
    def config(%NatsJetstream{url: url, bucket: bucket}) do
      {:replica,
       [
         {"type", "nats"},
         {"url", url},
         {"bucket", bucket}
       ]}
    end

    def env_vars(_strategy), do: []
  end
end
