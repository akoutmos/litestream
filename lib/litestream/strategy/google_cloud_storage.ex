defmodule Litestream.Strategy.GoogleCloudStorage do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to
  Google Cloud Storage.
  """

  alias __MODULE__
  alias Litestream.Config
  alias Litestream.Replicator

  @type t :: %GoogleCloudStorage{
          credentials_file_path: String.t(),
          bucket: String.t(),
          path: String.t()
        }

  @keys [:credentials_file_path, :bucket, :path]
  @enforce_keys @keys
  defstruct @keys

  defimpl Replicator do
    def config(%GoogleCloudStorage{} = strategy) do
      {:replica,
       [
         {"type", "gs"},
         {"bucket", strategy.bucket},
         {"path", Config.url_path(strategy.path)}
       ]}
    end

    def env_vars(%GoogleCloudStorage{credentials_file_path: credentials_file_path}) do
      [{"GOOGLE_APPLICATION_CREDENTIALS", credentials_file_path}]
    end
  end
end
