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
      assert length(SpedEfd.Layout.fields(cod_ver, "E110")) == 14
      assert length(SpedEfd.Layout.fields(cod_ver, "1010")) == 13
    end
  end
end
