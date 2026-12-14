defmodule SpedEfd.Layout.FieldSpec do
  @moduledoc """
  One field of a register, as declared by the layout file.

    * `:name` - snake_case atom of the field name (`:vl_bc_icms`)
    * `:type` - `:string`, `:integer`, `:decimal` or `:date`
    * `:size` - maximum size in characters (`nil` means the layout sets no limit
      beyond the general 255 of the Guia Prático, section 3)
    * `:decimals` - fixed number of decimals for `:decimal` fields
    * `:fixed?` - the Guia marks the size with `*`: exactly that many characters
    * `:required?` - the Guia marks the field `O` (always filled)
    * `:required_when` - a list of conditions (all must hold): the field is also
      required when they do
    * `:forbidden_when` - a list of conditions (all must hold): the field must be
      empty when they do (the Guia says it "must not be filled")

  A condition is `{field, :in, values}` (the formatted value of `field` in the
  same register is one of `values`) or `{field, :not_in, values}` (it is not).
  In the layout file a condition is `{"field": ..., "values": [...]}` or
  `{"field": ..., "not_values": [...]}`, and `required_when`/`forbidden_when` is
  one condition or a list of them.
  """

  @type type :: :string | :integer | :decimal | :date

  @type condition :: {atom(), :in | :not_in, [String.t()]}

  @type t :: %__MODULE__{
          name: atom(),
          type: type(),
          size: pos_integer() | nil,
          decimals: non_neg_integer() | nil,
          fixed?: boolean(),
          required?: boolean(),
          required_when: [condition()] | nil,
          forbidden_when: [condition()] | nil
        }

  @enforce_keys [:name, :type]
  defstruct [
    :name,
    :type,
    :size,
    :decimals,
    fixed?: false,
    required?: false,
    required_when: nil,
    forbidden_when: nil
  ]

  @doc """
  Parses the `required_when`/`forbidden_when` entry of a layout file (`nil`, one
  condition object or a list of them) into a list of conditions, or `nil`.

  The layout files are trusted data embedded at build time, so atoms are made
  from them here and never from user input.
  """
  @spec parse_conditions(nil | map() | [map()]) :: [condition()] | nil
  def parse_conditions(nil), do: nil
  def parse_conditions(%{} = condition), do: parse_conditions([condition])

  def parse_conditions(conditions) when is_list(conditions) do
    Enum.map(conditions, fn
      %{"field" => field, "values" => values} -> {String.to_atom(field), :in, values}
      %{"field" => field, "not_values" => values} -> {String.to_atom(field), :not_in, values}
    end)
  end
end
