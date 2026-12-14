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
      assert length(lines) == 100
      assert List.last(lines) == "|9999|100|"
      assert "|9990|52|" in lines

      block_9 = Enum.filter(lines, &String.starts_with?(&1, "|9"))
      assert length(block_9) == 52

      totals =
        for "|9900|" <> rest <- lines, into: %{} do
          [code, count, ""] = String.split(rest, "|")
          {code, String.to_integer(count)}
        end

      assert map_size(totals) == 49
      assert totals["9900"] == 49
      assert totals["9001"] == 1 and totals["9990"] == 1 and totals["9999"] == 1
      assert totals["C100"] == 2 and totals["C170"] == 1 and totals["C190"] == 2
      assert totals["C101"] == 1
      assert totals["D100"] == 1 and totals["D101"] == 1 and totals["D190"] == 1

      for code <- ~w(E111 E116 E200 E210 E220 E250 E300 E310 E316 H005) do
        assert totals[code] == 1
      end

      assert totals["H010"] == 2

      for {code, count} <- totals do
        assert Enum.count(codes(lines), &(&1 == code)) == count
      end
    end

    test "block closers count their own lines, 0000 and 9999 included in their blocks" do
      assert {:ok, lines} = SpedEfd.File.lines(GoldenDocument.build())
      assert "|0990|8|" in lines
      assert "|C990|8|" in lines
      assert "|D990|5|" in lines
      assert "|E990|13|" in lines
      assert "|H990|5|" in lines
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
      assert cs == ~w(C001 C100 C170 C190 C100 C101 C190 C990)

      ds = lines |> codes() |> Enum.filter(&String.starts_with?(&1, "D"))
      assert ds == ~w(D001 D100 D101 D190 D990)
      assert "|D001|0|" in lines

      es = lines |> codes() |> Enum.filter(&String.starts_with?(&1, "E"))
      assert es == ~w(E001 E100 E110 E111 E116 E200 E210 E220 E250 E300 E310 E316 E990)
      assert "|E001|0|" in lines

      hs = lines |> codes() |> Enum.filter(&String.starts_with?(&1, "H"))
      assert hs == ~w(H001 H005 H010 H010 H990)
      assert "|H001|0|" in lines
    end
  end

  describe "NFC-e (C100 with COD_MOD 65)" do
    defp nfce_document do
      document = GoldenDocument.build()
      [first, _second] = document.documents
      [analytic] = first.analytics

      nfce =
        first
        |> Map.drop([
          :cod_part,
          :items,
          :vl_bc_icms_st,
          :vl_icms_st,
          :vl_ipi,
          :vl_pis,
          :vl_cofins
        ])
        |> Map.drop([:vl_pis_st, :vl_cofins_st])
        |> Map.merge(%{
          cod_mod: "65",
          num_doc: 77,
          chv_nfe: "35260111222333000181650010000000771000000771",
          analytics: [analytic]
        })

      {nfce, %{document | documents: [nfce]}}
    end

    test "a C100 with C190 only passes, without COD_PART" do
      {_nfce, document} = nfce_document()
      assert {:ok, lines} = SpedEfd.File.lines(document)

      assert lines |> codes() |> Enum.filter(&String.starts_with?(&1, "C")) ==
               ~w(C001 C100 C190 C990)

      assert Enum.any?(lines, &String.starts_with?(&1, "|C100|1|0||65|00|1|77|"))
    end

    test "a COD_PART on the NFC-e is an error with its place" do
      {nfce, document} = nfce_document()

      assert {:error,
              [
                %{
                  register: "C100",
                  field: :cod_part,
                  reason: {:not_allowed_when, {:cod_mod, "65"}},
                  path: [:documents, 0]
                }
              ]} = SpedEfd.build(%{document | documents: [Map.put(nfce, :cod_part, "CLI001")]})
    end

    test "the same document as a NF-e (55) still needs its COD_PART" do
      {nfce, document} = nfce_document()

      assert {:error, [%{register: "C100", field: :cod_part, reason: :required}]} =
               SpedEfd.build(%{document | documents: [%{nfce | cod_mod: "55"}]})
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

    test "C101 comes right after its C100 and before C170 and C190" do
      document = GoldenDocument.build()
      [first, second] = document.documents
      assert {:ok, lines} = SpedEfd.File.lines(document)

      assert Enum.at(lines, Enum.find_index(lines, &String.starts_with?(&1, "|C101|")) - 1) =~
               ~r/^\|C100\|1\|0\|CLI001\|55\|00\|1\|1235\|/

      assert "|C101|4,00|16,00|0,00|" in lines

      with_difal = Map.put(first, :difal, second.difal)
      assert {:ok, lines} = SpedEfd.File.lines(%{document | documents: [with_difal]})

      assert ~w(C001 C100 C101 C170 C190 C990) ==
               lines |> codes() |> Enum.filter(&String.starts_with?(&1, "C"))
    end

    test "C101 is optional and its errors carry their path" do
      document = GoldenDocument.build()
      [first, second] = document.documents

      assert {:ok, lines} =
               SpedEfd.File.lines(%{document | documents: [first, Map.delete(second, :difal)]})

      refute Enum.any?(lines, &String.starts_with?(&1, "|C101|"))

      bad = %{second | difal: Map.delete(second.difal, :vl_icms_uf_dest)}

      assert {:error,
              [
                %{
                  register: "C101",
                  field: :vl_icms_uf_dest,
                  reason: :required,
                  path: [:documents, 1, :difal]
                }
              ]} = SpedEfd.build(%{document | documents: [first, bad]})

      too_precise = %{second | difal: %{second.difal | vl_fcp_uf_dest: Decimal.new("1.005")}}

      assert {:error,
              [%{register: "C101", field: :vl_fcp_uf_dest, path: [:documents, 1, :difal]}]} =
               SpedEfd.build(%{document | documents: [first, too_precise]})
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
      document =
        Map.drop(GoldenDocument.build(), [
          :documents,
          :assessments,
          :st_assessments,
          :difal_assessments
        ])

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

  describe "Bloco H" do
    defp h_codes(lines),
      do: lines |> codes() |> Enum.filter(&String.starts_with?(&1, "H"))

    defp inventory(mot_inv, items, changes \\ %{}) do
      Map.merge(
        %{
          dt_inv: ~D[2026-01-31],
          vl_inv: Decimal.new("100.00"),
          mot_inv: mot_inv,
          items: items
        },
        changes
      )
    end

    defp inventory_item(changes \\ %{}) do
      Map.merge(
        %{
          cod_item: "PROD001",
          unid: "UN",
          qtd: Decimal.new("4"),
          vl_unit: Decimal.new("25"),
          vl_item: Decimal.new("100.00"),
          ind_prop: "0"
        },
        changes
      )
    end

    defp with_inventories(inventories),
      do: Map.put(GoldenDocument.build(), :inventories, inventories)

    defp inventory_errors(inventories) do
      assert {:error, errors} = SpedEfd.File.lines(with_inventories(inventories))
      errors
    end

    test "no inventories: H is opener + closer with IND_MOV 1" do
      document = Map.delete(GoldenDocument.build(), :inventories)
      assert {:ok, lines} = SpedEfd.File.lines(document)
      assert ["|H001|1|", "|H990|2|"] = Enum.filter(lines, &String.starts_with?(&1, "|H"))
      assert "|9900|H001|1|" in lines
      refute "|9900|H005|1|" in lines
    end

    test "an empty list is the same as none" do
      assert {:ok, lines} = SpedEfd.File.lines(with_inventories([]))
      assert ["|H001|1|", "|H990|2|"] = Enum.filter(lines, &String.starts_with?(&1, "|H"))
    end

    test "H020 under an H010 of a MOT_INV 02 inventory, H030 under a MOT_INV 06 one" do
      icms = %{cst_icms: "060", bc_icms: Decimal.new("25"), vl_icms: Decimal.new("4.5")}

      st_info = %{
        vl_icms_op: Decimal.new("1.5"),
        vl_bc_icms_st: Decimal.new("20"),
        vl_icms_st: Decimal.new("3.6"),
        vl_fcp: Decimal.new("0.4")
      }

      document =
        with_inventories([
          inventory("02", [inventory_item(%{icms: icms}), inventory_item()], %{
            vl_inv: Decimal.new("200.00")
          }),
          inventory("06", [inventory_item(%{st_info: st_info})])
        ])

      assert {:ok, lines} = SpedEfd.File.lines(document)
      assert h_codes(lines) == ~w(H001 H005 H010 H020 H010 H005 H010 H030 H990)
      assert "|H020|060|25,00|4,50|" in lines
      assert "|H030|1,500000|20,000000|3,600000|0,400000|" in lines
      assert "|9900|H010|3|" in lines
      assert "|9900|H020|1|" in lines
      assert "|9900|H030|1|" in lines
      assert "|H990|9|" in lines
      assert List.last(lines) == "|9999|#{length(lines)}|"
    end

    test "H020 is required on every item of MOT_INV 03, 04 and 05, optional for 02 and 01" do
      for mot <- ~w(03 04 05) do
        assert [
                 %{
                   register: "H010",
                   field: :icms,
                   reason: {:required_child, "H020"},
                   path: [:inventories, 0, :items, 0]
                 }
               ] == inventory_errors([inventory(mot, [inventory_item()])])
      end

      for mot <- ~w(01 02) do
        assert {:ok, _} =
                 SpedEfd.File.lines(with_inventories([inventory(mot, [inventory_item()])]))
      end
    end

    test "H030 is required for MOT_INV 06 and not allowed for the other motives" do
      assert [%{register: "H010", field: :st_info, reason: {:required_child, "H030"}}] =
               inventory_errors([inventory("06", [inventory_item()])])

      st_info = Map.new(~w(vl_icms_op vl_bc_icms_st vl_icms_st vl_fcp)a, &{&1, 1})

      assert [
               %{
                 register: "H010",
                 field: :st_info,
                 reason: {:not_allowed_for_mot_inv, "01"},
                 path: [:inventories, 0, :items, 0]
               }
             ] ==
               inventory_errors([inventory("01", [inventory_item(%{st_info: st_info})])])
    end

    test "VL_INV above zero requires an H010, zero takes none" do
      assert [
               %{
                 register: "H005",
                 field: :items,
                 reason: {:required_child, "H010"},
                 path: [:inventories, 0]
               }
             ] == inventory_errors([inventory("01", [])])

      assert [%{field: :items, reason: {:required_child, "H010"}}] =
               inventory_errors([inventory("01", nil)])

      assert [%{field: :items, reason: {:children_not_allowed, :zero_inventory}}] =
               inventory_errors([inventory("01", [inventory_item()], %{vl_inv: 0})])

      assert {:ok, lines} =
               SpedEfd.File.lines(with_inventories([inventory("01", [], %{vl_inv: 0})]))

      assert h_codes(lines) == ~w(H001 H005 H990)
      assert "|H005|31012026|0,00|01|" in lines
    end

    test "VL_INV must be the sum of the VL_ITEM" do
      assert [
               %{
                 register: "H005",
                 field: :vl_inv,
                 reason: {:vl_inv_mismatch, %{expected: expected}},
                 path: [:inventories, 0]
               }
             ] = inventory_errors([inventory("01", [inventory_item()], %{vl_inv: 99})])

      assert Decimal.eq?(expected, 100)

      two = [
        inventory_item(%{vl_item: Decimal.new("0.10")}),
        inventory_item(%{vl_item: Decimal.new("0.20")})
      ]

      assert {:ok, _} =
               SpedEfd.File.lines(
                 with_inventories([inventory("01", two, %{vl_inv: Decimal.new("0.30")})])
               )
    end

    test "COD_PART is required when IND_PROP is 1 or 2, with the path of the item" do
      for ind_prop <- ~w(1 2) do
        assert [
                 %{
                   register: "H010",
                   field: :cod_part,
                   reason: :required,
                   path: [:inventories, 0, :items, 1]
                 }
               ] ==
                 inventory_errors([
                   inventory("01", [
                     inventory_item(%{vl_item: 40, ind_prop: "0"}),
                     inventory_item(%{vl_item: 60, ind_prop: ind_prop})
                   ])
                 ])
      end
    end

    test "H010 quantities take 3 decimals and unit values 6, nothing is rounded" do
      item = inventory_item(%{qtd: Decimal.new("1.0001")})

      assert [%{register: "H010", field: :qtd, reason: {:too_many_decimals, 3}}] =
               inventory_errors([inventory("01", [item])])

      item = inventory_item(%{vl_unit: Decimal.new("1.0000001")})

      assert [%{register: "H010", field: :vl_unit, reason: {:too_many_decimals, 6}}] =
               inventory_errors([inventory("01", [item])])
    end

    test "DT_INV may not be after the DT_FIN of 0000" do
      assert [
               %{
                 register: "H005",
                 field: :dt_inv,
                 reason: {:after_dt_fin, ~D[2026-01-31]},
                 path: [:inventories, 0]
               }
             ] ==
               inventory_errors([inventory("01", [inventory_item()], %{dt_inv: ~D[2026-02-01]})])
    end

    test "an inventory at the end of the period cannot be presented after the second month" do
      # DT_FIN is 31/01/2026: December and November are inside the two months
      for dt_inv <- [~D[2025-12-31], ~D[2025-11-30]] do
        inventories = [inventory("01", [inventory_item()], %{dt_inv: dt_inv})]
        assert {:ok, _} = SpedEfd.File.lines(with_inventories(inventories))
      end

      october = %{dt_inv: ~D[2025-10-31]}

      assert [%{register: "H005", field: :dt_inv, reason: :inventory_too_late}] =
               inventory_errors([inventory("01", [inventory_item()], october)])

      # the limit is of MOT_INV 01 only
      icms = %{cst_icms: "000", bc_icms: 0, vl_icms: 0}

      assert {:ok, _} =
               SpedEfd.File.lines(
                 with_inventories([inventory("03", [inventory_item(%{icms: icms})], october)])
               )
    end

    test "errors carry the path of the H020 and H030" do
      assert [
               %{register: "H020", field: :cst_icms, reason: :required, path: path}
               | _
             ] =
               inventory_errors([
                 inventory("02", [inventory_item(%{icms: %{bc_icms: 1, vl_icms: 1}})])
               ])

      assert path == [:inventories, 0, :items, 0, :icms]
    end

    test "the lists must be lists" do
      assert [%{register: "H005", field: :inventories, reason: :invalid_list, path: []}] =
               (fn ->
                  assert {:error, errors} =
                           SpedEfd.File.lines(Map.put(GoldenDocument.build(), :inventories, %{}))

                  errors
                end).()

      assert [%{register: "H010", field: :items, reason: :invalid_list, path: [:inventories, 0]}] =
               inventory_errors([inventory("01", %{}, %{vl_inv: 0})])
    end
  end

  describe "layout selection" do
    defp with_header(changes) do
      # the E200/E300 and DT_INV dates are checked against the header, which these tests move
      document =
        Map.drop(GoldenDocument.build(), [:st_assessments, :difal_assessments, :inventories])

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

  describe "E200 and E300 groups" do
    defp e_codes(lines),
      do: lines |> codes() |> Enum.filter(&String.starts_with?(&1, "E"))

    test "E100 group, then E200 group, then E300 group, whatever the order of the map keys" do
      document = GoldenDocument.build()
      [st] = document.st_assessments
      [difal] = document.difal_assessments

      document = %{
        document
        | st_assessments: [st, %{st | uf: "MG"}],
          difal_assessments: [difal, %{difal | uf: "MG"}]
      }

      assert {:ok, lines} = SpedEfd.File.lines(document)

      assert e_codes(lines) ==
               ~w(E001 E100 E110 E111 E116 E200 E210 E220 E250 E200 E210 E220 E250 E300 E310 E316 E300 E310 E316 E990)

      assert "|E990|20|" in lines
      assert "|E200|MG|01012026|31012026|" in lines
      assert "|9900|E200|2|" in lines
      assert "|9900|E316|2|" in lines
      assert "|9900|E250|2|" in lines
      assert List.last(lines) == "|9999|107|"
    end

    test "only the new groups still open block E with IND_MOV 0" do
      document = Map.drop(GoldenDocument.build(), [:assessments, :st_assessments])
      assert {:ok, lines} = SpedEfd.File.lines(document)
      assert e_codes(lines) == ~w(E001 E300 E310 E316 E990)
      assert "|E001|0|" in lines

      document = Map.drop(GoldenDocument.build(), [:assessments, :difal_assessments])
      assert {:ok, lines} = SpedEfd.File.lines(document)
      assert e_codes(lines) == ~w(E001 E200 E210 E220 E250 E990)
    end

    test "none of them: block E is empty with IND_MOV 1" do
      document =
        Map.drop(GoldenDocument.build(), [:assessments, :st_assessments, :difal_assessments])

      assert {:ok, lines} = SpedEfd.File.lines(document)
      assert ["|E001|1|", "|E990|2|"] = Enum.filter(lines, &String.starts_with?(&1, "|E"))
    end

    test "E220 is optional" do
      document = GoldenDocument.build()
      [st] = document.st_assessments
      st = %{st | icms_st: Map.delete(st.icms_st, :adjustments)}
      assert {:ok, lines} = SpedEfd.File.lines(%{document | st_assessments: [st]})
      assert e_codes(lines) == ~w(E001 E100 E110 E111 E116 E200 E210 E250 E300 E310 E316 E990)
    end

    test "E210 and E310 are required under their parent" do
      document = GoldenDocument.build()
      [st] = document.st_assessments
      [difal] = document.difal_assessments

      assert {:error,
              [%{register: "E210", reason: :required, path: [:st_assessments, 0, :icms_st]}]} =
               SpedEfd.build(%{document | st_assessments: [Map.delete(st, :icms_st)]})

      assert {:error,
              [%{register: "E310", reason: :required, path: [:difal_assessments, 0, :difal]}]} =
               SpedEfd.build(%{document | difal_assessments: [Map.delete(difal, :difal)]})
    end

    test "errors carry their place under the E200 and E300 groups" do
      document = GoldenDocument.build()
      [st] = document.st_assessments
      [difal] = document.difal_assessments
      [adjustment] = st.icms_st.adjustments
      [obligation] = difal.difal.obligations

      st = put_in(st.icms_st.adjustments, [%{adjustment | cod_aj_apur: "RJ1"}])
      difal = put_in(difal.difal.obligations, [Map.delete(obligation, :cod_rec)])

      assert {:error, errors} =
               SpedEfd.build(%{document | st_assessments: [st], difal_assessments: [difal]})

      assert %{
               register: "E220",
               field: :cod_aj_apur,
               reason: {:wrong_length, 8},
               path: [:st_assessments, 0, :icms_st, :adjustments, 0]
             } in errors

      assert %{
               register: "E316",
               field: :cod_rec,
               reason: :required,
               path: [:difal_assessments, 0, :difal, :obligations, 0]
             } in errors
    end

    test "an amount due on E310 requires an E316" do
      document = GoldenDocument.build()
      [difal] = document.difal_assessments

      for obligations <- [[], nil] do
        difal = %{difal | difal: Map.put(difal.difal, :obligations, obligations)}

        assert {:error,
                [
                  %{
                    register: "E310",
                    field: :obligations,
                    reason: {:required_child, "E316"},
                    path: [:difal_assessments, 0, :difal]
                  }
                ]} = SpedEfd.build(%{document | difal_assessments: [difal]})
      end

      # FCP only, and extra-apuration only, count as an amount due too
      for field <- [:vl_recol_fcp, :deb_esp_difal, :deb_esp_fcp] do
        zeroed =
          Map.merge(difal.difal, %{vl_recol_difal: 0, vl_recol_fcp: 0, obligations: nil})

        difal = %{difal | difal: Map.put(zeroed, field, Decimal.new("1.00"))}

        assert {:error, [%{reason: {:required_child, "E316"}}]} =
                 SpedEfd.build(%{document | difal_assessments: [difal]})
      end
    end

    test "no amount due: E316 is optional" do
      document = GoldenDocument.build()
      [difal] = document.difal_assessments

      zeroed =
        Map.merge(difal.difal, %{
          ind_mov_fcp_difal: "0",
          vl_recol_difal: 0,
          vl_recol_fcp: 0,
          obligations: []
        })

      assert {:ok, lines} =
               SpedEfd.File.lines(%{document | difal_assessments: [%{difal | difal: zeroed}]})

      assert e_codes(lines) == ~w(E001 E100 E110 E111 E116 E200 E210 E220 E250 E300 E310 E990)
    end

    test "E111 and E116 follow E110, E250 follows E220, in the order of the Guia hierarchy" do
      assert {:ok, lines} = SpedEfd.File.lines(GoldenDocument.build())

      assert e_codes(lines) ==
               ~w(E001 E100 E110 E111 E116 E200 E210 E220 E250 E300 E310 E316 E990)

      assert "|E111|SP000001|Outros debitos|10,00|" in lines
      assert "|E116|000|274,00|10022026|046-2|||||012026|" in lines
      assert "|E250|001|120,00|10022026|100050|||||012026|" in lines
    end

    test "E111 is optional and takes many lines, E116 and E250 take many too" do
      document = GoldenDocument.build()
      [assessment] = document.assessments
      [st] = document.st_assessments
      [e111] = assessment.icms.adjustments
      [e116] = assessment.icms.obligations
      [e250] = st.icms_st.obligations

      icms =
        assessment.icms
        |> Map.delete(:adjustments)
        |> Map.put(:obligations, [
          %{e116 | vl_or: Decimal.new("100.00")},
          %{e116 | vl_or: Decimal.new("174.00")}
        ])

      assert {:ok, lines} =
               SpedEfd.File.lines(%{document | assessments: [%{assessment | icms: icms}]})

      assert e_codes(lines) |> Enum.take(5) == ~w(E001 E100 E110 E116 E116)

      icms = Map.put(assessment.icms, :adjustments, [e111, %{e111 | cod_aj_apur: "SP000002"}])
      st_icms = Map.put(st.icms_st, :obligations, [e250, %{e250 | cod_or: "002"}])

      assert {:ok, lines} =
               SpedEfd.File.lines(%{
                 document
                 | assessments: [%{assessment | icms: icms}],
                   st_assessments: [%{st | icms_st: st_icms}]
               })

      assert e_codes(lines) ==
               ~w(E001 E100 E110 E111 E111 E116 E200 E210 E220 E250 E250 E300 E310 E316 E990)
    end

    test "an amount to pay on E110 requires an E116" do
      document = GoldenDocument.build()
      [assessment] = document.assessments

      for obligations <- [[], nil] do
        icms = Map.put(assessment.icms, :obligations, obligations)

        assert {:error,
                [
                  %{
                    register: "E110",
                    field: :obligations,
                    reason: {:required_child, "E116"},
                    path: [:assessments, 0, :icms]
                  }
                ]} = SpedEfd.build(%{document | assessments: [%{assessment | icms: icms}]})
      end

      # DEB_ESP alone is an amount to pay too
      icms =
        Map.merge(assessment.icms, %{
          vl_icms_recolher: 0,
          deb_esp: Decimal.new("1.00"),
          obligations: nil
        })

      assert {:error, [%{reason: {:required_child, "E116"}}]} =
               SpedEfd.build(%{document | assessments: [%{assessment | icms: icms}]})
    end

    test "nothing to pay: E116 is optional" do
      document = GoldenDocument.build()
      [assessment] = document.assessments

      icms =
        Map.merge(assessment.icms, %{
          vl_icms_recolher: 0,
          vl_sld_apurado: 0,
          vl_tot_debitos: 0,
          obligations: nil
        })

      assert {:ok, lines} =
               SpedEfd.File.lines(%{document | assessments: [%{assessment | icms: icms}]})

      assert e_codes(lines) |> Enum.take(4) == ~w(E001 E100 E110 E111)
    end

    test "an amount to pay on E210 requires an E250" do
      document = GoldenDocument.build()
      [st] = document.st_assessments

      for obligations <- [[], nil] do
        icms_st = Map.put(st.icms_st, :obligations, obligations)

        assert {:error,
                [
                  %{
                    register: "E210",
                    field: :obligations,
                    reason: {:required_child, "E250"},
                    path: [:st_assessments, 0, :icms_st]
                  }
                ]} = SpedEfd.build(%{document | st_assessments: [%{st | icms_st: icms_st}]})
      end

      icms_st =
        Map.merge(st.icms_st, %{
          vl_icms_recol_st: 0,
          deb_esp_st: Decimal.new("1.00"),
          obligations: nil
        })

      assert {:error, [%{reason: {:required_child, "E250"}}]} =
               SpedEfd.build(%{document | st_assessments: [%{st | icms_st: icms_st}]})

      icms_st = Map.merge(st.icms_st, %{vl_icms_recol_st: 0, obligations: nil})

      assert {:ok, _lines} =
               SpedEfd.File.lines(%{document | st_assessments: [%{st | icms_st: icms_st}]})
    end

    test "errors of E111, E116 and E250 carry their place" do
      document = GoldenDocument.build()
      [assessment] = document.assessments
      [st] = document.st_assessments
      [e111] = assessment.icms.adjustments
      [e116] = assessment.icms.obligations
      [e250] = st.icms_st.obligations

      icms = %{
        assessment.icms
        | adjustments: [%{e111 | cod_aj_apur: "SP1"}],
          obligations: [Map.delete(e116, :cod_rec)]
      }

      st_icms = %{st.icms_st | obligations: [Map.delete(e250, :mes_ref)]}

      assert {:error, errors} =
               SpedEfd.build(%{
                 document
                 | assessments: [%{assessment | icms: icms}],
                   st_assessments: [%{st | icms_st: st_icms}]
               })

      assert %{
               register: "E111",
               field: :cod_aj_apur,
               reason: {:wrong_length, 8},
               path: [:assessments, 0, :icms, :adjustments, 0]
             } in errors

      assert %{
               register: "E116",
               field: :cod_rec,
               reason: :required,
               path: [:assessments, 0, :icms, :obligations, 0]
             } in errors

      assert %{
               register: "E250",
               field: :mes_ref,
               reason: :required,
               path: [:st_assessments, 0, :icms_st, :obligations, 0]
             } in errors
    end

    test "E111, E116 and E250 must be lists" do
      document = GoldenDocument.build()
      [assessment] = document.assessments
      [st] = document.st_assessments

      icms = %{assessment.icms | adjustments: %{}}

      assert {:error, [%{register: "E111", reason: :invalid_list}]} =
               SpedEfd.build(%{document | assessments: [%{assessment | icms: icms}]})

      st_icms = %{st.icms_st | obligations: "x"}

      assert {:error, [%{register: "E250", reason: :invalid_list}]} =
               SpedEfd.build(%{document | st_assessments: [%{st | icms_st: st_icms}]})
    end

    test "the periods must lie inside the period of 0000" do
      document = GoldenDocument.build()
      [st] = document.st_assessments
      [difal] = document.difal_assessments

      outside = %{from: ~D[2026-01-01], to: ~D[2026-01-31]}

      assert {:error, errors} =
               SpedEfd.build(%{
                 document
                 | st_assessments: [%{st | dt_ini: ~D[2025-12-31]}],
                   difal_assessments: [%{difal | dt_fin: "01022026"}]
               })

      assert %{
               register: "E200",
               field: :dt_ini,
               reason: {:outside_period, outside},
               path: [:st_assessments, 0]
             } in errors

      assert %{
               register: "E300",
               field: :dt_fin,
               reason: {:outside_period, outside},
               path: [:difal_assessments, 0]
             } in errors

      assert {:error, [%{register: "E200", field: :dt_fin, reason: :before_dt_ini}]} =
               SpedEfd.build(%{
                 document
                 | st_assessments: [%{st | dt_ini: ~D[2026-01-20], dt_fin: ~D[2026-01-10]}]
               })

      assert {:ok, _} =
               SpedEfd.build(%{document | st_assessments: [%{st | dt_fin: "31012026"}]})
    end

    test "a group that is not a list" do
      document = GoldenDocument.build()

      assert {:error, [%{register: "E200", field: :st_assessments, reason: :invalid_list}]} =
               SpedEfd.build(%{document | st_assessments: %{}})

      assert {:error, [%{register: "E300", field: :difal_assessments, reason: :invalid_list}]} =
               SpedEfd.build(%{document | difal_assessments: :nope})
    end

    test "E220 and E316 must be lists" do
      document = GoldenDocument.build()
      [st] = document.st_assessments

      st = put_in(st.icms_st.adjustments, %{})

      assert {:error,
              [
                %{
                  register: "E220",
                  field: :adjustments,
                  reason: :invalid_list,
                  path: [:st_assessments, 0, :icms_st]
                }
              ]} = SpedEfd.build(%{document | st_assessments: [st]})
    end
  end

  describe "errors" do
    test "register errors carry their place in the document" do
      document = GoldenDocument.build()
      [c100, _] = document.documents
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
      [c100, _] = document.documents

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

      difal = %{vl_fcp_uf_dest: 1, vl_icms_uf_dest: 1, vl_icms_uf_rem: 0}
      only_difal = cancelled |> Map.delete(:analytics) |> Map.put(:difal, difal)

      for sit <- ~w(02 03 04 05) do
        assert {:error,
                [%{register: "C100", field: :cod_sit, reason: {:children_not_allowed, ^sit}}]} =
                 SpedEfd.build(%{document | documents: [%{only_difal | cod_sit: sit}]})
      end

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
