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
    * `:required_when` - `{field, values}`: the field is also required when the
      value of `field` in the same register is one of `values`
  """

  @type type :: :string | :integer | :decimal | :date

  @type t :: %__MODULE__{
          name: atom(),
          type: type(),
          size: pos_integer() | nil,
          decimals: non_neg_integer() | nil,
          fixed?: boolean(),
          required?: boolean(),
          required_when: {atom(), [String.t()]} | nil
        }

  @enforce_keys [:name, :type]
  defstruct [:name, :type, :size, :decimals, fixed?: false, required?: false, required_when: nil]
end
