defmodule Litestream.Strategy.SFTP do
  @moduledoc """
  Use this strategy for backing up your SQLite DB file to an
  SFTP server.

  The `:path` is treated as an absolute path on the server.
  """

  alias __MODULE__
  alias Litestream.Replicator

  @type t :: %SFTP{
          user: String.t(),
          password: String.t(),
          host: String.t(),
          port: String.t() | non_neg_integer() | nil,
          path: String.t()
        }

  @enforce_keys [:user, :host, :path]
  defstruct [:user, :password, :host, :port, :path]

  defimpl Replicator do
    def config(%SFTP{} = strategy) do
      {:replica,
       [
         {"type", "sftp"},
         {"host", host(strategy)},
         {"user", strategy.user},
         {"password", strategy.password},
         {"path", "/" <> String.trim_leading(strategy.path, "/")}
       ]}
    end

    def env_vars(_strategy), do: []

    defp host(%SFTP{host: host, port: nil}), do: host
    defp host(%SFTP{host: host, port: port}), do: "#{host}:#{port}"
  end
end
