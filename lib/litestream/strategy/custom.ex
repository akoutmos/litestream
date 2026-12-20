defmodule Litestream.Strategy.Custom do
  @moduledoc """
  Use this strategy when you want to write the Litestream configuration yourself.
  Set exactly one of these fields:

    * `:config_path` - The path to a Litestream configuration file.
    * `:config` - A complete Litestream configuration as a YAML string. It is passed to
      Litestream over STDIN, so it never has to be written to disk. It is used exactly as
      given (Litestream does not expand `$VAR` references in it), so interpolate secrets
      in Elixir, for example in `config/runtime.exs`.

  Either way, the configuration should list the database that the `:repo` manages,
  as Litestream replicates every database in it.

  ```elixir
  %Litestream.Strategy.Custom{
    config: \"\"\"
    dbs:
      - path: /path/to/my_app.db
        replica:
          url: s3://my-bucket/my_app
    \"\"\"
  }
  ```
  """

  alias __MODULE__
  alias Litestream.Replicator

  @type t :: %Custom{
          config_path: Path.t() | nil,
          config: String.t() | nil
        }

  defstruct [:config_path, :config]

  defimpl Replicator do
    def config(%Custom{config_path: path, config: nil}) when is_binary(path), do: {:file, path}
    def config(%Custom{config_path: nil, config: yaml}) when is_binary(yaml), do: {:yaml, yaml}

    def config(%Custom{}) do
      raise ArgumentError,
            "#{inspect(Custom)} expects exactly one of :config_path or :config to be set"
    end

    def env_vars(_strategy), do: []
  end
end
