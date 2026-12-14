defmodule SpedEfd.Field do
  @moduledoc """
  Formats one field value as the SPED Fiscal text requires (Guia Prático
  EFD-ICMS/IPI, chapter II, section 3).

  ## Rules

    * `nil` and `""` are an empty field: nothing between the pipes. When the
      field is required, that is the `:required` error. A numeric `0` is a
      value, not empty: it is written as `0,00`.
    * `:string` - a text. `|` and every control character (C0, DEL, C1: tabs and
      line breaks included) become a space, and the text is trimmed, because the
      Guia forbids blanks at the start and end. At most `:size` characters
      (255 when the layout sets none); exactly `:size` when the field is fixed.
    * `:integer` - digits only, no sign. An `Integer` is zero-padded to `:size`
      when the field is fixed (`0` for a size-2 field is `"00"`). A string is
      kept as given, so leading zeros of codes survive, and must have exactly
      `:size` digits when fixed.
    * `:decimal` - a `Decimal`, an integer or a numeric string, **never a
      float**. Written with a comma and exactly `:decimals` decimals, without
      thousands separator or sign: `1234.5` with 2 decimals is `1234,50`. A
      value with more significant decimals than the field allows is an error
      (`{:too_many_decimals, n}`): the library never rounds money. A negative
      value is an error, the layout has no sign. A `:size` limits the formatted
      text, comma included (an `ALIQ_ICMS` of size 6 tops at `999,99`).
    * `:date` - a `Date` becomes `ddmmyyyy`; a string must already be eight
      digits forming a valid date.

  ## Encoding

  The file is ISO-8859-1. Text is therefore limited to the Latin-1 range at
  formatting time: characters from U+0000 to U+00FF are kept (after the
  control-character rule above); typographic dashes, quotes, ellipsis and
  similar are replaced by their ASCII look-alikes; any other character is
  decomposed (NFD) and, if its base letter is Latin-1, loses the mark (`ō`
  becomes `o`). What is left (`€`, CJK, emoji) is rejected with
  `{:unsupported_char, codepoint}`. `to_latin1/1` then converts the UTF-8
  result to the byte representation.
  """

  alias SpedEfd.Layout.FieldSpec

  @default_text_size 255

  @type reason ::
          :required
          | {:too_long, pos_integer()}
          | {:wrong_length, pos_integer()}
          | {:invalid, FieldSpec.type()}
          | {:too_many_decimals, non_neg_integer()}
          | :negative
          | {:unsupported_char, non_neg_integer()}

  # Typographic characters outside Latin-1 that have an honest ASCII equivalent.
  @ascii_lookalikes %{
    0x2010 => "-",
    0x2011 => "-",
    0x2012 => "-",
    0x2013 => "-",
    0x2014 => "-",
    0x2015 => "-",
    0x2018 => "'",
    0x2019 => "'",
    0x201A => "'",
    0x201C => "\"",
    0x201D => "\"",
    0x201E => "\"",
    0x2022 => "*",
    0x2026 => "...",
    0x2032 => "'",
    0x2033 => "\""
  }

  @doc """
  Formats `value` for the field `spec`.

  `opts`: `:required` overrides `spec.required?` (the register uses it for the
  conditionally required fields).

  ## Examples

      iex> spec = %SpedEfd.Layout.FieldSpec{name: :vl_doc, type: :decimal, decimals: 2}
      iex> SpedEfd.Field.format(spec, Decimal.new("1234.5"))
      {:ok, "1234,50"}
      iex> SpedEfd.Field.format(spec, nil)
      {:ok, ""}
  """
  @spec format(FieldSpec.t(), term(), keyword()) :: {:ok, String.t()} | {:error, reason()}
  def format(%FieldSpec{} = spec, value, opts \\ []) do
    required? = Keyword.get(opts, :required, spec.required?)

    case value do
      empty when empty in [nil, ""] -> empty_value(required?)
      value -> format_value(spec, value, required?)
    end
  end

  defp empty_value(true), do: {:error, :required}
  defp empty_value(false), do: {:ok, ""}

  defp format_value(%FieldSpec{type: :string} = spec, value, required?) when is_binary(value) do
    with {:ok, text} <- sanitize_text(value) do
      case text do
        "" -> empty_value(required?)
        text -> check_text_length(spec, text)
      end
    end
  end

  defp format_value(%FieldSpec{type: :integer} = spec, value, _required?),
    do: format_integer(spec, value)

  defp format_value(%FieldSpec{type: :decimal} = spec, value, _required?),
    do: format_decimal(spec, value)

  defp format_value(%FieldSpec{type: :date}, value, _required?), do: format_date(value)
  defp format_value(%FieldSpec{type: type}, _value, _required?), do: {:error, {:invalid, type}}

  defp check_text_length(%FieldSpec{fixed?: true, size: size}, text) do
    if String.length(text) == size, do: {:ok, text}, else: {:error, {:wrong_length, size}}
  end

  defp check_text_length(%FieldSpec{size: size}, text) do
    max = size || @default_text_size
    if String.length(text) <= max, do: {:ok, text}, else: {:error, {:too_long, max}}
  end

  # -- integer ---------------------------------------------------------------

  defp format_integer(_spec, value) when is_integer(value) and value < 0, do: {:error, :negative}

  defp format_integer(%FieldSpec{} = spec, value) when is_integer(value) do
    digits = Integer.to_string(value)

    digits =
      if spec.fixed? and spec.size, do: String.pad_leading(digits, spec.size, "0"), else: digits

    check_digits_length(spec, digits)
  end

  defp format_integer(%FieldSpec{} = spec, value) when is_binary(value) do
    digits = String.trim(value)

    if digits != "" and String.match?(digits, ~r/\A[0-9]+\z/) do
      check_digits_length(spec, digits)
    else
      {:error, {:invalid, :integer}}
    end
  end

  defp format_integer(_spec, _value), do: {:error, {:invalid, :integer}}

  defp check_digits_length(%FieldSpec{fixed?: true, size: size}, digits) when is_integer(size) do
    if byte_size(digits) == size, do: {:ok, digits}, else: {:error, {:wrong_length, size}}
  end

  defp check_digits_length(%FieldSpec{size: size}, digits) when is_integer(size) do
    if byte_size(digits) <= size, do: {:ok, digits}, else: {:error, {:too_long, size}}
  end

  defp check_digits_length(_spec, digits), do: {:ok, digits}

  # -- decimal ---------------------------------------------------------------

  defp format_decimal(%FieldSpec{decimals: places} = spec, value) when is_integer(places) do
    with {:ok, decimal} <- to_decimal(value),
         :ok <- check_sign(decimal),
         {:ok, rounded} <- check_places(decimal, places) do
      text = rounded |> Decimal.to_string(:normal) |> String.replace(".", ",")
      check_formatted_size(spec, text)
    end
  end

  defp to_decimal(%Decimal{coef: coef} = decimal) when is_integer(coef), do: {:ok, decimal}
  defp to_decimal(value) when is_integer(value), do: {:ok, Decimal.new(value)}

  defp to_decimal(value) when is_binary(value) do
    case Decimal.parse(String.trim(value)) do
      {%Decimal{coef: coef} = decimal, ""} when is_integer(coef) -> {:ok, decimal}
      _ -> {:error, {:invalid, :decimal}}
    end
  end

  # Floats and the special Decimal values (NaN, inf) land here.
  defp to_decimal(_value), do: {:error, {:invalid, :decimal}}

  defp check_sign(decimal), do: if(Decimal.negative?(decimal), do: {:error, :negative}, else: :ok)

  defp check_places(decimal, places) do
    rounded = Decimal.round(decimal, places)

    if Decimal.eq?(rounded, decimal),
      do: {:ok, rounded},
      else: {:error, {:too_many_decimals, places}}
  end

  defp check_formatted_size(%FieldSpec{size: size}, text) when is_integer(size) do
    if byte_size(text) <= size, do: {:ok, text}, else: {:error, {:too_long, size}}
  end

  defp check_formatted_size(_spec, text), do: {:ok, text}

  # -- date ------------------------------------------------------------------

  defp format_date(%Date{day: day, month: month, year: year}) when year in 1..9999 do
    {:ok, pad(day, 2) <> pad(month, 2) <> pad(year, 4)}
  end

  defp format_date(<<d::binary-size(2), m::binary-size(2), y::binary-size(4)>> = value) do
    with {day, ""} <- Integer.parse(d),
         {month, ""} <- Integer.parse(m),
         {year, ""} <- Integer.parse(y),
         true <- String.match?(value, ~r/\A[0-9]{8}\z/),
         {:ok, _date} <- Date.new(year, month, day) do
      {:ok, value}
    else
      _ -> {:error, {:invalid, :date}}
    end
  end

  defp format_date(_value), do: {:error, {:invalid, :date}}

  defp pad(number, width), do: number |> Integer.to_string() |> String.pad_leading(width, "0")

  # -- text ------------------------------------------------------------------

  @doc """
  Makes a text safe for a SPED line: `|` and control characters become spaces,
  characters outside Latin-1 are transliterated when possible, and the result is
  trimmed and NFC-normalized.

  ## Examples

      iex> SpedEfd.Field.sanitize_text("  A|B\\tC  ")
      {:ok, "A B C"}
      iex> SpedEfd.Field.sanitize_text("Café – São Paulo")
      {:ok, "Café - São Paulo"}
      iex> SpedEfd.Field.sanitize_text("Preço €5")
      {:error, {:unsupported_char, 0x20AC}}
  """
  @spec sanitize_text(binary()) :: {:ok, String.t()} | {:error, reason()}
  def sanitize_text(text) when is_binary(text) do
    if String.valid?(text) do
      text
      |> String.normalize(:nfc)
      |> codepoints()
      |> clean_codepoints()
      |> case do
        {:ok, pieces} ->
          result = pieces |> Enum.reverse() |> IO.iodata_to_binary() |> String.trim()
          {:ok, String.normalize(result, :nfc)}

        {:error, _} = error ->
          error
      end
    else
      {:error, {:invalid, :string}}
    end
  end

  defp clean_codepoints(codepoints) do
    Enum.reduce_while(codepoints, {:ok, []}, fn cp, {:ok, acc} ->
      case clean_codepoint(cp) do
        {:ok, piece} -> {:cont, {:ok, [piece | acc]}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp codepoints(text), do: for(<<cp::utf8 <- text>>, do: cp)

  defp clean_codepoint(?|), do: {:ok, " "}
  defp clean_codepoint(cp) when cp < 0x20 or cp in 0x7F..0x9F, do: {:ok, " "}
  defp clean_codepoint(cp) when cp <= 0xFF, do: {:ok, <<cp::utf8>>}

  defp clean_codepoint(cp) do
    case @ascii_lookalikes do
      %{^cp => ascii} -> {:ok, ascii}
      _ -> strip_marks(cp)
    end
  end

  defp strip_marks(cp) do
    base =
      <<cp::utf8>>
      |> :unicode.characters_to_nfd_binary()
      |> codepoints()
      |> Enum.reject(&(&1 in 0x0300..0x036F))

    if base != [] and Enum.all?(base, &(&1 <= 0xFF and &1 >= 0x20)) do
      {:ok, for(c <- base, into: "", do: <<c::utf8>>)}
    else
      {:error, {:unsupported_char, cp}}
    end
  end

  @doc """
  Converts text produced by this library (UTF-8, Latin-1 range only) to
  ISO-8859-1 bytes. Returns `{:error, {:unsupported_char, codepoint}}` for the
  first character that does not fit.

  ## Examples

      iex> SpedEfd.Field.to_latin1("São")
      {:ok, <<83, 227, 111>>}
  """
  @spec to_latin1(binary()) :: {:ok, binary()} | {:error, reason()}
  def to_latin1(text) when is_binary(text) do
    case :unicode.characters_to_binary(text, :utf8, :latin1) do
      bytes when is_binary(bytes) -> {:ok, bytes}
      {:error, _converted, <<cp::utf8, _::binary>>} -> {:error, {:unsupported_char, cp}}
      {:incomplete, _converted, _rest} -> {:error, {:invalid, :string}}
      {:error, _converted, _rest} -> {:error, {:invalid, :string}}
    end
  end
end
