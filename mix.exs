defmodule SpedEfd.MixProject do
  use Mix.Project

  @version "0.1.1"
  @source_url "https://github.com/devaction-labs/sped_efd"

  def project do
    [
      app: :sped_efd,
      version: @version,
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      elixirc_paths: elixirc_paths(Mix.env()),
      name: "sped_efd",
      source_url: @source_url,
      description:
        "Generates the SPED Fiscal (EFD ICMS/IPI) text file: layout-driven registers, " <>
          "block openers/closers, Bloco 9 totals and ISO-8859-1 output. " <>
          "Pure formatting: it does not calculate taxes.",
      package: [
        licenses: ["Apache-2.0"],
        files: ~w(lib priv/layouts mix.exs README.md CHANGELOG.md LICENSE),
        links: %{"GitHub" => @source_url, "Changelog" => @source_url <> "/blob/main/CHANGELOG.md"}
      ],
      docs: [
        main: "readme",
        extras: ["README.md", "CHANGELOG.md", "LICENSE"],
        source_ref: "v#{@version}"
      ],
      aliases: aliases()
    ]
  end

  # `mix test` inside an alias would otherwise run in :dev and abort.
  def cli do
    [preferred_envs: [precommit: :test]]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  def application do
    [extra_applications: [:logger]]
  end

  defp deps do
    [
      {:decimal, "~> 2.0 or ~> 3.0"},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp aliases do
    [
      precommit: [
        "compile --warnings-as-errors",
        "format --check-formatted",
        "credo --strict",
        "test"
      ]
    ]
  end
end
