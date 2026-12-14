defmodule SpedEfd.RegisterTest do
  use ExUnit.Case, async: true

  alias SpedEfd.Register

  doctest SpedEfd.Register

  defp errors({:error, errors}), do: errors

  defp build(code, values, cod_ver \\ "020"), do: Register.build(cod_ver, code, values)

  test "builds a line with pipes at both ends" do
    assert Register.build("020", "0190", %{unid: "UN", descr: "Unidade"}) ==
             {:ok, "|0190|UN|Unidade|"}
  end

  test "accepts string keys" do
    assert Register.build("020", "0190", %{"unid" => "UN", "descr" => "Unidade"}) ==
             {:ok, "|0190|UN|Unidade|"}
  end

  test "missing required fields are reported, all of them" do
    errs = "0200" |> build(%{cod_item: "A"}) |> errors()
    assert %{register: "0200", field: :descr_item, reason: :required} in errs
    assert %{register: "0200", field: :unid_inv, reason: :required} in errs
    assert %{register: "0200", field: :tipo_item, reason: :required} in errs
    refute Enum.any?(errs, &(&1.field == :cod_item))
  end

  test "too long" do
    errs = "0190" |> build(%{unid: "TOOLONGUNIT", descr: "x"}) |> errors()
    assert errs == [%{register: "0190", field: :unid, reason: {:too_long, 6}}]
  end

  test "wrong type" do
    errs =
      "C190"
      |> build(%{
        cst_icms: "00A",
        cfop: "5102",
        vl_opr: 1.5,
        vl_bc_icms: 0,
        vl_icms: 0,
        vl_bc_icms_st: 0,
        vl_icms_st: 0,
        vl_red_bc: 0,
        vl_ipi: 0
      })
      |> errors()

    assert %{register: "C190", field: :cst_icms, reason: {:invalid, :integer}} in errs
    assert %{register: "C190", field: :vl_opr, reason: {:invalid, :decimal}} in errs
    assert length(errs) == 2
  end

  test "unknown fields and registers" do
    assert [%{field: :nope, reason: :unknown_field}] =
             "0190" |> build(%{unid: "U", descr: "d", nope: 1}) |> errors()

    assert [%{reason: :unknown_register}] = "Z999" |> build(%{}) |> errors()
    assert [%{reason: :invalid_values}] = "0190" |> build([1]) |> errors()
  end

  test "0000 takes exactly one of CNPJ and CPF" do
    base = %{
      cod_ver: "020",
      cod_fin: 0,
      dt_ini: ~D[2026-01-01],
      dt_fin: ~D[2026-01-31],
      nome: "ACME",
      uf: "SP",
      ie: "110042490114",
      cod_mun: 3_550_308,
      ind_perfil: "A",
      ind_ativ: 1
    }

    assert [%{field: :cnpj, reason: {:exactly_one_of, [:cnpj, :cpf]}}] =
             "0000" |> build(base) |> errors()

    both = Map.merge(base, %{cnpj: "11222333000181", cpf: "52998224725"})
    assert [%{reason: {:exactly_one_of, _}}] = "0000" |> build(both) |> errors()

    assert {:ok, line} = Register.build("020", "0000", Map.put(base, :cpf, "52998224725"))

    assert line ==
             "|0000|020|0|01012026|31012026|ACME||52998224725|SP|110042490114|3550308|||A|1|"
  end

  test "C100 mandatory fields depend on COD_SIT" do
    cancelled = %{
      ind_oper: "1",
      ind_emit: "0",
      cod_mod: "55",
      cod_sit: "02",
      num_doc: 5,
      chv_nfe: String.duplicate("1", 44)
    }

    assert {:ok, line} = Register.build("020", "C100", cancelled)
    assert String.starts_with?(line, "|C100|1|0||55|02||5|#{String.duplicate("1", 44)}||")

    errs = "C100" |> build(%{cancelled | cod_sit: "00"}) |> errors()
    fields = Enum.map(errs, & &1.field)
    assert Enum.sort(fields) == [:cod_part, :dt_doc, :ind_frt, :ind_pgto, :vl_doc]

    # complementary (06): only the Guia's short list is mandatory
    errs = "C100" |> build(%{cancelled | cod_sit: "06"}) |> errors()
    assert Enum.sort(Enum.map(errs, & &1.field)) == [:cod_part, :dt_doc]
  end

  describe "C100 of an NFC-e (COD_MOD 65, Guia exception 9)" do
    @nfce_forbidden ~w(cod_part vl_bc_icms_st vl_icms_st vl_ipi vl_pis vl_cofins vl_pis_st vl_cofins_st)a

    defp nfce do
      %{
        ind_oper: "1",
        ind_emit: "0",
        cod_mod: "65",
        cod_sit: "00",
        ser: "1",
        num_doc: 77,
        chv_nfe: String.duplicate("1", 44),
        dt_doc: ~D[2026-01-15],
        vl_doc: Decimal.new("50.00"),
        ind_pgto: "0",
        ind_frt: "9",
        vl_bc_icms: Decimal.new("50.00"),
        vl_icms: Decimal.new("9.00")
      }
    end

    test "COD_PART is not required and the line is built without it" do
      for cod_ver <- ["018", "019", "020"], cod_sit <- ["00", "01"] do
        assert {:ok, line} = Register.build(cod_ver, "C100", %{nfce() | cod_sit: cod_sit})
        assert String.starts_with?(line, "|C100|1|0||65|#{cod_sit}|1|77|")
      end
    end

    test "COD_PART is rejected when filled" do
      for cod_ver <- ["018", "020"] do
        assert [
                 %{
                   register: "C100",
                   field: :cod_part,
                   reason: {:not_allowed_when, {:cod_mod, "65"}}
                 }
               ] =
                 "C100" |> build(Map.put(nfce(), :cod_part, "CLI001"), cod_ver) |> errors()
      end
    end

    test "each field the Guia lists is rejected when filled, zero included" do
      for field <- @nfce_forbidden, value <- [Decimal.new("1.00"), 0], field != :cod_part do
        assert [%{field: ^field, reason: {:not_allowed_when, {:cod_mod, "65"}}}] =
                 "C100" |> build(Map.put(nfce(), field, value)) |> errors()
      end

      errs =
        "C100"
        |> build(Map.merge(nfce(), Map.new(@nfce_forbidden -- [:cod_part], &{&1, 1})))
        |> errors()

      assert Enum.sort(Enum.map(errs, & &1.field)) == Enum.sort(@nfce_forbidden -- [:cod_part])
    end

    test "the other fields keep their rules (VL_DOC, DT_DOC, IND_PGTO, IND_FRT stay required)" do
      errs =
        "C100" |> build(Map.drop(nfce(), [:vl_doc, :dt_doc, :ind_pgto, :ind_frt])) |> errors()

      assert Enum.sort(Enum.map(errs, & &1.field)) == [:dt_doc, :ind_frt, :ind_pgto, :vl_doc]

      assert {:ok, _} =
               Register.build("020", "C100", Map.merge(nfce(), %{vl_desc: 0, vl_pis: nil}))
    end

    test "other models keep COD_PART required for COD_SIT 00, 01, 06, 07, 08 and allowed" do
      for cod_mod <- ["01", "1B", "04", "55"], cod_sit <- ["00", "01"] do
        values = %{nfce() | cod_mod: cod_mod, cod_sit: cod_sit}
        assert [%{field: :cod_part, reason: :required}] = "C100" |> build(values) |> errors()

        assert {:ok, _} =
                 Register.build("020", "C100", Map.merge(values, %{cod_part: "X", vl_ipi: 0}))
      end

      for cod_sit <- ["06", "07", "08"] do
        values = %{nfce() | cod_mod: "55", cod_sit: cod_sit}
        assert [%{field: :cod_part, reason: :required}] = "C100" |> build(values) |> errors()
      end
    end

    test "a cancelled NFC-e (COD_SIT 02) still builds" do
      cancelled = %{
        ind_oper: "1",
        ind_emit: "0",
        cod_mod: "65",
        cod_sit: "02",
        ser: "1",
        num_doc: 5,
        chv_nfe: String.duplicate("1", 44)
      }

      assert {:ok, _} = Register.build("020", "C100", cancelled)
    end
  end

  describe "D100" do
    defp cancelled_cte do
      %{
        ind_oper: "1",
        ind_emit: "0",
        cod_mod: "57",
        cod_sit: "02",
        ser: "1",
        num_doc: 7,
        chv_cte: String.duplicate("1", 44)
      }
    end

    test "a cancelled CT-e takes only the identifying fields" do
      assert {:ok, line} = Register.build("020", "D100", cancelled_cte())

      assert line ==
               "|D100|1|0||57|02|1||7|#{String.duplicate("1", 44)}#{String.duplicate("|", 16)}"
    end

    test "denied (04) and cancelled extemporaneous (03) need the key, unused numbering (05) does not" do
      for sit <- ["03", "04"] do
        errs =
          "D100" |> build(Map.delete(%{cancelled_cte() | cod_sit: sit}, :chv_cte)) |> errors()

        assert [%{field: :chv_cte, reason: :required}] = errs
      end

      unused = cancelled_cte() |> Map.delete(:chv_cte) |> Map.put(:cod_sit, "05")
      assert {:ok, _} = Register.build("020", "D100", unused)
    end

    test "a regular document (00) also needs the participant, dates, values, freight and origin" do
      errs = "D100" |> build(%{cancelled_cte() | cod_sit: "00"}) |> errors()

      assert Enum.sort(Enum.map(errs, & &1.field)) ==
               [:cod_mun_orig, :cod_part, :dt_doc, :ind_frt, :vl_doc, :vl_serv]
    end

    test "complementary (06), late (07) and special regime (08) need only the Guia short list" do
      for sit <- ["06", "07", "08"] do
        errs = "D100" |> build(%{cancelled_cte() | cod_sit: sit}) |> errors()
        assert Enum.sort(Enum.map(errs, & &1.field)) == [:cod_part, :dt_doc]
      end
    end

    test "the key is alphanumeric-capable from layout 020 only, series and number are always required" do
      key = "35260111222333000181A7001000000001100000001A"
      assert String.length(key) == 44
      assert {:ok, _} = Register.build("020", "D100", %{cancelled_cte() | chv_cte: key})

      assert [%{field: :chv_cte, reason: {:invalid, :integer}}] =
               "D100" |> build(%{cancelled_cte() | chv_cte: key}, "019") |> errors()

      errs = "D100" |> build(Map.drop(cancelled_cte(), [:ser, :num_doc])) |> errors()
      assert Enum.sort(Enum.map(errs, & &1.field)) == [:num_doc, :ser]
    end

    test "C101 build, in 018 and 020" do
      values = %{vl_fcp_uf_dest: 4, vl_icms_uf_dest: Decimal.new("16.5"), vl_icms_uf_rem: 0}

      for cod_ver <- ["018", "019", "020"] do
        assert {:ok, "|C101|4,00|16,50|0,00|"} = Register.build(cod_ver, "C101", values)
      end

      assert [%{field: :vl_icms_uf_rem, reason: :required}] =
               "C101" |> build(%{vl_fcp_uf_dest: 1, vl_icms_uf_dest: 1}) |> errors()

      assert [%{field: :vl_fcp_uf_dest}] =
               "C101" |> build(%{values | vl_fcp_uf_dest: Decimal.new("1.234")}) |> errors()
    end

    test "D101 and D190 builds" do
      assert {:ok, "|D101|10,00|20,50|0,00|"} =
               Register.build("020", "D101", %{
                 vl_fcp_uf_dest: 10,
                 vl_icms_uf_dest: Decimal.new("20.5"),
                 vl_icms_uf_rem: 0
               })

      assert [%{field: :vl_icms_uf_rem, reason: :required}] =
               "D101" |> build(%{vl_fcp_uf_dest: 1, vl_icms_uf_dest: 1}) |> errors()

      assert {:ok, "|D190|000|5353|12,00|100,00|100,00|12,00|0,00||"} =
               Register.build("020", "D190", %{
                 cst_icms: "000",
                 cfop: "5353",
                 aliq_icms: 12,
                 vl_opr: 100,
                 vl_bc_icms: 100,
                 vl_icms: 12,
                 vl_red_bc: 0
               })
    end
  end

  describe "E200 group (ICMS-ST)" do
    @e210 ~w(vl_sld_cred_ant_st vl_devol_st vl_ressarc_st vl_out_cred_st vl_aj_creditos_st vl_retencao_st
             vl_out_deb_st vl_aj_debitos_st vl_sld_dev_ant_st vl_deducoes_st vl_icms_recol_st
             vl_sld_cred_st_transportar deb_esp_st)a

    test "E200 builds, UF has exactly two characters, dates are ddmmyyyy" do
      values = %{uf: "RJ", dt_ini: ~D[2026-01-01], dt_fin: "31012026"}
      assert {:ok, "|E200|RJ|01012026|31012026|"} = build("E200", values)

      assert [%{field: :uf, reason: {:wrong_length, 2}}] =
               "E200" |> build(%{values | uf: "R"}) |> errors()

      errs = "E200" |> build(%{}) |> errors()
      assert Enum.sort(Enum.map(errs, & &1.field)) == [:dt_fin, :dt_ini, :uf]
      assert Enum.all?(errs, &(&1.reason == :required))
    end

    test "E210 has 14 fields, all mandatory, with two decimals" do
      values = Map.new(@e210, &{&1, 0})
      values = Map.put(values, :ind_mov_st, "0")

      assert {:ok, "|E210|0|0,00|0,00|0,00|0,00|0,00|0,00|0,00|0,00|0,00|0,00|0,00|0,00|0,00|"} =
               build("E210", values)

      errs = "E210" |> build(%{}) |> errors()
      assert Enum.sort(Enum.map(errs, & &1.field)) == Enum.sort([:ind_mov_st | @e210])

      assert {:ok, line} = build("E210", %{values | vl_retencao_st: Decimal.new("12.5")})
      assert line =~ "|12,50|"

      assert [%{field: :vl_devol_st, reason: {:too_many_decimals, 2}}] =
               "E210" |> build(%{values | vl_devol_st: Decimal.new("1.005")}) |> errors()

      assert [%{field: :vl_ressarc_st, reason: :negative}] =
               "E210" |> build(%{values | vl_ressarc_st: -1}) |> errors()

      assert [%{field: :ind_mov_st, reason: {:too_long, 1}}] =
               "E210" |> build(%{values | ind_mov_st: "10"}) |> errors()
    end

    test "E220: code of 8 characters, description optional, value required" do
      assert {:ok, "|E220|RJ100001||20,00|"} =
               build("E220", %{cod_aj_apur: "RJ100001", vl_aj_apur: 20})

      assert {:ok, "|E220|RJ100001|Generico|20,00|"} =
               build("E220", %{
                 cod_aj_apur: "RJ100001",
                 descr_compl_aj: "Generico",
                 vl_aj_apur: 20
               })

      assert [%{field: :cod_aj_apur, reason: {:wrong_length, 8}}] =
               "E220" |> build(%{cod_aj_apur: "RJ1", vl_aj_apur: 20}) |> errors()

      errs = "E220" |> build(%{}) |> errors()
      assert Enum.sort(Enum.map(errs, & &1.field)) == [:cod_aj_apur, :vl_aj_apur]
    end

    test "E220 has no IND_BENEFICIO in 2026 (it starts in 2027)" do
      values = %{cod_aj_apur: "RJ100001", vl_aj_apur: 20, ind_beneficio: 0}

      for cod_ver <- ["018", "019", "020"] do
        assert [%{field: :ind_beneficio, reason: :unknown_field}] =
                 "E220" |> build(values, cod_ver) |> errors()
      end
    end

    test "the group is identical in 018, 019 and 020" do
      values = %{cod_aj_apur: "RJ100001", vl_aj_apur: 20}
      assert build("E220", values, "018") == build("E220", values, "020")
      assert build("E220", values, "019") == build("E220", values, "020")
    end
  end

  describe "E300 group (FCP and DIFAL)" do
    @e310 ~w(vl_sld_cred_ant_difal vl_tot_debitos_difal vl_out_deb_difal vl_tot_creditos_difal
             vl_out_cred_difal vl_sld_dev_ant_difal vl_deducoes_difal vl_recol_difal
             vl_sld_cred_transportar_difal deb_esp_difal vl_sld_cred_ant_fcp vl_tot_deb_fcp
             vl_out_deb_fcp vl_tot_cred_fcp vl_out_cred_fcp vl_sld_dev_ant_fcp vl_deducoes_fcp
             vl_recol_fcp vl_sld_cred_transportar_fcp deb_esp_fcp)a

    test "E300 builds like E200" do
      values = %{uf: "RJ", dt_ini: ~D[2026-01-01], dt_fin: ~D[2026-01-31]}
      assert {:ok, "|E300|RJ|01012026|31012026|"} = build("E300", values)

      assert [%{field: :uf, reason: {:wrong_length, 2}}] =
               "E300" |> build(%{values | uf: "RJX"}) |> errors()

      errs = "E300" |> build(%{}) |> errors()
      assert Enum.sort(Enum.map(errs, & &1.field)) == [:dt_fin, :dt_ini, :uf]
    end

    test "E310 has 21 fields, all mandatory, in the order of the Guia" do
      values = Map.new(@e310, &{&1, 0}) |> Map.put(:ind_mov_fcp_difal, "1")
      assert {:ok, line} = build("E310", values)
      assert line == "|E310|1|" <> String.duplicate("0,00|", 20)

      assert Enum.map(SpedEfd.Layout.fields("020", "E310"), & &1.name) ==
               [:ind_mov_fcp_difal | @e310]

      errs = "E310" |> build(%{}) |> errors()
      assert Enum.sort(Enum.map(errs, & &1.field)) == Enum.sort([:ind_mov_fcp_difal | @e310])
      assert Enum.all?(errs, &(&1.reason == :required))
    end

    test "E310 decimals: two, never rounded, never negative" do
      values = Map.new(@e310, &{&1, 0}) |> Map.put(:ind_mov_fcp_difal, "0")

      assert {:ok, line} = build("E310", %{values | vl_tot_deb_fcp: Decimal.new("10")})
      assert line =~ "|10,00|"

      assert [%{field: :vl_recol_fcp, reason: {:too_many_decimals, 2}}] =
               "E310" |> build(%{values | vl_recol_fcp: Decimal.new("0.001")}) |> errors()

      assert [%{field: :deb_esp_fcp, reason: :negative}] =
               "E310" |> build(%{values | deb_esp_fcp: -1}) |> errors()
    end

    test "E316 builds with its optional process fields empty" do
      values = %{
        cod_or: "006",
        vl_or: Decimal.new("50"),
        dt_vcto: ~D[2026-02-10],
        cod_rec: "100129",
        mes_ref: "012026"
      }

      assert {:ok, "|E316|006|50,00|10022026|100129|||||012026|"} = build("E316", values)

      assert {:ok, "|E316|000|50,00|10022026|100129|123/2026|0|Resumo|Complemento|012026|"} =
               build(
                 "E316",
                 Map.merge(values, %{
                   cod_or: "000",
                   num_proc: "123/2026",
                   ind_proc: "0",
                   proc: "Resumo",
                   txt_compl: "Complemento"
                 })
               )
    end

    test "E316 required fields, sizes and MES_REF padding" do
      errs = "E316" |> build(%{}) |> errors()

      assert Enum.sort(Enum.map(errs, & &1.field)) ==
               [:cod_or, :cod_rec, :dt_vcto, :mes_ref, :vl_or]

      values = %{
        cod_or: "006",
        vl_or: 1,
        dt_vcto: ~D[2026-02-10],
        cod_rec: "1",
        mes_ref: 12_026
      }

      assert {:ok, "|E316|006|1,00|10022026|1||||" <> "|012026|"} = build("E316", values)

      assert [%{field: :cod_or, reason: {:wrong_length, 3}}] =
               "E316" |> build(%{values | cod_or: "06"}) |> errors()

      assert [%{field: :mes_ref, reason: {:wrong_length, 6}}] =
               "E316" |> build(%{values | mes_ref: "12026"}) |> errors()

      assert [%{field: :num_proc, reason: {:too_long, 60}}] =
               "E316" |> build(Map.put(values, :num_proc, String.duplicate("9", 61))) |> errors()

      assert [%{field: :ind_proc, reason: {:wrong_length, 1}}] =
               "E316" |> build(Map.put(values, :ind_proc, "00")) |> errors()
    end
  end

  describe "Bloco H" do
    for cod_ver <- ["018", "019", "020"] do
      @cod_ver cod_ver

      test "H005 builds with its sizes and 2 decimals (#{cod_ver})" do
        values = %{dt_inv: ~D[2026-01-31], vl_inv: Decimal.new("150"), mot_inv: "01"}
        assert {:ok, "|H005|31012026|150,00|01|"} = build("H005", values, @cod_ver)

        assert [%{field: :vl_inv, reason: {:too_many_decimals, 2}}] =
                 "H005" |> build(%{values | vl_inv: Decimal.new("1.001")}, @cod_ver) |> errors()

        assert [%{field: :mot_inv, reason: {:wrong_length, 2}}] =
                 "H005" |> build(%{values | mot_inv: "1"}, @cod_ver) |> errors()

        assert Enum.sort(Enum.map(errors(build("H005", %{}, @cod_ver)), & &1.field)) ==
                 [:dt_inv, :mot_inv, :vl_inv]
      end
    end

    @h010 %{
      cod_item: "PROD001",
      unid: "UN",
      qtd: Decimal.new("10"),
      vl_unit: Decimal.new("5"),
      vl_item: Decimal.new("50"),
      ind_prop: "0"
    }

    test "H010 writes QTD with 3 decimals, VL_UNIT with 6 and VL_ITEM with 2" do
      assert {:ok, "|H010|PROD001|UN|10,000|5,000000|50,00|0||||" <> "|"} = build("H010", @h010)

      values = %{
        @h010
        | qtd: Decimal.new("0.125"),
          vl_unit: Decimal.new("3.141592"),
          vl_item: Decimal.new("0.39")
      }

      values =
        Map.merge(values, %{
          ind_prop: "1",
          cod_part: "CLI001",
          txt_compl: "Em poder de terceiro",
          cod_cta: "1.1.03.01",
          vl_item_ir: Decimal.new("0.35")
        })

      assert {:ok,
              "|H010|PROD001|UN|0,125|3,141592|0,39|1|CLI001|Em poder de terceiro|1.1.03.01|0,35|"} =
               build("H010", values)
    end

    test "H010 does not round quantities and unit values" do
      assert [%{field: :qtd, reason: {:too_many_decimals, 3}}] =
               "H010" |> build(%{@h010 | qtd: Decimal.new("1.0005")}) |> errors()

      assert [%{field: :vl_unit, reason: {:too_many_decimals, 6}}] =
               "H010" |> build(%{@h010 | vl_unit: Decimal.new("1.0000005")}) |> errors()

      assert [%{field: :vl_item, reason: {:too_many_decimals, 2}}] =
               "H010" |> build(%{@h010 | vl_item: Decimal.new("1.005")}) |> errors()

      assert [%{field: :vl_item_ir, reason: {:too_many_decimals, 2}}] =
               "H010" |> build(Map.put(@h010, :vl_item_ir, Decimal.new("1.005"))) |> errors()

      assert [%{field: :qtd, reason: :negative}] =
               "H010" |> build(%{@h010 | qtd: -1}) |> errors()
    end

    test "H010 required fields and sizes" do
      assert Enum.sort(Enum.map(errors(build("H010", %{})), & &1.field)) ==
               [:cod_item, :ind_prop, :qtd, :unid, :vl_item, :vl_unit]

      assert [%{field: :unid, reason: {:too_long, 6}}] =
               "H010" |> build(%{@h010 | unid: "TOOLONG"}) |> errors()

      assert [%{field: :cod_item, reason: {:too_long, 60}}] =
               "H010" |> build(%{@h010 | cod_item: String.duplicate("A", 61)}) |> errors()

      assert [%{field: :ind_prop, reason: {:wrong_length, 1}}] =
               "H010" |> build(%{@h010 | ind_prop: "10"}) |> errors()
    end

    test "H010 COD_PART is required when IND_PROP is 1 or 2 only" do
      for ind_prop <- ~w(1 2) do
        assert [%{field: :cod_part, reason: :required}] =
                 "H010" |> build(%{@h010 | ind_prop: ind_prop}) |> errors()

        assert {:ok, _} = build("H010", Map.merge(@h010, %{ind_prop: ind_prop, cod_part: "P"}))
      end

      assert {:ok, _} = build("H010", @h010)
    end

    test "H020 builds with CST_ICMS of 3 digits and 2 decimals" do
      values = %{cst_icms: "060", bc_icms: Decimal.new("25"), vl_icms: Decimal.new("4.5")}
      assert {:ok, "|H020|060|25,00|4,50|"} = build("H020", values)
      assert {:ok, "|H020|060|25,00|4,50|"} = build("H020", %{values | cst_icms: 60})

      assert [%{field: :cst_icms, reason: {:wrong_length, 3}}] =
               "H020" |> build(%{values | cst_icms: "60"}) |> errors()

      assert [%{field: :bc_icms, reason: {:too_many_decimals, 2}}] =
               "H020" |> build(%{values | bc_icms: Decimal.new("1.001")}) |> errors()

      assert Enum.sort(Enum.map(errors(build("H020", %{})), & &1.field)) ==
               [:bc_icms, :cst_icms, :vl_icms]
    end

    test "H030 takes four values with 6 decimals, all required" do
      values = %{
        vl_icms_op: Decimal.new("1.5"),
        vl_bc_icms_st: Decimal.new("20"),
        vl_icms_st: Decimal.new("3.6"),
        vl_fcp: Decimal.new("0.4")
      }

      assert {:ok, "|H030|1,500000|20,000000|3,600000|0,400000|"} = build("H030", values)

      assert [%{field: :vl_fcp, reason: {:too_many_decimals, 6}}] =
               "H030" |> build(%{values | vl_fcp: Decimal.new("0.0000001")}) |> errors()

      assert Enum.sort(Enum.map(errors(build("H030", %{})), & &1.field)) ==
               [:vl_bc_icms_st, :vl_fcp, :vl_icms_op, :vl_icms_st]
    end
  end

  test "alphanumeric CNPJ is accepted from layout 020 and rejected before" do
    values = %{cod_part: "X", nome: "N", cod_pais: 1058, cnpj: "12ABC34501DE35", end: "Rua"}
    assert {:ok, _} = Register.build("020", "0150", values)

    assert [%{field: :cnpj, reason: {:invalid, :integer}}] =
             "0150" |> build(values, "019") |> errors()
  end

  test "layout field counts" do
    for cod_ver <- SpedEfd.Layout.cod_vers() do
      assert length(SpedEfd.Layout.fields(cod_ver, "C100")) == 28
      assert length(SpedEfd.Layout.fields(cod_ver, "C101")) == 3
      assert length(SpedEfd.Layout.fields(cod_ver, "C170")) == 37
      assert length(SpedEfd.Layout.fields(cod_ver, "C190")) == 11
      assert length(SpedEfd.Layout.fields(cod_ver, "D100")) == 24
      assert length(SpedEfd.Layout.fields(cod_ver, "D101")) == 3
      assert length(SpedEfd.Layout.fields(cod_ver, "D190")) == 8
      assert length(SpedEfd.Layout.fields(cod_ver, "E110")) == 14
      assert length(SpedEfd.Layout.fields(cod_ver, "E111")) == 3
      assert length(SpedEfd.Layout.fields(cod_ver, "E116")) == 9
      assert length(SpedEfd.Layout.fields(cod_ver, "E200")) == 3
      assert length(SpedEfd.Layout.fields(cod_ver, "E210")) == 14
      assert length(SpedEfd.Layout.fields(cod_ver, "E220")) == 3
      assert length(SpedEfd.Layout.fields(cod_ver, "E250")) == 9
      assert length(SpedEfd.Layout.fields(cod_ver, "E300")) == 3
      assert length(SpedEfd.Layout.fields(cod_ver, "E310")) == 21
      assert length(SpedEfd.Layout.fields(cod_ver, "E316")) == 9
      assert length(SpedEfd.Layout.fields(cod_ver, "H005")) == 3
      assert length(SpedEfd.Layout.fields(cod_ver, "H010")) == 10
      assert length(SpedEfd.Layout.fields(cod_ver, "H020")) == 3
      assert length(SpedEfd.Layout.fields(cod_ver, "H030")) == 4
      assert length(SpedEfd.Layout.fields(cod_ver, "1010")) == 13
    end
  end
end
