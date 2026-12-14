defmodule SpedEfd do
  @moduledoc """
  Generates the SPED Fiscal (EFD ICMS/IPI) file as text.

  A pure library: no database, no network, no process. It formats what it
  receives; it does not calculate taxes (the `E110` values come from the
  caller) and does not check them against the documents.

      document = %{
        header: %{cod_ver: "020", cod_fin: 0, dt_ini: ~D[2026-01-01], ...},
        company: %{...},
        documents: [%{ind_oper: "1", ..., items: [...], analytics: [...]}],
        ...
      }

      {:ok, bytes} = SpedEfd.build(document)
      File.write!("EFD.txt", bytes)

  See `SpedEfd.File` for the document shape and the rules for blocks and
  counts, `SpedEfd.Register` for one register, `SpedEfd.Field` for the value
  formatting and the Latin-1 policy, and `SpedEfd.Layout` for the layout data and
  its versions (`SpedEfd.Layout.version/1`).
  """

  @doc """
  Builds the file as ISO-8859-1 bytes, CRLF after every line.

  ## Options

    * `:encoding` - `:latin1` (default) or `:utf8`. The UTF-8 form holds only
      characters of the Latin-1 range, so the two carry the same text.
  """
  @spec build(SpedEfd.File.document(), keyword()) ::
          {:ok, binary()} | {:error, [SpedEfd.File.error()]}
  def build(document, opts \\ []) do
    case Keyword.get(opts, :encoding, :latin1) do
      :latin1 -> SpedEfd.File.render_latin1(document)
      :utf8 -> SpedEfd.File.render(document)
    end
  end

  @doc "The supported `COD_VER` values."
  @spec cod_vers() :: [String.t()]
  defdelegate cod_vers, to: SpedEfd.Layout

  @doc "The layout metadata of a `COD_VER`: validity, layout version and Guia Prático version."
  @spec layout_version(String.t()) :: map() | nil
  defdelegate layout_version(cod_ver), to: SpedEfd.Layout, as: :version
end
