<p align="center">
  <img align="center" width="25%" src="guides/images/logo.svg" alt="Litestream Elixir Logo">
  <img align="center" width="50%" src="guides/images/logo_name.png" alt="Litestream title">
</p>

<p align="center">
  Easily backup your SQLite database right from Elixir using <a href="https://litestream.io/" target="_blank">Litestream</a>
</p>

<p align="center">
  <a href="https://hex.pm/packages/litestream">
    <img alt="Hex.pm" src="https://img.shields.io/hexpm/v/litestream?style=for-the-badge">
  </a>
  <a href="https://github.com/akoutmos/litestream/actions">
    <img alt="GitHub Workflow Status (master)"
    src="https://img.shields.io/github/actions/workflow/status/akoutmos/litestream/main.yml?label=Build%20Status&style=for-the-badge&branch=master">
  </a>
  <a href="https://github.com/sponsors/akoutmos">
    <img alt="Support the project" src="https://img.shields.io/badge/Support%20the%20project-%E2%9D%A4-lightblue?style=for-the-badge">
  </a>
</p>

<br>

# Contents

- [Installation](#installation)
- [Supporting Litestream](#supporting-litestream)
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
    {:litestream, "~> 0.5.0"}
  ]
end
```

Documentation can be found at [hexdocs.pm/litestream](https://hexdocs.pm/litestream).

## Supporting Litestream

If you rely on this library to backup your SQLite databases, it would much appreciated if you can give back to the
project in order to help ensure its continued development.

Checkout my [GitHub Sponsorship page](https://github.com/sponsors/akoutmos) if you want to help out!

### Gold Sponsors

<a href="https://github.com/sponsors/akoutmos/sponsorships?sponsor=akoutmos&tier_id=58083">
  <img align="center" height="175" src="guides/images/your_logo_here.png" alt="Support the project">
</a>

### Silver Sponsors

<a href="https://github.com/sponsors/akoutmos/sponsorships?sponsor=akoutmos&tier_id=58082">
  <img align="center" height="150" src="guides/images/your_logo_here.png" alt="Support the project">
</a>

### Bronze Sponsors

<a href="https://github.com/sponsors/akoutmos/sponsorships?sponsor=akoutmos&tier_id=17615">
  <img align="center" height="125" src="guides/images/your_logo_here.png" alt="Support the project">
</a>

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

| Strategy                  | Destination                                                    |
| ------------------------- | -------------------------------------------------------------- |
| `AzureBlobStorage`        | Azure Blob Storage                                             |
| `BackblazeB2`             | Backblaze B2                                                   |
| `CloudflareR2`            | Cloudflare R2                                                  |
| `DigitalOceanSpaces`      | DigitalOcean Spaces                                            |
| `Filebase`                | Filebase                                                       |
| `GoogleCloudStorage`      | Google Cloud Storage                                           |
| `LinodeObjectStorage`     | Linode Object Storage                                          |
| `LocalFile`               | A directory on the local file system                           |
| `Minio`                   | MinIO or any other self-hosted S3 compatible object store      |
| `NatsJetstream`           | A NATS JetStream object store                                  |
| `ObjectStorage`           | Anything Litestream can address with a replica URL, like AWS S3 |
| `ScalewayObjectStorage`   | Scaleway Object Storage                                        |
| `SFTP`                    | An SFTP server                                                 |
| `SupabaseStorage`         | Supabase Storage                                               |
| `Tigris`                  | Tigris                                                         |
| `Custom`                  | Your own Litestream configuration (a file or a YAML string)    |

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

- The logo for the project is an edited version of an SVG image from the [unDraw project](https://undraw.co/)
- The Litestream library that this library wraps [Litestream](https://litestream.io)
