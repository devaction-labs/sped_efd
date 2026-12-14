defmodule SpedEfd.LayoutTest do
  use ExUnit.Case, async: true

  alias SpedEfd.Layout

  test "records the layout version and the Guia Prático each layout comes from" do
    assert %{cod_ver: "018", layout_version: "1.17", guia_pratico: "3.1.8"} =
             Layout.version("018")

    assert %{cod_ver: "019", guia_pratico: "3.1.8"} = Layout.version("019")

    assert %{
             cod_ver: "020",
             guia_pratico: "3.2.4",
             valid_from: ~D[2026-01-01],
             valid_to: ~D[2026-12-31]
           } = Layout.version("020")

    assert Layout.version("021") == nil
  end

  test "version table" do
    assert Layout.cod_vers() == ["018", "019", "020"]
    assert Layout.cod_ver_for(~D[2024-01-01]) == {:ok, "018"}
    assert Layout.cod_ver_for(~D[2024-12-31]) == {:ok, "018"}
    assert Layout.cod_ver_for(~D[2025-06-30]) == {:ok, "019"}
    assert Layout.cod_ver_for(~D[2026-01-31]) == {:ok, "020"}
    assert Layout.cod_ver_for(~D[2026-12-31]) == {:ok, "020"}
    assert Layout.cod_ver_for(~D[2027-01-01]) == :error
    assert Layout.cod_ver_for(~D[2023-12-31]) == :error
    refute Layout.supported?("021")
  end

  test "020 differs from 018 only in the alphanumeric CNPJ and chave fields" do
    for {code, name} <- [{"0000", :cnpj}, {"0100", :cnpj}, {"0150", :cnpj}, {"C100", :chv_nfe}] do
      assert %{type: :integer} = Enum.find(Layout.fields("018", code), &(&1.name == name))
      assert %{type: :string} = Enum.find(Layout.fields("020", code), &(&1.name == name))
    end

    strip = fn cod_ver ->
      for code <- Layout.codes(cod_ver), into: %{} do
        {code, for(f <- Layout.fields(cod_ver, code), do: %{f | type: nil})}
      end
    end

    assert strip.("018") == strip.("020")
  end

  test "covers the phase 1 registers" do
    expected =
      ~w(0000 0001 0005 0100 0150 0190 0200 0990 C001 C100 C101 C170 C190 C990 D100 D101 D190 E001 E100 E110 E111 E116 E200 E210 E220 E250 E300 E310 E316 E990 H005 H010 H020 H030 1001 1010 1990
         9001 9900 9990 9999 B001 B990 D001 D990 G001 G990 H001 H990 K001 K990)

    assert Layout.codes("020") == Enum.sort(expected)
  end

  test "hierarchy" do
    assert Layout.hierarchy("020", "0000") == {0, nil}
    assert Layout.hierarchy("020", "C100") == {2, "C001"}
    assert Layout.hierarchy("020", "C101") == {3, "C100"}
    assert Layout.hierarchy("020", "C170") == {3, "C100"}
    assert Layout.hierarchy("020", "E110") == {3, "E100"}
    assert Layout.hierarchy("020", "E111") == {4, "E110"}
    assert Layout.hierarchy("020", "E116") == {4, "E110"}
    assert Layout.hierarchy("020", "E250") == {4, "E210"}
    assert Layout.hierarchy("020", "E200") == {2, "E001"}
    assert Layout.hierarchy("020", "E210") == {3, "E200"}
    assert Layout.hierarchy("020", "E220") == {4, "E210"}
    assert Layout.hierarchy("020", "E300") == {2, "E001"}
    assert Layout.hierarchy("020", "E310") == {3, "E300"}
    assert Layout.hierarchy("020", "E316") == {4, "E310"}
    assert Layout.hierarchy("020", "H005") == {2, "H001"}
    assert Layout.hierarchy("020", "H010") == {3, "H005"}
    assert Layout.hierarchy("020", "H020") == {4, "H010"}
    assert Layout.hierarchy("020", "H030") == {4, "H010"}
    assert Layout.hierarchy("020", "9999") == {0, nil}
  end

  test "block order" do
    assert Layout.block_order() == ~w(0 B C D E G H K 1 9)
  end

  test "register!/1 raises for codes outside the layout" do
    assert_raise ArgumentError, fn -> Layout.register!("020", "Z999") end
  end
end
