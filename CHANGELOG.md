# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.6.0] - 2026-12-21

### Upgrading from 0.5.x

- Elixir 1.19 or newer is required.
- `Litestream.Strategy.Firebase` is now `Litestream.Strategy.Filebase`. Rename the struct; the fields are the same.
- If you implemented the `Litestream.Replicator` protocol yourself, replace `cli_args/2` and `temp_file_contents/2`
  with `config/1`. `env_vars/1` is unchanged. See the `Litestream.Replicator` documentation.
- A binary passed with `:bin_path` must be Litestream 0.5.19 or newer, and `:version` must be one of 0.5.19, 0.5.20
  or 0.5.21.
- `Litestream.Strategy.LocalFile` (`:backup_path`), `Litestream.Strategy.NatsJetstream` (`:url`, `:bucket`),
  `Litestream.Strategy.ObjectStorage` (`:url`) and `Litestream.Strategy.SFTP` (`:user`, `:host`, `:path`) now
  require these fields when the struct is built. They did not work without them before either.
- Binaries are now downloaded to `priv/litestream/bin/<version>/`. The binary that earlier versions downloaded to
  `priv/litestream/bin/litestream` is no longer used and can be deleted.
- Existing backups stay where they are: every strategy that worked in 0.5.x replicates to the same bucket and path,
  so they can still be restored.

### Changed

- Elixir 1.19 or newer is now required. CI runs on Elixir 1.19 and Erlang/OTP 28.
- `Litestream.Strategy.Firebase` was renamed to `Litestream.Strategy.Filebase`, after the service it targets
  (`s3.filebase.com`). The fields are the same.
- Litestream 0.5.21 is now the default version. Litestream 0.5.19, 0.5.20 and 0.5.21 can be downloaded. Older versions
  are no longer supported, as the configuration is now passed to Litestream over STDIN (`-config -`), which was added
  in Litestream 0.5.19. A binary passed with `:bin_path` must be 0.5.19 or newer.
- Every strategy now generates a Litestream configuration that is passed over STDIN. No temporary configuration files
  are written anymore, and credentials are no longer passed as command line arguments or (legacy) environment variables.
- The Litestream binary is executed directly instead of through a shell, so paths and values with spaces or shell
  metacharacters work.
- Downloaded binaries are stored per version (`priv/litestream/bin/<version>/litestream`), so upgrading no longer
  reuses a binary of another version.
- The level of each Litestream log line is taken from the line itself, so replication errors are logged as errors.
- The `Litestream.Replicator` protocol now has `config/1` and `env_vars/1` (replacing `cli_args/2`,
  `env_vars/1` and `temp_file_contents/2`).
- `Litestream.Strategy.LocalFile`, `NatsJetstream`, `ObjectStorage` and `SFTP` now enforce the keys they need.

### Added

- `Litestream.restore/1` restores the database from its backups (`litestream restore`), for example on a fresh machine
  before the Repo starts. It supports `:output`, `:if_db_not_exists`, `:if_replica_exists`, `:timestamp`, `:txid`,
  `:integrity_check` and `:timeout`.
- Dialyzer (via `dialyxir`) runs in CI, with its PLTs cached. The PLTs are no longer committed to the repository.
- `Litestream.Strategy.Custom` accepts a YAML string via `:config` as an alternative to `:config_path`.
- `Litestream.Strategy.Minio` accepts a `:ca_file` for servers that use a private certificate authority.
- `Litestream.Strategy.SFTP` accepts an integer `:port` and works without one.
- CI runs integration tests against real S3 compatible servers (AWS Emulator and moto).

### Fixed

- `Litestream.Strategy.Tigris` and `Litestream.Strategy.SupabaseStorage` crashed when building their replica URL.
- `Litestream.Strategy.SupabaseStorage` and `Litestream.Strategy.LinodeObjectStorage` pointed Litestream at the wrong
  bucket.
- Strategies built from a replica URL crashed when `:path` did not start with a `/`.
- An SFTP password with URL or shell special characters broke replication.
- A tuple exit reason from the Litestream process crashed the GenServer while it was logging it.
- An exit of a stopped Litestream process could mark a newly started one as down.

## [0.5.0] - 2026-03-24

### Changed

- The library saw a complete overhaul thanks to the suggestions made by @Cinderella-Man to
  now actually providing individual strategies that mirror Litestream's backup destinations.
  All of the backup strategies can be found under the `Litestream.Strategy.*` namespace.
- This library now leans on the `0.5.*` releases from Litestream and no longer support `0.4.*`.

## [0.4.0] - 2023-06-04

### Changed

- Updated the version of `:castore` to version `1.0`

## [0.3.0] - 2022-09-23

### Changed

- Support for version 0.3.9 of Litestream
- Updated the version of `:erlexec` to version `2.0.0`

## [0.2.0] - 2022-04-18

### Added

- Support for version 0.3.8 of Litestream

### Fixed

- The error when downloading Linux versions of the binary
