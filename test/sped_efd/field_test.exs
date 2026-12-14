defmodule SpedEfd.FieldTest do
  use ExUnit.Case, async: true

  alias SpedEfd.Field
  alias SpedEfd.Layout.FieldSpec

  doctest SpedEfd.Field

  defp spec(type, opts \\ []), do: struct!(FieldSpec, [name: :f, type: type] ++ opts)

  describe "decimal" do
    test "comma, fixed decimals, no thousands separator" do
      s = spec(:decimal, decimals: 2)
      assert Field.format(s, Decimal.new("1129998.99")) == {:ok, "1129998,99"}
      assert Field.format(s, Decimal.new("1234.5")) == {:ok, "1234,50"}
      assert Field.format(s, 10_000) == {:ok, "10000,00"}
      assert Field.format(s, "17") == {:ok, "17,00"}
      assert Field.format(s, 0) == {:ok, "0,00"}
      assert Field.format(s, Decimal.new("0.00")) == {:ok, "0,00"}
      assert Field.format(s, Decimal.new("1E+3")) == {:ok, "1000,00"}
    end

    test "more decimals than the layout allows are rejected, trailing zeros are fine" do
      s = spec(:decimal, decimals: 2)
      assert Field.format(s, Decimal.new("1.005")) == {:error, {:too_many_decimals, 2}}
      assert Field.format(s, Decimal.new("1.500")) == {:ok, "1,50"}
      assert Field.format(spec(:decimal, decimals: 5), Decimal.new("10")) == {:ok, "10,00000"}
    end

    test "rejects floats, negatives and junk" do
      s = spec(:decimal, decimals: 2)
      assert Field.format(s, 1.5) == {:error, {:invalid, :decimal}}
      assert Field.format(s, Decimal.new("-1")) == {:error, :negative}
      assert Field.format(s, "abc") == {:error, {:invalid, :decimal}}
      assert Field.format(s, "1,5") == {:error, {:invalid, :decimal}}
      assert Field.format(s, Decimal.new("NaN")) == {:error, {:invalid, :decimal}}
      assert Field.format(s, :x) == {:error, {:invalid, :decimal}}
    end

    test "size counts the comma" do
      s = spec(:decimal, decimals: 2, size: 6)
      assert Field.format(s, Decimal.new("999.99")) == {:ok, "999,99"}
      assert Field.format(s, Decimal.new("1000")) == {:error, {:too_long, 6}}
    end
  end

  describe "date" do
    test "ddmmyyyy" do
      s = spec(:date, size: 8)
      assert Field.format(s, ~D[2026-01-05]) == {:ok, "05012026"}
      assert Field.format(s, "31012026") == {:ok, "31012026"}
    end

    test "rejects impossible dates and other shapes" do
      s = spec(:date, size: 8)
      assert Field.format(s, "31022026") == {:error, {:invalid, :date}}
      assert Field.format(s, "2026-01-05") == {:error, {:invalid, :date}}
      assert Field.format(s, "0501202x") == {:error, {:invalid, :date}}
      assert Field.format(s, 20_260_105) == {:error, {:invalid, :date}}
    end
  end

  describe "integer" do
    test "integers are padded when the field is fixed, strings keep their zeros" do
      s = spec(:integer, size: 3, fixed?: true)
      assert Field.format(s, 18) == {:ok, "018"}
      assert Field.format(s, "018") == {:ok, "018"}
      assert Field.format(s, "18") == {:error, {:wrong_length, 3}}
      assert Field.format(s, 1000) == {:error, {:wrong_length, 3}}
    end

    test "non-fixed integers are limited by size" do
      s = spec(:integer, size: 3)
      assert Field.format(s, 7) == {:ok, "7"}
      assert Field.format(s, 1000) == {:error, {:too_long, 3}}
    end

    test "digits only" do
      s = spec(:integer, size: 14)
      assert Field.format(s, "12.345") == {:error, {:invalid, :integer}}
      assert Field.format(s, -1) == {:error, :negative}
      assert Field.format(s, 1.0) == {:error, {:invalid, :integer}}
    end
  end

  describe "string" do
    test "pipes and control characters become spaces, ends are trimmed" do
      s = spec(:string, size: 60)
      assert Field.format(s, "  A|B\tC\r\nD  ") == {:ok, "A B C  D"}
      assert Field.format(s, <<"A", 0, "B">>) == {:ok, "A B"}
    end

    test "empty and blank values are an empty field" do
      assert Field.format(spec(:string), nil) == {:ok, ""}
      assert Field.format(spec(:string), "") == {:ok, ""}
      assert Field.format(spec(:string), " | ") == {:ok, ""}
      assert Field.format(spec(:string), " | ", required: true) == {:error, :required}
      assert Field.format(spec(:string, required?: true), nil) == {:error, :required}
    end

    test "size defaults to 255, fixed demands the exact length" do
      assert {:ok, _} = Field.format(spec(:string), String.duplicate("a", 255))
      assert Field.format(spec(:string), String.duplicate("a", 256)) == {:error, {:too_long, 255}}

      assert Field.format(spec(:string, size: 2, fixed?: true), "A") ==
               {:error, {:wrong_length, 2}}

      assert Field.format(spec(:string, size: 2, fixed?: true), "SP") == {:ok, "SP"}
    end

    test "non-binary values are invalid" do
      assert Field.format(spec(:string), 12) == {:error, {:invalid, :string}}
    end
  end

  describe "latin1" do
    test "Latin-1 characters are kept" do
      assert Field.format(spec(:string), "AÇÃO São José") == {:ok, "AÇÃO São José"}
    end

    test "typographic characters become ASCII, marks outside Latin-1 are stripped" do
      assert Field.format(spec(:string), "a – b “x” …") == {:ok, ~s(a - b "x" ...)}
      assert Field.format(spec(:string), "Kōbe") == {:ok, "Kobe"}
    end

    test "characters that cannot be represented are rejected" do
      assert Field.format(spec(:string), "5 €") == {:error, {:unsupported_char, 0x20AC}}
      assert Field.format(spec(:string), "日本") == {:error, {:unsupported_char, 0x65E5}}
      assert Field.format(spec(:string), <<255, 254>>) == {:error, {:invalid, :string}}
    end

    test "to_latin1 produces ISO-8859-1 bytes" do
      assert Field.to_latin1("José") == {:ok, <<74, 111, 115, 233>>}
      assert Field.to_latin1("€") == {:error, {:unsupported_char, 0x20AC}}
    end
  end
end
