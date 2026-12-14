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

  test "alphanumeric CNPJ is accepted from layout 020 and rejected before" do
    values = %{cod_part: "X", nome: "N", cod_pais: 1058, cnpj: "12ABC34501DE35", end: "Rua"}
    assert {:ok, _} = Register.build("020", "0150", values)

    assert [%{field: :cnpj, reason: {:invalid, :integer}}] =
             "0150" |> build(values, "019") |> errors()
  end

  test "layout field counts" do
    for cod_ver <- SpedEfd.Layout.cod_vers() do
      assert length(SpedEfd.Layout.fields(cod_ver, "C100")) == 28
      assert length(SpedEfd.Layout.fields(cod_ver, "C170")) == 37
      assert length(SpedEfd.Layout.fields(cod_ver, "C190")) == 11
      assert length(SpedEfd.Layout.fields(cod_ver, "D100")) == 24
      assert length(SpedEfd.Layout.fields(cod_ver, "D101")) == 3
      assert length(SpedEfd.Layout.fields(cod_ver, "D190")) == 8
      assert length(SpedEfd.Layout.fields(cod_ver, "E110")) == 14
      assert length(SpedEfd.Layout.fields(cod_ver, "1010")) == 13
    end
  end
end
