defmodule Litestream.Config do
  @moduledoc false

  # Turns a backup strategy into the arguments, STDIN payload and environment for a
  # Litestream command, and renders the YAML configuration that is passed over STDIN.

  alias Litestream.Replicator

  @type command :: %{
          args: [String.t()],
          stdin: String.t() | nil,
          env: [{String.t(), String.t()}]
        }

  @doc """
  Builds the arguments (without the binary), STDIN payload and environment variables for
  running `litestream <subcommand>` against `database` with the given strategy.
  """
  @spec command(Replicator.t(), Path.t(), String.t(), [String.t()]) :: command()
  def command(strategy, database, subcommand, extra_args \\ []) do
    # Configurations passed over STDIN are used exactly as given: a `$` in a password or
    # secret key must not be treated as an environment variable reference. The Litestream
    # process does not inherit the environment of the BEAM anyway.
    {config_args, stdin} =
      case Replicator.config(strategy) do
        {:replica, settings} -> {["-config", "-", "-no-expand-env"], to_yaml(database, settings)}
        {:yaml, contents} when is_binary(contents) -> {["-config", "-", "-no-expand-env"], contents}
        {:file, path} when is_binary(path) -> {["-config", path], nil}
      end

    %{
      args: [subcommand | config_args] ++ extra_args,
      stdin: stdin,
      env: Replicator.env_vars(strategy)
    }
  end

  @doc """
  Renders a Litestream YAML configuration that replicates `database` to the replica
  described by `settings`. Settings with a `nil` value are left out. Every string is
  written as a double quoted YAML scalar, so no value can change the structure of the
  document.
  """
  @spec to_yaml(Path.t(), [{String.t(), Replicator.setting_value()}]) :: String.t()
  def to_yaml(database, settings) do
    replica_lines =
      for {key, value} <- settings, value != nil do
        ["      ", key, ": ", encode(value), ?\n]
      end

    IO.iodata_to_binary([
      "dbs:\n",
      "  - path: ",
      encode(Path.expand(database)),
      ?\n,
      "    replica:\n",
      replica_lines
    ])
  end

  @doc """
  Normalizes a path the way Litestream normalizes the path of a replica URL: duplicate
  slashes and `.` segments are removed, `..` segments are resolved and the leading slash
  is dropped. Returns `nil` for an empty path.

  Strategies that used to hand Litestream a replica URL use this so that replicas keep
  being written to the same location now that they use a configuration.
  """
  @spec url_path(String.t() | nil) :: String.t() | nil
  def url_path(nil), do: nil

  def url_path(path) when is_binary(path) do
    path
    |> String.split("/")
    |> Enum.reduce([], fn
      segment, acc when segment in ["", "."] -> acc
      "..", acc -> Enum.drop(acc, 1)
      segment, acc -> [segment | acc]
    end)
    |> Enum.reverse()
    |> Enum.join("/")
    |> case do
      "" -> nil
      cleaned -> cleaned
    end
  end

  defp encode(value) when is_boolean(value) or is_integer(value), do: to_string(value)

  defp encode(value) when is_binary(value) do
    unless String.valid?(value) do
      raise ArgumentError, "Litestream configuration values must be valid UTF-8 strings"
    end

    [?", escape(value, []), ?"]
  end

  defp escape(<<>>, acc), do: Enum.reverse(acc)
  defp escape(<<?", rest::binary>>, acc), do: escape(rest, [~S(\") | acc])
  defp escape(<<?\\, rest::binary>>, acc), do: escape(rest, [~S(\\) | acc])
  defp escape(<<?\n, rest::binary>>, acc), do: escape(rest, [~S(\n) | acc])
  defp escape(<<?\r, rest::binary>>, acc), do: escape(rest, [~S(\r) | acc])
  defp escape(<<?\t, rest::binary>>, acc), do: escape(rest, [~S(\t) | acc])

  # Control characters, DEL, C1 controls and a few code points that YAML parsers treat
  # specially are written as escape sequences. Everything else is printable as is.
  defp escape(<<char::utf8, rest::binary>>, acc)
       when char < 0x20 or char in 0x7F..0x9F or char in [0x2028, 0x2029, 0xFEFF] do
    hex = char |> Integer.to_string(16) |> String.pad_leading(4, "0")
    escape(rest, ["\\u" <> hex | acc])
  end

  defp escape(<<char::utf8, rest::binary>>, acc), do: escape(rest, [<<char::utf8>> | acc])
end
