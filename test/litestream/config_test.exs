defmodule Litestream.ConfigTest do
  use ExUnit.Case, async: true

  alias Litestream.Config
  alias Litestream.Strategy.Custom
  alias Litestream.Strategy.GoogleCloudStorage
  alias Litestream.Strategy.LocalFile

  describe "to_yaml/2" do
    test "renders the database and the replica settings in order" do
      settings = [
        {"type", "s3"},
        {"bucket", "my-bucket"},
        {"force-path-style", true},
        {"concurrency", 2},
        {"ca-file", nil}
      ]

      assert Config.to_yaml("/data/app.db", settings) == """
             dbs:
               - path: "/data/app.db"
                 replica:
                   type: "s3"
                   bucket: "my-bucket"
                   force-path-style: true
                   concurrency: 2
             """
    end

    test "expands a relative database path" do
      yaml = Config.to_yaml("priv/app.db", [{"type", "file"}])

      assert yaml =~ ~s(path: "#{Path.expand("priv/app.db")}")
    end

    test "escapes values so that they can't change the structure of the document" do
      secret = "a\"b\\c\n      bucket: evil # $HOME ${HOME} é ✓\t\u0001\u2028"

      yaml = Config.to_yaml("/db", [{"secret-access-key", secret}])

      assert yaml == """
             dbs:
               - path: "/db"
                 replica:
                   secret-access-key: "a\\"b\\\\c\\n      bucket: evil # $HOME ${HOME} é ✓\\t\\u0001\\u2028"
             """
    end

    test "rejects values that aren't valid UTF-8" do
      assert_raise ArgumentError, ~r/valid UTF-8/, fn ->
        Config.to_yaml("/db", [{"password", <<0xFF, 0xFE>>}])
      end
    end
  end

  describe "url_path/1" do
    for {path, expected} <- [
          {nil, nil},
          {"", nil},
          {"/", nil},
          {"db", "db"},
          {"/db", "db"},
          {".", nil},
          {"/backups//my_app/./db/", "backups/my_app/db"},
          {"a/./b/..", "a"},
          {"../a/../b", "b"},
          {"a/../../../c", "c"},
          {"//looks-like-a-host/db", "looks-like-a-host/db"},
          {"a b/c", "a b/c"},
          {"a?b#c", "a?b#c"},
          {"a%20b", "a%20b"},
          {"~/db", "~/db"},
          {"...", "..."}
        ] do
      test "normalizes #{inspect(path)}" do
        assert Config.url_path(unquote(path)) == unquote(expected)
      end
    end
  end

  describe "command/4" do
    test "passes generated configurations over STDIN with env expansion turned off" do
      strategy = %LocalFile{backup_path: "/backups"}

      assert %{args: args, stdin: stdin, env: []} = Config.command(strategy, "/data/app.db", "replicate")
      assert args == ["replicate", "-config", "-", "-no-expand-env"]
      assert stdin == Config.to_yaml("/data/app.db", [{"type", "file"}, {"path", "/backups"}])
    end

    test "passes a YAML configuration over STDIN as is" do
      yaml = "dbs:\n  - path: /data/app.db\n"
      strategy = %Custom{config: yaml}

      assert %{args: ["replicate", "-config", "-", "-no-expand-env"], stdin: ^yaml} =
               Config.command(strategy, "/data/app.db", "replicate")
    end

    test "passes a configuration file by path" do
      strategy = %Custom{config_path: "/etc/litestream.yml"}

      assert %{args: ["replicate", "-config", "/etc/litestream.yml"], stdin: nil} =
               Config.command(strategy, "/data/app.db", "replicate")
    end

    test "places extra arguments after the configuration arguments" do
      strategy = %LocalFile{backup_path: "/backups"}

      assert %{args: ["restore", "-config", "-", "-no-expand-env", "-o", "/tmp/out.db", "/data/app.db"]} =
               Config.command(strategy, "/data/app.db", "restore", ["-o", "/tmp/out.db", "/data/app.db"])
    end

    test "includes the environment variables of the strategy" do
      strategy = %GoogleCloudStorage{credentials_file_path: "/creds.json", bucket: "b", path: "db"}

      assert %{env: [{"GOOGLE_APPLICATION_CREDENTIALS", "/creds.json"}]} =
               Config.command(strategy, "/data/app.db", "replicate")
    end
  end
end
