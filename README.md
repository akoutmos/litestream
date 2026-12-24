<p align="center">
  <img align="center" width="100%" src="images/litestream_banner.png" alt="Litestream hero banner">
</p>

<p align="center">
  <a href="https://hex.pm/packages/litestream">
    <img alt="Hex.pm" src="https://img.shields.io/hexpm/v/litestream?style=for-the-badge">
  </a>

  <a href="https://github.com/akoutmos/litestream/actions">
    <img alt="GitHub Workflow Status (master)"
    src="https://img.shields.io/github/actions/workflow/status/akoutmos/litestream/main.yml?label=Build&style=for-the-badge&branch=master">
  </a>

  <a href="https://coveralls.io/github/akoutmos/litestream?branch=master">
    <img alt="Coveralls master branch" src="https://img.shields.io/coveralls/github/akoutmos/litestream/master?style=for-the-badge">
  </a>

  <a href="https://github.com/sponsors/akoutmos">
    <img alt="Support Litestream" src="https://img.shields.io/badge/Support%20Litestream-%E2%9D%A4-lightblue?style=for-the-badge">
  </a>
</p>

<br>

# Contents

- [Installation](#installation)
- [Level Up Your Elixir Skills!](#level-up-your-elixir-skills)
- [Setting Up Litestream](#setting-up-litestream)
- [Logging](#logging)
- [Deploying in Containers](#deploying-in-containers)
- [Backup Strategies](#backup-strategies)
- [Restoring Your Database](#restoring-your-database)
- [Reacting When Litestream Exits](#reacting-when-litestream-exits)
- [Running the Tests](#running-the-tests)
- [Attribution](#attribution)

## Installation

[Available in Hex](https://hex.pm/packages/litestream), the package can be installed by adding `litestream` to your list of
dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:litestream, "~> 0.7.0"}
  ]
end
```

Documentation can be found at [hexdocs.pm/litestream](https://hexdocs.pm/litestream).

## Level Up Your Elixir Skills!

Everything I have learned building production Elixir systems ends up in one of
two places: an open source library on [Hex](https://hex.pm/users/akoutmos), or a
book. The libraries are free and will stay that way. The books are what let me
keep writing them.

If this library has been useful to you, picking up one of my books is the best
way to support this library and the many others that I maintain. You'll also
gain knowledge that took me years to attain!

<p align="center">
  <a target="_blank" href="https://financialelixir.dev"><img src="images/elixir_for_finance.png" width="180" /></a>
  <a target="_blank" href="https://elixirpatterns.dev"><img src="images/elixir_patterns.png" width="180" /></a>
  <a target="_blank" href="https://programmingnerves.dev"><img src="images/programming_nerves.png" width="180" /></a>
  <a target="_blank" href="https://pragprog.com/titles/passweather/build-a-weather-station-with-elixir-and-nerves"><img
  src="images/weather_station.png" width="180" /></a>
</p>

**[Elixir For Finance](https://www.financialelixir.dev)** — Learn how to
navigate markets and trading without leaving the BEAM. Livebook for exploration,
Explorer for dataframes, VegaLite for visualizations. This book goes through it
all!

**[Elixir Patterns](https://elixirpatterns.dev)** — The essential BEAM handbook
for the busy developer. The patterns and mental models covered in this book
teach you how to build scalable systems that can handle whatever production
throws at them.

**[Programming Nerves](https://www.programmingnerves.dev/)** — The best place to
start if you are looking to get your own hardware projects up and running with
Elixir and Nerves. I doubt you'll find a more fun and enjoyable hardware book
out there!

**[Build a Weather Station with Elixir and Nerves](https://pragprog.com/titles/passweather/build-a-weather-station-with-elixir-and-nerves/)**
— A project-based introduction to Nerves. Wire up the sensors, capture readings
and then pipe the data into a time series database that can be visualized with
Grafana.

## Setting Up Litestream

After adding `:litestream` to the dependencies in your `mix.exs` file and running `mix deps.get`, open your
`application.ex` file and add the following to your supervision tree:

```elixir
@impl true
def start(_type, _args) do
  # Log what Litestream is doing
  Litestream.DefaultLogger.attach()

  children = [
    # Start the Ecto repository
    MyApp.Repo,
    {Litestream, litestream_config()},
    ...
  ]

  opts = [strategy: :one_for_one, name: MyApp.Supervisor]
  Supervisor.start_link(children, opts)
end

defp litestream_config do
  Application.get_env(:my_app, Litestream)
end
```

In your `runtime.exs`:

```elixir
config :my_app, Litestream,
  repo: MyApp.Repo,
  strategy: %Litestream.Strategy.LocalFile{
    backup_path: "/path/to/backup/folder"
  }
```

With those in place, you should be all set to go! As soon as your application starts, your database will be
automatically synced with your remote destination.

By default the Litestream binary is downloaded from GitHub when the process starts. If you already have it, pass its
path with the `:bin_path` option. This library hands the configuration to Litestream over STDIN (`-config -`), so the
binary must be Litestream 0.5.19 or newer.

The binary is downloaded to `priv/litestream/` in your application, and a binary that is already there is used as is.
Add the directory to both your `.gitignore` and your `.dockerignore`, so that a binary that was downloaded on your
machine (for macOS, for example) never ends up in your Linux deployment:

```
/priv/litestream/
```

If the Litestream process exits by itself, your database is not replicated until you call
`Litestream.start_litestream/1`. `Litestream.status/1` returns `:down` in the meantime, so you can use it in a health
check. You can also [react to it with a telemetry event](#reacting-when-litestream-exits).

## Logging

This library emits [telemetry](https://hexdocs.pm/telemetry) events and doesn't log anything itself. To get log
messages, attach the default logger in your `application.ex`, before the supervision tree starts:

```elixir
Litestream.DefaultLogger.attach()
```

**Without it, nothing is logged, including errors.** You would not see that Litestream exited, or that it can't reach
the storage that your backups go to.

With it, everything that Litestream logs ends up in your logs at the level that Litestream gave it, along with messages
for when Litestream starts and exits. To only log warnings and errors, set the level of the logger's module:

```elixir
Logger.put_module_level(Litestream.DefaultLogger, :warning)
```

If you want other messages or another format, leave the default logger out and attach your own handler to the events in
`Litestream.Telemetry`.

## Deploying in Containers

This library runs Litestream with [erlexec](https://hex.pm/packages/erlexec), which needs the `SHELL` environment
variable. It is often missing in containers (on Fly.io, for example), and your application then crashes when it boots
with `SHELL environment variable not set!`. Set it in your `Dockerfile`:

```dockerfile
ENV SHELL=/bin/sh
```

Or in your `fly.toml`:

```toml
[env]
  SHELL = "/bin/sh"
```

erlexec starts before your application does, so setting the variable in your `application.ex` is too late. If you
can't change the environment of the container, add `System.put_env("SHELL", "/bin/sh")` to your `runtime.exs`.

erlexec also downloads a prebuilt binary when it is compiled. The one for erlexec 2.7.0 needs glibc 2.42, which is newer
than the glibc in Debian 13 and Ubuntu 24.04. Your application then crashes when it boots, with an error that says
`GLIBC_2.42` was not found. To compile that binary from source instead, set `SKIP_PRECOMPILED` in the build stage of your
`Dockerfile`, before your dependencies are compiled. This needs `make` and a C++ compiler:

```dockerfile
ENV SKIP_PRECOMPILED=1
RUN mix deps.compile
```

Outside of a container, or if erlexec was already compiled, run `SKIP_PRECOMPILED=1 mix deps.compile erlexec --force`.

## Backup Strategies

The `:strategy` option tells Litestream where to replicate your database to. These strategies are available under
the `Litestream.Strategy` namespace:

| Strategy                | Destination                                                     |
| ----------------------- | --------------------------------------------------------------- |
| `AzureBlobStorage`      | Azure Blob Storage                                              |
| `BackblazeB2`           | Backblaze B2                                                    |
| `CloudflareR2`          | Cloudflare R2                                                   |
| `DigitalOceanSpaces`    | DigitalOcean Spaces                                             |
| `Filebase`              | Filebase                                                        |
| `GoogleCloudStorage`    | Google Cloud Storage                                            |
| `LinodeObjectStorage`   | Linode Object Storage                                           |
| `LocalFile`             | A directory on the local file system                            |
| `Minio`                 | MinIO or any other self-hosted S3 compatible object store       |
| `NatsJetstream`         | A NATS JetStream object store                                   |
| `ObjectStorage`         | Anything Litestream can address with a replica URL, like AWS S3 |
| `ScalewayObjectStorage` | Scaleway Object Storage                                         |
| `SFTP`                  | An SFTP server                                                  |
| `SupabaseStorage`       | Supabase Storage                                                |
| `Tigris`                | Tigris                                                          |
| `Custom`                | Your own Litestream configuration (a file or a YAML string)     |

For example, to back up to AWS S3:

```elixir
config :my_app, Litestream,
  repo: MyApp.Repo,
  strategy: %Litestream.Strategy.ObjectStorage{
    url: "s3://my-bucket/my_app",
    access_key_id: System.fetch_env!("AWS_ACCESS_KEY_ID"),
    secret_access_key: System.fetch_env!("AWS_SECRET_ACCESS_KEY")
  }
```

The Litestream configuration is generated from the strategy and passed to the Litestream binary over STDIN. Your
credentials are never written to disk and never show up in the process list. Note that the Litestream process does not
inherit the environment of your application.

## Restoring Your Database

`Litestream.restore/1` restores your database from the backups that your strategy points to. It accepts the same
options as the `Litestream` GenServer, which makes it easy to restore the database when your application starts on a
fresh machine, before the Repo starts:

```elixir
@impl true
def start(_type, _args) do
  Litestream.DefaultLogger.attach()
  litestream_opts = Application.get_env(:my_app, Litestream)

  # Restore the database if it doesn't exist yet, and carry on if there are no backups to restore from
  :ok = Litestream.restore(litestream_opts ++ [if_db_not_exists: true, if_replica_exists: true])

  children = [
    MyApp.Repo,
    {Litestream, litestream_opts},
    ...
  ]

  Supervisor.start_link(children, strategy: :one_for_one, name: MyApp.Supervisor)
end
```

You can also restore to another file with `:output`, restore the database as it was at a point in time with
`:timestamp`, and check the restored database with `integrity_check: :quick`. See `Litestream.restore/1` for all of
the options.

## Reacting When Litestream Exits

This library emits a [telemetry](https://hexdocs.pm/telemetry) event when the Litestream process exits
(`[:litestream, :process, :exit]`). The `:reason` in its metadata tells you whether Litestream was stopped on purpose.
For example, to start Litestream again 30 seconds after it exits by itself:

```elixir
defmodule MyApp.LitestreamHandler do
  def attach do
    :telemetry.attach("my-app-litestream", [:litestream, :process, :exit], &__MODULE__.handle_event/4, nil)
  end

  def handle_event(_event, _measurements, %{reason: :unexpected} = metadata, _config) do
    # This is also the place to send an alert with metadata.exit_status
    Task.Supervisor.start_child(MyApp.TaskSupervisor, fn ->
      Process.sleep(:timer.seconds(30))
      Litestream.start_litestream(metadata.name)
    end)
  end

  # Litestream was stopped on purpose
  def handle_event(_event, _measurements, _metadata, _config), do: :ok
end
```

Attach the handler in your `application.ex`, before the supervision tree starts:

```elixir
@impl true
def start(_type, _args) do
  Litestream.DefaultLogger.attach()
  MyApp.LitestreamHandler.attach()

  children = [
    MyApp.Repo,
    {Task.Supervisor, name: MyApp.TaskSupervisor},
    {Litestream, litestream_config()},
    ...
  ]

  Supervisor.start_link(children, strategy: :one_for_one, name: MyApp.Supervisor)
end
```

Handlers run inside of the `Litestream` GenServer, so a handler can't call `Litestream.start_litestream/1` itself. That
is why the example uses a `Task`.

Litestream doesn't exit when it can't reach your storage. It keeps trying and logs errors, which you can react to with
the `[:litestream, :output]` event. See `Litestream.Telemetry` for all of the events and what they contain.

## Running the Tests

`mix test` downloads the Litestream binary into `tmp/` and runs the unit tests along with integration tests that
replicate to and restore from the local file system. `mix dialyzer` runs Dialyzer, which CI runs as well.

The S3 integration tests run against a real S3 compatible server. CI runs them against the
[AWS Emulator](https://github.com/aws/aws-emulator) and [moto](https://github.com/getmoto/moto). To run them locally,
start a server, create a bucket and point the tests at it:

```bash
LITESTREAM_TEST_S3_ENDPOINT=http://127.0.0.1:5000 \
LITESTREAM_TEST_S3_BUCKET=litestream-test \
LITESTREAM_TEST_S3_ACCESS_KEY_ID=test \
LITESTREAM_TEST_S3_SECRET_ACCESS_KEY=test \
mix test --only s3
```

Set `LITESTREAM_TEST_S3_REGION` if the server does not use `us-east-1` and `LITESTREAM_TEST_S3_CA_FILE` if it uses a
certificate signed by its own certificate authority.

## Attribution

- The Litestream library that this library wraps [Litestream](https://litestream.io)
