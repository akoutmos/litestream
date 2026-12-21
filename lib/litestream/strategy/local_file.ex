defmodule Litestream.Strategy.LocalFile do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to a local directory.
  """

  alias __MODULE__
  alias Litestream.Replicator

  @type t :: %LocalFile{
          backup_path: String.t()
        }

  @enforce_keys [:backup_path]
  defstruct [:backup_path]

  defimpl Replicator do
    def config(%LocalFile{backup_path: backup_path}) do
      {:replica,
       [
         {"type", "file"},
         {"path", backup_path}
       ]}
    end

    def env_vars(_strategy), do: []
  end
end
