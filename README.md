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
- [Backup Strategies](#backup-strategies)
- [Restoring Your Database](#restoring-your-database)
- [Running the Tests](#running-the-tests)
- [Attribution](#attribution)

## Installation

[Available in Hex](https://hex.pm/packages/litestream), the package can be installed by adding `litestream` to your list of
dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:litestream, "~> 0.6.0"}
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
