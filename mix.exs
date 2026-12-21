defmodule Litestream.MixProject do
  use Mix.Project

  @version "0.6.0"
  @source_url "https://github.com/akoutmos/litestream"

  def project do
    [
      app: :litestream,
      version: @version,
      elixir: "~> 1.19",
      name: "Litestream",
      source_url: @source_url,
      homepage_url: "https://hex.pm/packages/litestream",
      description: "Add Litestream to your SQLite powered application for effortless backups",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: elixirc_paths(Mix.env()),
      test_coverage: [tool: ExCoveralls],
      deps: deps(),
      dialyzer: dialyzer(),
      package: package(),
      docs: docs(),
      aliases: aliases()
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger, :inets, :crypto, :public_key]
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      # Required dependencies
      {:erlexec, "~> 2.2"},
      {:castore, "~> 1.0"},
      {:octo_fetch, "~> 0.6.0"},
      {:nimble_options, "~> 1.1"},

      # Test dependencies
      {:exqlite, "~> 0.44", only: :test},

      # Development related dependencies
      {:ex_doc, "~> 0.40", only: :dev},
      {:doctor, "~> 0.22", only: :dev},
      {:credo, "~> 1.7", only: :dev},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:excoveralls, "~> 0.18", only: :test, runtime: false}
    ]
  end

  # The PLTs are stored in priv/plts so that CI can cache them
  defp dialyzer do
    [
      plt_core_path: "priv/plts",
      plt_local_path: "priv/plts",
      flags: [:error_handling, :extra_return, :missing_return, :unmatched_returns]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp package do
    [
      name: "litestream",
      files: ~w(lib mix.exs README.md LICENSE CHANGELOG.md),
      licenses: ["MIT"],
      maintainers: ["Alex Koutmos"],
      links: %{
        "GitHub" => @source_url,
        "Changelog" => "https://hexdocs.pm/litestream/changelog.html",
        "Sponsor" => "https://github.com/sponsors/akoutmos"
      }
    ]
  end

  defp docs do
    [
      main: "readme",
      # Source links point at the release tag, so they keep matching the published code
      source_ref: "v#{@version}",
      logo: "guides/images/logo.svg",
      groups_for_modules: [
        "Backup Strategies": [
          Litestream.Strategy.AzureBlobStorage,
          Litestream.Strategy.BackblazeB2,
          Litestream.Strategy.CloudflareR2,
          Litestream.Strategy.Custom,
          Litestream.Strategy.DigitalOceanSpaces,
          Litestream.Strategy.Filebase,
          Litestream.Strategy.GoogleCloudStorage,
          Litestream.Strategy.LinodeObjectStorage,
          Litestream.Strategy.LocalFile,
          Litestream.Strategy.Minio,
          Litestream.Strategy.NatsJetstream,
          Litestream.Strategy.ObjectStorage,
          Litestream.Strategy.ScalewayObjectStorage,
          Litestream.Strategy.SFTP,
          Litestream.Strategy.SupabaseStorage,
          Litestream.Strategy.Tigris
        ]
      ],
      extras: [
        "README.md",
        "CHANGELOG.md"
      ]
    ]
  end

  def cli do
    [
      preferred_envs: [
        coveralls: :test,
        "coveralls.detail": :test,
        "coveralls.post": :test,
        "coveralls.html": :test,
        "coveralls.github": :test
      ]
    ]
  end

  defp aliases do
    [
      docs: ["docs", &copy_files/1]
    ]
  end

  defp copy_files(_) do
    # Set up directory structure
    File.mkdir_p!("./doc/guides/images")

    # Copy over image files
    "./guides/images/"
    |> File.ls!()
    |> Enum.each(fn image_file ->
      File.cp!("./guides/images/#{image_file}", "./doc/guides/images/#{image_file}")
    end)
  end
end
