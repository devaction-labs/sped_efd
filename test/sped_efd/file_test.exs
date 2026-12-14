defmodule SpedEfd.FileTest do
  use ExUnit.Case, async: true

  alias SpedEfd.GoldenDocument

  @fixture Path.join([__DIR__, "..", "fixtures", "efd_golden.txt"])
  @external_resource @fixture

  defp codes(lines), do: Enum.map(lines, fn "|" <> rest -> rest |> String.split("|") |> hd() end)

  describe "golden file" do
    test "matches the hand-written fixture byte for byte (ISO-8859-1, CRLF)" do
      assert {:ok, bytes} = SpedEfd.build(GoldenDocument.build())
      assert bytes == File.read!(@fixture)
    end

    test "the accent is one byte in Latin-1 and two in UTF-8" do
      assert {:ok, latin1} = SpedEfd.build(GoldenDocument.build())
      assert {:ok, utf8} = SpedEfd.build(GoldenDocument.build(), encoding: :utf8)
      assert :binary.match(latin1, <<"JOS", 0xC9, " LTDA">>) != :nomatch
      assert :binary.match(utf8, "JOSÉ LTDA") != :nomatch
      assert :unicode.characters_to_binary(latin1, :latin1, :utf8) == utf8
    end

    test "Bloco 9 counts and 9999 total" do
      assert {:ok, lines} = SpedEfd.File.lines(GoldenDocument.build())
      assert length(lines) == 73
      assert List.last(lines) == "|9999|73|"
      assert "|9990|40|" in lines

      block_9 = Enum.filter(lines, &String.starts_with?(&1, "|9"))
      assert length(block_9) == 40

      totals =
        for "|9900|" <> rest <- lines, into: %{} do
          [code, count, ""] = String.split(rest, "|")
          {code, String.to_integer(count)}
        end

      assert map_size(totals) == 37
      assert totals["9900"] == 37
      assert totals["9001"] == 1 and totals["9990"] == 1 and totals["9999"] == 1
      assert totals["C100"] == 1 and totals["C170"] == 1 and totals["C190"] == 1
      assert totals["D100"] == 1 and totals["D101"] == 1 and totals["D190"] == 1

      for {code, count} <- totals do
        assert Enum.count(codes(lines), &(&1 == code)) == count
      end
    end

    test "block closers count their own lines, 0000 and 9999 included in their blocks" do
      assert {:ok, lines} = SpedEfd.File.lines(GoldenDocument.build())
      assert "|0990|8|" in lines
      assert "|C990|5|" in lines
      assert "|D990|5|" in lines
      assert "|E990|4|" in lines
      assert "|1990|3|" in lines
      assert "|B990|2|" in lines
    end

    test "blocks come in order 0 B C D E G H K 1 9 with children after their parent" do
      assert {:ok, lines} = SpedEfd.File.lines(GoldenDocument.build())

      blocks =
        lines
        |> codes()
        |> Enum.map(&String.first/1)
        |> Enum.dedup()

      assert blocks == ~w(0 B C D E G H K 1 9)

      cs = lines |> codes() |> Enum.filter(&String.starts_with?(&1, "C"))
      assert cs == ~w(C001 C100 C170 C190 C990)

      ds = lines |> codes() |> Enum.filter(&String.starts_with?(&1, "D"))
      assert ds == ~w(D001 D100 D101 D190 D990)
      assert "|D001|0|" in lines
    end
  end

  describe "block D" do
    test "no transport documents: D is opener + closer with IND_MOV 1" do
      document = Map.delete(GoldenDocument.build(), :transport_documents)
      assert {:ok, lines} = SpedEfd.File.lines(document)
      assert ["|D001|1|", "|D990|2|"] = Enum.filter(lines, &String.starts_with?(&1, "|D"))
    end

    test "the CT-e of the golden file keeps its alphanumeric-capable key in 020" do
      document = GoldenDocument.build()
      [d100] = document.transport_documents
      key = "12ABC34501DE35" <> String.duplicate("0", 30)

      assert {:ok, lines} =
               SpedEfd.File.lines(%{document | transport_documents: [%{d100 | chv_cte: key}]})

      assert Enum.any?(lines, &String.contains?(&1, "|" <> key <> "|"))
    end

    test "D190 is required for a normal document, children are forbidden for a cancelled one" do
      document = GoldenDocument.build()
      [d100] = document.transport_documents

      assert {:error,
              [
                %{
                  register: "D100",
                  field: :analytics,
                  reason: {:required_child, "D190"},
                  path: [:transport_documents, 0]
                }
              ]} =
               SpedEfd.build(%{
                 document
                 | transport_documents: [Map.delete(d100, :analytics)]
               })

      cancelled = %{
        ind_oper: "1",
        ind_emit: "0",
        cod_mod: "67",
        cod_sit: "02",
        ser: "000",
        num_doc: 9,
        chv_cte: String.duplicate("1", 44)
      }

      for children <- [%{analytics: d100.analytics}, %{difal: d100.difal}] do
        assert {:error,
                [%{register: "D100", field: :cod_sit, reason: {:children_not_allowed, "02"}}]} =
                 SpedEfd.build(%{
                   document
                   | transport_documents: [Map.merge(cancelled, children)]
                 })
      end

      assert {:ok, lines} = SpedEfd.File.lines(%{document | transport_documents: [cancelled]})
      assert Enum.any?(lines, &String.starts_with?(&1, "|D100|1|0||67|02|000||9|"))
    end

    test "D101 is optional and its errors carry their path" do
      document = GoldenDocument.build()
      [d100] = document.transport_documents

      assert {:ok, lines} =
               SpedEfd.File.lines(%{document | transport_documents: [Map.delete(d100, :difal)]})

      assert ["D001", "D100", "D190", "D990"] ==
               lines |> codes() |> Enum.filter(&String.starts_with?(&1, "D"))

      bad = %{d100 | difal: Map.delete(d100.difal, :vl_icms_uf_dest)}

      assert {:error,
              [
                %{
                  register: "D101",
                  field: :vl_icms_uf_dest,
                  reason: :required,
                  path: [:transport_documents, 0, :difal]
                }
              ]} = SpedEfd.build(%{document | transport_documents: [bad]})
    end
  end

  describe "empty blocks" do
    test "no documents and no assessments: C and E are opener + closer with IND_MOV 1" do
      document = Map.drop(GoldenDocument.build(), [:documents, :assessments])
      assert {:ok, lines} = SpedEfd.File.lines(document)

      assert ["|C001|1|", "|C990|2|"] = Enum.filter(lines, &String.starts_with?(&1, "|C"))
      assert ["|E001|1|", "|E990|2|"] = Enum.filter(lines, &String.starts_with?(&1, "|E"))
      assert "|9999|#{length(lines)}|" == List.last(lines)
    end

    test "the minimum document still closes every block" do
      document = Map.take(GoldenDocument.build(), [:header, :company, :indicators])
      assert {:ok, lines} = SpedEfd.File.lines(document)
      assert Enum.at(lines, 1) == "|0001|0|"
      assert "|0990|4|" in lines
      assert "|9900|9900|" <> _ = Enum.find(lines, &String.starts_with?(&1, "|9900|9900|"))
    end
  end

  describe "layout selection" do
    defp with_header(changes) do
      document = GoldenDocument.build()
      %{document | header: Map.merge(document.header, changes)}
    end

    test "an 018 header with a 2026 DT_FIN is rejected" do
      assert {:error, [error]} = SpedEfd.build(with_header(%{cod_ver: "018"}))

      assert error == %{
               register: "0000",
               field: :cod_ver,
               reason:
                 {:cod_ver_period_mismatch,
                  %{cod_ver: "018", dt_fin: ~D[2026-01-31], expected: "020"}},
               path: [:header]
             }
    end

    test "020 for a 2025 period is rejected, 019 for 2025 is accepted" do
      changes = %{dt_ini: ~D[2025-01-01], dt_fin: ~D[2025-01-31]}

      assert {:error, [%{reason: {:cod_ver_period_mismatch, %{expected: "019"}}}]} =
               SpedEfd.build(with_header(changes))

      assert {:ok, _} = SpedEfd.build(with_header(Map.put(changes, :cod_ver, "019")))
    end

    test "021 and unknown versions are unsupported, a period without layout has no expected version" do
      assert {:error, [%{field: :cod_ver, reason: {:unsupported_cod_ver, "021"}}]} =
               SpedEfd.build(with_header(%{cod_ver: "021"}))

      changes = %{cod_ver: "020", dt_ini: ~D[2027-01-01], dt_fin: ~D[2027-01-31]}

      assert {:error, [%{reason: {:cod_ver_period_mismatch, %{expected: nil}}}]} =
               SpedEfd.build(with_header(changes))
    end

    test "missing or malformed COD_VER and DT_FIN" do
      assert {:error, [%{field: :cod_ver, reason: :required}]} =
               SpedEfd.build(with_header(%{cod_ver: nil}))

      assert {:error, [%{field: :dt_fin, reason: {:invalid, :date}}]} =
               SpedEfd.build(with_header(%{dt_fin: "31022026"}))

      assert {:error, [%{field: :cod_ver, reason: {:invalid, :integer}}]} =
               SpedEfd.build(with_header(%{cod_ver: "XYZ"}))
    end

    test "COD_VER as an integer is padded" do
      assert {:ok, [header | _]} = SpedEfd.File.lines(with_header(%{cod_ver: 20}))
      assert String.starts_with?(header, "|0000|020|")
    end
  end

  describe "errors" do
    test "register errors carry their place in the document" do
      document = GoldenDocument.build()
      [c100] = document.documents
      [c170] = c100.items
      c100 = %{c100 | items: [%{c170 | cfop: "51"}]}

      assert {:error, [error]} = SpedEfd.build(%{document | documents: [c100]})

      assert error == %{
               register: "C170",
               field: :cfop,
               reason: {:wrong_length, 4},
               path: [:documents, 0, :items, 0]
             }
    end

    test "required registers and unknown keys" do
      assert {:error, [%{register: "0000", field: nil, reason: :required, path: [:header]}]} =
               SpedEfd.build(%{bogus: 1})

      document = Map.take(GoldenDocument.build(), [:header]) |> Map.put(:bogus, 1)
      assert {:error, errors} = SpedEfd.build(document)
      assert %{register: "0005", field: nil, reason: :required, path: [:company]} in errors
      assert %{register: "1010", field: nil, reason: :required, path: [:indicators]} in errors
      assert %{register: nil, field: :bogus, reason: :unknown_key, path: []} in errors
    end

    test "E100 requires its E110" do
      document = GoldenDocument.build()
      [assessment] = document.assessments
      document = %{document | assessments: [Map.delete(assessment, :icms)]}

      assert {:error, [%{register: "E110", reason: :required, path: [:assessments, 0, :icms]}]} =
               SpedEfd.build(document)
    end

    test "C190 is required for a normal document, children are forbidden for a cancelled one" do
      document = GoldenDocument.build()
      [c100] = document.documents

      assert {:error, [%{register: "C100", field: :analytics, reason: {:required_child, "C190"}}]} =
               SpedEfd.build(%{document | documents: [Map.delete(c100, :analytics)]})

      cancelled = %{
        ind_oper: "1",
        ind_emit: "0",
        cod_mod: "55",
        cod_sit: "02",
        num_doc: 9,
        chv_nfe: String.duplicate("1", 44),
        analytics: c100.analytics
      }

      assert {:error,
              [%{register: "C100", field: :cod_sit, reason: {:children_not_allowed, "02"}}]} =
               SpedEfd.build(%{document | documents: [cancelled]})

      assert {:ok, _} =
               SpedEfd.build(%{document | documents: [Map.delete(cancelled, :analytics)]})
    end

    test "text outside Latin-1 is an error, never a crash" do
      document = GoldenDocument.build()
      header = %{document.header | nome: "ACME € LTDA"}

      assert {:error, [%{register: "0000", field: :nome, reason: {:unsupported_char, 0x20AC}}]} =
               SpedEfd.build(%{document | header: header})
    end

    test "a document that is not a map" do
      assert {:error, [%{reason: :invalid_document}]} = SpedEfd.build(:nope)
    end
  end
end
