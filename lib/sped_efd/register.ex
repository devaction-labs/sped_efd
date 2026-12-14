defmodule SpedEfd.Register do
  @moduledoc """
  Builds one line of the SPED file from a register code and a map of field
  values.

  Keys are the snake_case atoms of the layout (`:vl_bc_icms`, `:cod_part`); the
  string form of the same names is accepted too, so a decoded JSON map works.
  `REG` is the code and is never part of the map. Fields absent from the map are
  empty.

  The result is the line without line ending: `|C190|000|5102|18,00|...|`.
  Validation never raises on user data; it returns
  `{:error, [%{register:, field:, reason:}]}` with every problem found, not only
  the first. `reason` is one of:

    * `:required` - a mandatory field is empty (see below)
    * `{:too_long, max}` / `{:wrong_length, n}` - size rules
    * `{:invalid, type}` - the value is not a `type` (`:integer`, `:decimal`,
      `:date`, `:string`)
    * `{:too_many_decimals, n}`, `:negative`, `{:unsupported_char, codepoint}` -
      see `SpedEfd.Field`
    * `:unknown_field` - a key that is not a field of the register
    * `{:exactly_one_of, fields}` - e.g. `0000` takes `CNPJ` or `CPF`, not both
      or neither
    * `:unknown_register` / `:invalid_values` - the code is not in the layout (or
      the `cod_ver` is not supported) or
      the values are not a map

  A field is required when the layout marks it `O` (always filled). A few `C100`
  fields are required only for the situations whose `COD_SIT` the Guia lists
  (the fields of cancelled documents stay empty); the layout records that as
  `required_when`.
  """

  alias SpedEfd.{Field, Layout}
  alias SpedEfd.Layout.{FieldSpec, RegisterSpec}

  @type error :: %{register: String.t(), field: atom() | nil, reason: term()}

  @doc """
  Builds the line of register `code` under the layout of `cod_ver` (the
  `COD_VER` of register `0000`; there is no default, layouts differ by year).

  ## Examples

      iex> SpedEfd.Register.build("020", "0190", %{unid: "UN", descr: "Unidade"})
      {:ok, "|0190|UN|Unidade|"}
      iex> SpedEfd.Register.build("020", "0190", %{unid: "UN"})
      {:error, [%{register: "0190", field: :descr, reason: :required}]}
  """
  @spec build(Layout.cod_ver(), String.t(), map()) :: {:ok, String.t()} | {:error, [error()]}
  def build(cod_ver, code, values) when is_binary(code) do
    case Layout.register(cod_ver, code) do
      nil -> {:error, [%{register: code, field: nil, reason: :unknown_register}]}
      %RegisterSpec{} = spec -> build_with_spec(spec, values)
    end
  end

  defp build_with_spec(spec, values) when is_map(values) do
    unknown = unknown_fields(spec, values)

    results =
      for field <- spec.fields do
        {field.name,
         Field.format(field, fetch(values, field), required: required?(spec, field, values))}
      end

    errors =
      unknown ++
        for({name, {:error, reason}} <- results, do: error(spec, name, reason)) ++
        exclusivity_errors(spec, results)

    case errors do
      [] ->
        texts = for {_name, {:ok, text}} <- results, do: text
        {:ok, "|" <> Enum.join([spec.code | texts], "|") <> "|"}

      errors ->
        {:error, errors}
    end
  end

  defp build_with_spec(spec, _values), do: {:error, [error(spec, nil, :invalid_values)]}

  @doc """
  The value of `field` in `values`, looked up by atom or string key.
  """
  @spec fetch(map(), FieldSpec.t()) :: term()
  def fetch(values, %FieldSpec{name: name}) do
    case values do
      %{^name => value} -> value
      _ -> Map.get(values, Atom.to_string(name))
    end
  end

  defp unknown_fields(spec, values) do
    known = MapSet.new(spec.fields, & &1.name)

    for key <- Map.keys(values),
        not known_key?(known, key),
        do: error(spec, key, :unknown_field)
  end

  defp known_key?(known, key) when is_atom(key), do: MapSet.member?(known, key)

  defp known_key?(known, key) when is_binary(key),
    do: Enum.any?(known, &(Atom.to_string(&1) == key))

  defp known_key?(_known, _key), do: false

  defp required?(_spec, %FieldSpec{required?: true}, _values), do: true
  defp required?(_spec, %FieldSpec{required_when: nil}, _values), do: false

  defp required?(spec, %FieldSpec{required_when: {dependency, accepted}}, values) do
    with %FieldSpec{} = dep_spec <- Enum.find(spec.fields, &(&1.name == dependency)),
         {:ok, text} <- Field.format(dep_spec, fetch(values, dep_spec), required: false) do
      text in accepted
    else
      _ -> false
    end
  end

  defp exclusivity_errors(spec, results) do
    filled = for {name, {:ok, text}} <- results, text != "", into: MapSet.new(), do: name

    for group <- spec.exactly_one_of,
        Enum.count(group, &MapSet.member?(filled, &1)) != 1,
        do: error(spec, hd(group), {:exactly_one_of, group})
  end

  defp error(spec, field, reason), do: %{register: spec.code, field: field, reason: reason}
end
