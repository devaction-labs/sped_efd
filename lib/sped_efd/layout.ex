defmodule SpedEfd.Layout do
  @moduledoc """
  The EFD ICMS/IPI layouts as data, one per `COD_VER`.

  Each layout file in `priv/layouts` is embedded at compile time
  (`@external_resource`), so every lookup is a literal, not a parse. They cover
  only the registers phase 1 of this library emits: `0000`, `0001`, `0005`,
  `0100`, `0150`, `0190`, `0200`, `0990`, `C001`, `C100`, `C101`, `C170`, `C190`,
  `C990`, `D100`, `D101`, `D190`, `E001`, `E100`, `E110`, `E200`, `E210`, `E220`, `E300`, `E310`,
  `E316`, `E990`, `H005`, `H010`, `H020`, `H030`, `1001`, `1010`, `1990`, `9001`,
  `9900`, `9990`, `9999` and the openers/closers of the blocks B, D, G, H and K.

  ## Version table

  The `COD_VER` of register `0000` is validated against `DT_FIN`, so the table
  below decides which layout a file uses and whether the header is consistent.

  | COD_VER | Valid from | Valid to   | Layout file | Source of the dates |
  |---------|------------|------------|-------------|---------------------|
  | 018     | 2024-01-01 | 2024-12-31 | `efd_icms_ipi_018.json` | `sped-efd` `vigencias.json` (018 = 1.17, from 01012024) |
  | 019     | 2025-01-01 | 2025-12-31 | `efd_icms_ipi_018.json` | Inferred: one layout per year since 002 (2009), and the Guia 3.1.8 is the 2025 one. Not stated in any source file |
  | 020     | 2026-01-01 | 2026-12-31 | `efd_icms_ipi_020.json` | NT 2025.001, Ato COTEPE/ICMS 79/2025 |

  COD_VER 021 (2027, NT 2026.001) is not supported until its Guia Prático is
  published. Earlier versions (017 and before) are not supported either.
  """

  alias SpedEfd.Layout.{FieldSpec, RegisterSpec}

  @versions [
    %{cod_ver: "018", from: ~D[2024-01-01], to: ~D[2024-12-31], file: "efd_icms_ipi_018.json"},
    %{cod_ver: "019", from: ~D[2025-01-01], to: ~D[2025-12-31], file: "efd_icms_ipi_018.json"},
    %{cod_ver: "020", from: ~D[2026-01-01], to: ~D[2026-12-31], file: "efd_icms_ipi_020.json"}
  ]

  @files @versions |> Enum.map(& &1.file) |> Enum.uniq()
  @layouts_dir Path.join([__DIR__, "..", "..", "priv", "layouts"])

  for file <- @files do
    @external_resource Path.join(@layouts_dir, file)
  end

  @raw Map.new(@files, fn file ->
         {file, @layouts_dir |> Path.join(file) |> File.read!() |> JSON.decode!()}
       end)

  @field_types %{
    "string" => :string,
    "integer" => :integer,
    "decimal" => :decimal,
    "date" => :date
  }

  # The layout files are trusted data embedded at build time, so atoms are made
  # from them here and never from user input.
  @layouts (for entry <- @versions, into: %{} do
              raw = Map.fetch!(@raw, entry.file)

              registers =
                for {code, reg} <- raw["registers"], into: %{} do
                  fields =
                    for f <- reg["fields"] do
                      %FieldSpec{
                        name: String.to_atom(f["name"]),
                        type: Map.fetch!(@field_types, f["type"]),
                        size: f["size"],
                        decimals: f["decimals"],
                        fixed?: f["fixed"],
                        required?: f["required"],
                        required_when:
                          case f["required_when"] do
                            nil ->
                              nil

                            %{"field" => field, "values" => values} ->
                              {String.to_atom(field), values}
                          end
                      }
                    end

                  {code,
                   %RegisterSpec{
                     code: code,
                     block: reg["block"],
                     level: reg["level"],
                     parent: reg["parent"],
                     occurrence: reg["occurrence"],
                     fields: fields,
                     exactly_one_of:
                       for(
                         group <- reg["exactly_one_of"] || [],
                         do: Enum.map(group, &String.to_atom/1)
                       )
                   }}
                end

              {entry.cod_ver,
               %{
                 registers: registers,
                 block_order: raw["block_order"],
                 version: %{
                   layout: raw["layout"],
                   cod_ver: entry.cod_ver,
                   valid_from: entry.from,
                   valid_to: entry.to,
                   layout_version: raw["layout_version"],
                   guia_pratico: raw["guia_pratico"]["version"],
                   guia_pratico_updated: raw["guia_pratico"]["updated"],
                   file: entry.file,
                   provenance: raw["provenance"]
                 }
               }}
            end)

  @block_order @raw
               |> Map.values()
               |> Enum.map(& &1["block_order"])
               |> Enum.uniq()
               |> List.first()

  @type cod_ver :: String.t()

  @doc "The supported `COD_VER` values, in order."
  @spec cod_vers() :: [cod_ver()]
  def cod_vers, do: Enum.map(@versions, & &1.cod_ver)

  @doc """
  The `COD_VER` whose validity contains `date` (the `DT_FIN` of the file), or
  `:error` when no supported layout covers it.

  ## Examples

      iex> SpedEfd.Layout.cod_ver_for(~D[2026-01-31])
      {:ok, "020"}
      iex> SpedEfd.Layout.cod_ver_for(~D[2027-01-31])
      :error
  """
  @spec cod_ver_for(Date.t()) :: {:ok, cod_ver()} | :error
  def cod_ver_for(%Date{} = date) do
    case Enum.find(
           @versions,
           &(Date.compare(date, &1.from) != :lt and Date.compare(date, &1.to) != :gt)
         ) do
      nil -> :error
      entry -> {:ok, entry.cod_ver}
    end
  end

  @doc "Whether `cod_ver` is a supported layout."
  @spec supported?(term()) :: boolean()
  def supported?(cod_ver), do: is_map_key(@layouts, cod_ver)

  @doc """
  Metadata of a layout: `:cod_ver`, `:valid_from`, `:valid_to`,
  `:layout_version` (`nil` when no source states it), `:guia_pratico`,
  `:guia_pratico_updated`, `:file` and `:provenance`.
  """
  @spec version(cod_ver()) :: map() | nil
  def version(cod_ver) do
    case @layouts do
      %{^cod_ver => layout} -> layout.version
      _ -> nil
    end
  end

  @doc "Block letters in the order the file must carry them: `0, B, C, D, E, G, H, K, 1, 9`."
  @spec block_order() :: [String.t()]
  def block_order, do: @block_order

  @doc "The spec of a register code in a layout, or `nil` when it is not covered."
  @spec register(cod_ver(), String.t()) :: RegisterSpec.t() | nil
  def register(cod_ver, code) when is_binary(code) do
    case @layouts do
      %{^cod_ver => %{registers: registers}} -> Map.get(registers, code)
      _ -> nil
    end
  end

  @doc "Like `register/2`, raising `ArgumentError` for a version or code outside the layouts."
  @spec register!(cod_ver(), String.t()) :: RegisterSpec.t()
  def register!(cod_ver, code) do
    register(cod_ver, code) ||
      raise ArgumentError, "register #{inspect(code)} is not in layout #{inspect(cod_ver)}"
  end

  @doc "Every register code a layout covers, sorted."
  @spec codes(cod_ver()) :: [String.t()]
  def codes(cod_ver),
    do: @layouts |> Map.fetch!(cod_ver) |> Map.fetch!(:registers) |> Map.keys() |> Enum.sort()

  @doc "The ordered `SpedEfd.Layout.FieldSpec` list of a register."
  @spec fields(cod_ver(), String.t()) :: [FieldSpec.t()]
  def fields(cod_ver, code), do: register!(cod_ver, code).fields

  @doc "Hierarchy of a register: `{level, parent}`."
  @spec hierarchy(cod_ver(), String.t()) :: {0..3, String.t() | nil}
  def hierarchy(cod_ver, code) do
    spec = register!(cod_ver, code)
    {spec.level, spec.parent}
  end
end
