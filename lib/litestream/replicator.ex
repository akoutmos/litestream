defprotocol Litestream.Replicator do
  @moduledoc """
  This protocol is implemented by every backup strategy. A strategy describes where
  Litestream should replicate your SQLite database to.

  The `Litestream` process asks the strategy for its configuration, renders a complete
  Litestream configuration from it and passes it to the Litestream binary over STDIN
  (`litestream replicate -config -`). Credentials are never written to disk and never
  show up in the process list.
  """

  @typedoc """
  A value in the `replica` section of the Litestream configuration. Settings with a
  `nil` value are left out of the configuration.
  """
  @type setting_value :: String.t() | boolean() | integer() | nil

  @typedoc """
  The Litestream configuration for a strategy:

    * `{:replica, settings}` - The `replica` section of the configuration for the database,
      as an ordered list of `{key, value}` tuples that use Litestream's YAML key names (for
      example `{"type", "s3"}`). The `Litestream` process generates the full configuration
      from it and passes it over STDIN.
    * `{:yaml, contents}` - A complete Litestream configuration, passed over STDIN as is.
    * `{:file, path}` - The path to an existing Litestream configuration file.

  Configurations passed over STDIN are used exactly as given: Litestream's expansion of
  `$VAR` and `${VAR}` references is turned off for them.
  """
  @type config ::
          {:replica, [{String.t(), setting_value()}]}
          | {:yaml, String.t()}
          | {:file, Path.t()}

  @doc """
  Returns the Litestream configuration for the strategy. See `t:config/0`.
  """
  @spec config(strategy :: t()) :: config()
  def config(strategy)

  @doc """
  Returns the environment variables that the Litestream process needs, as a list of
  `{name, value}` tuples. The Litestream process does not inherit the environment of
  the BEAM, so anything it needs must be listed here.
  """
  @spec env_vars(strategy :: t()) :: [{String.t(), String.t()}]
  def env_vars(strategy)
end
