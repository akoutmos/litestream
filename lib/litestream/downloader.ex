defmodule Litestream.Downloader do
  @moduledoc """
  This module is used to download the built Litestream binaries.

  Only Litestream versions that can read their configuration from STDIN
  (`-config -`, added in Litestream 0.5.19) are supported.
  """

  use OctoFetch,
    latest_version: "0.5.21",
    github_repo: "benbjohnson/litestream",
    download_versions: %{
      "0.5.21" => [
        {:darwin, :arm64, "9a0de599040b90a68f14c8329a173805ca96093f43d37f9053035299ccca6e03"},
        {:darwin, :amd64, "c02a4b7f2d3d733b861f7063224ba56b8a0aba3675cb5b25f4f63b6ca4c1ab51"},
        {:linux, :arm64, "9633042e7586712b44412c8e4326175cb27ffd23f44696a2cea82100685be066"},
        {:linux, :amd64, "c6bf22d41d4d33a1b7bdcab72babba74f412d20b3404ac4079dd32902c914cb6"},
        {:windows, :arm64, "0fc267d47ae76f5b58905a944f950c104c23b9b0334014ae7ce0a690bef858aa"},
        {:windows, :amd64, "4803cf1edda6fc1a1178a0108094ba729c4a689ed466864faf40bb0e9edd6c28"}
      ],
      "0.5.20" => [
        {:darwin, :arm64, "9427b9027d4e6bd144685d94e739445f5899000e333dc3c894c9f30edf0d16ce"},
        {:darwin, :amd64, "6c52979a1eed0c3273f6ebecb1a61a69c4d5d334b2ad17f750e5b00d1f927b9c"},
        {:linux, :arm64, "3d6161620c67fbaa040e17a3cc829216199ecb6b0e0773d77ea93b0c75230328"},
        {:linux, :amd64, "4e1688865b0b3e064de9ca3c6b4145389c4835b05c416e584f034b9c3bf424f6"},
        {:windows, :arm64, "2548320b6ac0ae62fe323fbac4860cca0ce130a2185071cd89b3c093bf7e1144"},
        {:windows, :amd64, "c35e8d67d93fa8498939ee403197fdcff1f2fb39f7144f43108f69b16bacc541"}
      ],
      "0.5.19" => [
        {:darwin, :arm64, "83c521ee9d024e3edce9c96c53ec2c9bbda252e935638b1b61dfdd861635c227"},
        {:darwin, :amd64, "7e5f1d1d98645d6d7c60570a99f9dd720e92f9818478d20e1954b2ba67190b66"},
        {:linux, :arm64, "031b0929c903a52b3a90177f16c168b837bd01978027237806fdca88bbd970f9"},
        {:linux, :amd64, "35d6df14ea5462e442a56f819318a6fd305ae7d9f8a5d9b71b27662124c2ec87"},
        {:windows, :arm64, "7e13bc474f9600e56aaac1c5e65bd6f84f548c4b637d9fd2a26fb90ccb5a689b"},
        {:windows, :amd64, "e5d9d6694d41e8d89b93481417fdec4425eea70074108a1f35d755c2530e7507"}
      ]
    }

  @impl true
  def pre_download_hook(_file, output_dir) do
    output_binary = Path.join(output_dir, "litestream")

    if File.exists?(output_binary) do
      {:skip, output_binary}
    else
      :cont
    end
  end

  @impl true
  def post_write_hook(file) do
    if String.ends_with?(file, "litestream") do
      File.chmod!(file, 0o755)
    else
      File.rm!(file)
    end

    :ok
  end

  @impl true
  def download_name(version, :windows, :amd64), do: "litestream-#{version}-windows-x86_64.zip"
  def download_name(version, :windows, :arm64), do: "litestream-#{version}-windows-arm64.zip"
  def download_name(version, os, :amd64), do: "litestream-#{version}-#{os}-x86_64.tar.gz"
  def download_name(version, os, arch), do: "litestream-#{version}-#{os}-#{arch}.tar.gz"
end
