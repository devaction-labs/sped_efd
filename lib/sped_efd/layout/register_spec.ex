defmodule SpedEfd.Layout.RegisterSpec do
  @moduledoc """
  One register of the layout: its ordered fields (without the leading `REG`,
  which is the `:code`) and its place in the hierarchy.

    * `:code` - `"C100"`
    * `:block` - `"C"`
    * `:level` - hierarchical level of the Guia Prático (0 to 3)
    * `:parent` - code of the parent register, when the layout names one
    * `:occurrence` - `"1"`, `"1:1"`, `"1:N"` or `"V"` (several per file)
    * `:exactly_one_of` - groups of fields of which exactly one must be filled
  """

  alias SpedEfd.Layout.FieldSpec

  @type t :: %__MODULE__{
          code: String.t(),
          block: String.t(),
          level: 0..3,
          parent: String.t() | nil,
          occurrence: String.t(),
          fields: [FieldSpec.t()],
          exactly_one_of: [[atom()]]
        }

  @enforce_keys [:code, :block, :level, :fields]
  defstruct [:code, :block, :level, :parent, :occurrence, :fields, exactly_one_of: []]
end
