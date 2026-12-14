defmodule SpedEfd.File do
  @moduledoc """
  Assembles the whole SPED Fiscal file from a document map.

  The caller supplies only content registers. The block openers (`0001`,
  `B001`, ...), closers (`0990`, `B990`, ...) and the whole of Bloco 9 are
  produced here, so line counts and ordering are right by construction.

  ## The document

      %{
        header: %{...},                  # 0000, required
        company: %{...},                 # 0005, required
        accountant: %{...},              # 0100, optional
        participants: [%{...}],          # 0150
        units: [%{...}],                 # 0190
        items: [%{...}],                 # 0200
        documents: [                     # C100
          %{...c100 fields...,
            difal: %{...},               # C101, optional, 1:1 under its C100
            items: [%{...}],             # C170, under their C100
            analytics: [%{...}]}         # C190, under their C100
        ],
        transport_documents: [           # D100 (CT-e 57, CT-e OS 67, ...)
          %{...d100 fields...,
            difal: %{...},               # D101, optional, 1:1 under its D100
            analytics: [%{...}]}         # D190, under their D100
        ],
        assessments: [                   # E100
          %{dt_ini: ..., dt_fin: ...,
            icms: %{...,                 # E110, required under each E100
              adjustments: [%{...}],     # E111, optional, under the E110
              obligations: [%{...}]}}    # E116, required when there is an amount to pay
        ],
        st_assessments: [                # E200 (ICMS-ST), one per UF where ST applies
          %{uf: ..., dt_ini: ..., dt_fin: ...,
            icms_st: %{...,              # E210, required under each E200
              adjustments: [%{...}],     # E220, optional, under the E210
              obligations: [%{...}]}}    # E250, required when there is an amount to pay
        ],
        difal_assessments: [             # E300 (FCP and DIFAL, EC 87/15), one per UF
          %{uf: ..., dt_ini: ..., dt_fin: ...,
            difal: %{...,                # E310, required under each E300
              obligations: [%{...}]}}    # E316, under the E310
        ],
        inventories: [                   # H005 (inventory totals), one per inventory date
          %{dt_inv: ..., vl_inv: ..., mot_inv: ...,
            items: [                     # H010, under their H005
              %{...h010 fields...,
                icms: %{...},            # H020, 1:1 under its H010
                st_info: %{...}}]}       # H030, 1:1 under its H010 (MOT_INV 06)
        ],
        indicators: %{...}               # 1010, required
      }

  Every register map uses the field names of the layout as snake_case atoms; see
  `SpedEfd.Register`.

  ## Layout selection

  The layout is picked from `header.cod_ver` and must be the one valid on
  `header.dt_fin` (see `SpedEfd.Layout` for the version table). A `COD_VER`
  that is unsupported or does not match the period is
  `{:unsupported_cod_ver, cod_ver}` or
  `{:cod_ver_period_mismatch, %{cod_ver:, dt_fin:, expected:}}` on field
  `:cod_ver` of register `0000`; nothing else is validated until the header is
  right. There is no default `COD_VER`.

  ## Blocks

  Order is `0, B, C, D, E, G, H, K, 1, 9`. `IND_MOV` of the openers: block 0
  and block 1 are always `0` (`0000` and `1010` are mandatory); block C is `0`
  when `:documents` is not empty, block E when any of `:assessments`,
  `:st_assessments` or `:difal_assessments` produces a register, and
  `1` otherwise; block D is `0` when `:transport_documents` is not empty and `1`
  otherwise; block H is `0` when `:inventories` is not empty and `1` otherwise;
  blocks B, G and K are always emitted empty with `IND_MOV = 1`
  (the Guia asks every taxpayer outside the Distrito Federal for just `B001` and
  `B990`; G and K are out of scope of this version, and so are the communication
  and telecommunication registers of block D, D500 and D700).

  The counts follow the Guia: the total of block 0 includes `0000`, the total of
  block 9 includes `9999`, and `9900` totals every register of the file
  including `9001`, `9900`, `9990` and `9999` themselves.

  ## C100 children

  Following the Guia (exceptions 1 to 4): a document whose `COD_SIT` is `02`,
  `03`, `04` or `05` takes no children, and one whose `COD_SIT` is `00`, `01`,
  `06`, `07` or `08` takes at least one `C190`. A `C170` is optional (own NF-e
  usually go without). `C101` (`:difal`, a single map) is optional, and like the
  other children it is not allowed for `COD_SIT` `02` to `05`; the library does
  not check the conditions of the Guia (NF-e model 55, interstate sale to a
  consumer who is not an ICMS taxpayer). Lines come out as `C100`, `C101`,
  `C170`..., `C190`...

  ## D100 children

  Same exceptions as C100 (Guia, D100 exceptions 1 to 4): a document whose
  `COD_SIT` is `02`, `03`, `04` or `05` takes no children (neither `D190` nor
  `D101`), and one whose `COD_SIT` is `00`, `01`, `06`, `07` or `08` takes at least
  one `D190`. `D101` (`:difal`, a single map) is optional; the library does not
  check the interstate condition of the Guia (it depends on `COD_MUN_ORIG` and
  `COD_MUN_DEST`). Lines come out as `D100`, `D101`, `D190`.

  ## NFC-e (C100 with `COD_MOD` 65)

  Guia, `C100` exception 9 and field 04: for an NFC-e only `C100` and `C190` are
  presented, `COD_PART` is not required (and not allowed) and `VL_BC_ICMS_ST`,
  `VL_ICMS_ST`, `VL_IPI`, `VL_PIS`, `VL_COFINS`, `VL_PIS_ST` and `VL_COFINS_ST` are
  not informed. The layout encodes that as `forbidden_when`; a value in any of
  them (zero included) is `{:not_allowed_when, {:cod_mod, "65"}}`. `C170` is not
  rejected: the Guia says "via de regra" only `C100` and `C190`.

  ## Bloco E groups

  Bloco E carries, in this order, the `E100` group (`E100`, `E110`, `E111`...,
  `E116`...), the `E200` group (`E200`, `E210`, `E220`..., `E250`...) and the `E300`
  group (`E300`, `E310`, `E316`...), each in the order of its list. `E110`, `E210` and
  `E310` are required under their parent (`:icms`, `:icms_st`, `:difal`); the keys
  `:adjustments` (`E111` under `E110`, `E220` under `E210`) and `:obligations` (`E116`
  under `E110`, `E250` under `E210`, `E316` under `E310`) live inside those maps.
  `E112`, `E113`, `E230`, `E240`, `E311`, `E312` and `E313` are not covered.

  Rules encoded: the dates of `E200` and `E300` must lie inside the period of
  `0000` (`{:outside_period, %{from:, to:}}`) and `DT_INI` may not be after
  `DT_FIN` (`:before_dt_ini`); an `E110` whose `VL_ICMS_RECOLHER + DEB_ESP` is
  greater than zero requires at least one `E116`, an `E210` whose
  `VL_ICMS_RECOL_ST + DEB_ESP_ST` is greater than zero at least one `E250`, and an
  `E310` whose `VL_RECOL_DIFAL + DEB_ESP_DIFAL + VL_RECOL_FCP + DEB_ESP_FCP` is
  greater than zero at least one `E316` (`{:required_child, "E116"}` and so on).

  Not encoded: that the periods of a UF are contiguous and do not overlap; that the
  `E200`/`E300` is present when the documents call for it; that the `VL_OR` of the
  `E116`/`E250`/`E316` add up to the `E110`/`E210`/`E310` amounts; that the `E111`/`E220`
  codes agree with the totals of their parent; every arithmetic or origin rule of `E210`
  and `E310` (balances, totals from `C190`, `C101`/`D101`, `E220`); the `UF`
  table; the pairing of `NUM_PROC` with `IND_PROC` and `PROC` in `E116`, `E250` and `E316`; `MES_REF` not after `DT_INI`. The
  caller supplies the totals and they are not cross-checked.

  ## Bloco H (inventory)

  Each `H005` (`:inventories`) carries its `H010` in `:items`; each `H010` may carry
  `:icms` (`H020`) and `:st_info` (`H030`), both 1:1. `COD_ITEM`, `UNID` and `COD_PART`
  of the `H010` are not looked up in `0200`, `0190` and `0150`.

  Rules encoded (Guia 3.1.8 and 3.2.4, identical): `DT_INV` may not be after the
  `DT_FIN` of `0000` (`{:after_dt_fin, date}`), and an inventory with `MOT_INV` `01`
  cannot be presented after the second month following `DT_INV`
  (`:inventory_too_late`); an `H005` with `VL_INV` greater than zero requires at
  least one `H010` (`{:required_child, "H010"}`), and with `VL_INV` zero takes none
  (`{:children_not_allowed, :zero_inventory}`); `VL_INV` must equal the sum of the
  `VL_ITEM` of its `H010` (`{:vl_inv_mismatch, %{expected:}}`); `H020` is required on
  every `H010` when `MOT_INV` is `03`, `04` or `05` (for `02` it is optional, the
  Guia asks it only for the items whose taxation changed); `H030` is required on every
  `H010` when `MOT_INV` is `06` and not allowed for any other motive
  (`{:not_allowed_for_mot_inv, mot_inv}`). `COD_PART` of the `H010` is required when
  `IND_PROP` is `1` or `2` (layout `required_when`).

  Not encoded: that `COD_ITEM`, `UNID` and `COD_PART` exist in `0200`/`0190`/`0150`; the
  `H005` with `MOT_INV` `06` that the Guia asks when `C180`, `C181`, `C185`, `C186`,
  `C330`, `C380`, `C430`, `C480`, `C815` or `C870` are present (those registers are not
  covered); the February `H005` (`01`, 31/12) warning of the PVA; `COD_CTA`, mandatory
  only for the profiles A and B; that `H020` is absent for `MOT_INV` `01` and `06`.

  ## Errors

  `{:error, errors}` lists every problem, each
  `%{register:, field:, reason:, path:}`; `path` locates the offending map in the
  document (`[:documents, 0, :items, 1]`).
  """

  alias SpedEfd.{Field, Layout, Register}

  @document_keys ~w(header company accountant participants units items documents transport_documents assessments st_assessments difal_assessments inventories indicators)a
  @closer_fields %{
    "0" => :qtd_lin_0,
    "B" => :qtd_lin_b,
    "C" => :qtd_lin_c,
    "D" => :qtd_lin_d,
    "E" => :qtd_lin_e,
    "G" => :qtd_lin_g,
    "H" => :qtd_lin_h,
    "K" => :qtd_lin_k,
    "1" => :qtd_lin_1
  }
  @no_children_sit ~w(02 03 04 05)
  @with_analytics_sit ~w(00 01 06 07 08)

  @type document :: %{optional(atom()) => term()}
  @type error :: %{register: String.t() | nil, field: term(), reason: term(), path: list()}

  @doc """
  Returns the lines of the file, in order, without line endings.
  """
  @spec lines(document()) :: {:ok, [String.t()]} | {:error, [error()]}
  def lines(document) when is_map(document) do
    with {:ok, cv} <- resolve_cod_ver(document) do
      {content, errors} = content_lines(cv, document)

      case errors do
        [] -> {:ok, assemble(cv, content)}
        errors -> {:error, Enum.reverse(errors)}
      end
    end
  end

  def lines(_document),
    do: {:error, [%{register: nil, field: nil, reason: :invalid_document, path: []}]}

  @doc """
  Renders the file as UTF-8 text with CRLF after every line, Latin-1 range only.
  """
  @spec render(document()) :: {:ok, String.t()} | {:error, [error()]}
  def render(document) do
    with {:ok, lines} <- lines(document) do
      {:ok, Enum.map_join(lines, "", &(&1 <> "\r\n"))}
    end
  end

  @doc """
  Renders the file as ISO-8859-1 bytes with CRLF after every line.
  """
  @spec render_latin1(document()) :: {:ok, binary()} | {:error, [error()]}
  def render_latin1(document) do
    with {:ok, text} <- render(document) do
      case Field.to_latin1(text) do
        {:ok, bytes} -> {:ok, bytes}
        {:error, reason} -> {:error, [%{register: nil, field: nil, reason: reason, path: []}]}
      end
    end
  end

  # -- layout selection ----------------------------------------------------------

  # The layout is picked from the COD_VER of the header and must be the one valid
  # on DT_FIN. When it cannot be decided nothing else is validated: the caller
  # fixes the header first.
  defp resolve_cod_ver(document) do
    case Map.get(document, :header) do
      header when is_map(header) -> resolve_from_header(header)
      _ -> {:error, [header_error(nil, :required)]}
    end
  end

  defp resolve_from_header(header) do
    [cod_ver_spec, dt_fin_spec] = Enum.map([:cod_ver, :dt_fin], &header_spec/1)

    with {:ok, cod_ver} <- header_value(header, cod_ver_spec),
         {:ok, dt_fin} <- header_value(header, dt_fin_spec),
         {:ok, date} <- parse_date(dt_fin),
         :ok <- check_supported(cod_ver) do
      check_period(cod_ver, date)
    end
  end

  defp header_spec(name) do
    # COD_VER and DT_FIN are defined identically in every layout.
    "0000"
    |> then(&Layout.fields(List.last(Layout.cod_vers()), &1))
    |> Enum.find(&(&1.name == name))
  end

  defp header_value(header, spec) do
    case Field.format(spec, Register.fetch(header, spec), required: true) do
      {:ok, text} -> {:ok, text}
      {:error, reason} -> {:error, [header_error(spec.name, reason)]}
    end
  end

  defp parse_date(<<d::binary-size(2), m::binary-size(2), y::binary-size(4)>>) do
    case Date.new(String.to_integer(y), String.to_integer(m), String.to_integer(d)) do
      {:ok, date} -> {:ok, date}
      {:error, _} -> {:error, [header_error(:dt_fin, {:invalid, :date})]}
    end
  end

  defp check_supported(cod_ver) do
    if Layout.supported?(cod_ver) do
      :ok
    else
      {:error, [header_error(:cod_ver, {:unsupported_cod_ver, cod_ver})]}
    end
  end

  defp check_period(cod_ver, date) do
    case Layout.cod_ver_for(date) do
      {:ok, ^cod_ver} ->
        {:ok, cod_ver}

      other ->
        expected =
          case other do
            {:ok, valid} -> valid
            :error -> nil
          end

        reason = {:cod_ver_period_mismatch, %{cod_ver: cod_ver, dt_fin: date, expected: expected}}
        {:error, [header_error(:cod_ver, reason)]}
    end
  end

  defp header_error(field, reason),
    do: %{register: "0000", field: field, reason: reason, path: [:header]}

  # -- content -----------------------------------------------------------------

  # Returns `{blocks, errors}`; blocks is a list of `{block, ind_mov, pre, body}`
  # where `pre` are the lines of the block that precede its opener (0000) and
  # `body` the content lines, each as `{code, text}`.
  defp content_lines(cv, document) do
    acc = {[], unknown_key_errors(document)}

    {blocks, errors} =
      acc
      |> block_0(cv, document)
      |> simple_block("B", 1)
      |> block_c(cv, document)
      |> block_d(cv, document)
      |> block_e(cv, document)
      |> simple_block("G", 1)
      |> block_h(cv, document)
      |> simple_block("K", 1)
      |> block_1(cv, document)

    {Enum.reverse(blocks), errors}
  end

  defp unknown_key_errors(document) do
    for key <- Map.keys(document), key not in @document_keys do
      %{register: nil, field: key, reason: :unknown_key, path: []}
    end
  end

  defp block_0({blocks, errors}, cv, document) do
    {header, errors} =
      emit(cv, {[], errors}, "0000", fetch_required(document, :header), [:header])

    {company, errors} =
      emit(cv, {[], errors}, "0005", fetch_required(document, :company), [:company])

    {accountant, errors} =
      optional(cv, errors, "0100", Map.get(document, :accountant), [:accountant])

    {participants, errors} =
      many(cv, errors, "0150", Map.get(document, :participants), :participants)

    {units, errors} = many(cv, errors, "0190", Map.get(document, :units), :units)
    {items, errors} = many(cv, errors, "0200", Map.get(document, :items), :items)

    body = company ++ accountant ++ participants ++ units ++ items
    {[{"0", 0, header, body} | blocks], errors}
  end

  defp block_c({blocks, errors}, cv, document) do
    {body, errors} = documents(cv, errors, Map.get(document, :documents))
    {[{"C", if(body == [], do: 1, else: 0), [], body} | blocks], errors}
  end

  defp block_d({blocks, errors}, cv, document) do
    {body, errors} = transport_documents(cv, errors, Map.get(document, :transport_documents))
    {[{"D", if(body == [], do: 1, else: 0), [], body} | blocks], errors}
  end

  defp block_e({blocks, errors}, cv, document) do
    {e100, errors} = assessments(cv, errors, Map.get(document, :assessments))
    header = Map.get(document, :header)

    {e200, errors} =
      group(cv, errors, Map.get(document, :st_assessments), :st_assessments, &e200/5, header)

    {e300, errors} =
      group(
        cv,
        errors,
        Map.get(document, :difal_assessments),
        :difal_assessments,
        &e300/5,
        header
      )

    body = e100 ++ e200 ++ e300
    {[{"E", if(body == [], do: 1, else: 0), [], body} | blocks], errors}
  end

  defp block_h({blocks, errors}, cv, document) do
    {body, errors} = inventories(cv, errors, Map.get(document, :inventories), document)
    {[{"H", if(body == [], do: 1, else: 0), [], body} | blocks], errors}
  end

  defp block_1({blocks, errors}, cv, document) do
    {body, errors} =
      emit(cv, {[], errors}, "1010", fetch_required(document, :indicators), [:indicators])

    {[{"1", 0, [], body} | blocks], errors}
  end

  defp simple_block({blocks, errors}, block, ind_mov),
    do: {[{block, ind_mov, [], []} | blocks], errors}

  defp fetch_required(document, key) do
    case Map.get(document, key) do
      nil -> :missing
      value -> value
    end
  end

  # `emit` appends `{code, line}` to the first accumulator element or records
  # errors (newest first; `lines/1` reverses them).
  defp emit(_cv, {lines, errors}, code, :missing, path) do
    {lines, [%{register: code, field: nil, reason: :required, path: path} | errors]}
  end

  defp emit(cv, {lines, errors}, code, values, path) do
    case Register.build(cv, code, values) do
      {:ok, line} -> {lines ++ [{code, line}], errors}
      {:error, errs} -> {lines, prepend_errors(errors, errs, path)}
    end
  end

  defp prepend_errors(errors, errs, path) do
    Enum.reduce(errs, errors, fn err, acc -> [Map.put(err, :path, path) | acc] end)
  end

  defp optional(_cv, errors, _code, nil, _path), do: {[], errors}
  defp optional(cv, errors, code, values, path), do: emit(cv, {[], errors}, code, values, path)

  defp many(_cv, errors, _code, nil, _key), do: {[], errors}

  defp many(cv, errors, code, list, key) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.reduce({[], errors}, fn {values, index}, acc ->
      emit(cv, acc, code, values, [key, index])
    end)
  end

  defp many(_cv, errors, code, _other, key) do
    {[], [%{register: code, field: key, reason: :invalid_list, path: []} | errors]}
  end

  # -- C100 with its children --------------------------------------------------

  defp documents(_cv, errors, nil), do: {[], errors}

  defp documents(cv, errors, list) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.reduce({[], errors}, fn {document, index}, {lines, errors} ->
      {doc_lines, errors} = c100(cv, errors, document, [:documents, index])
      {lines ++ doc_lines, errors}
    end)
  end

  defp documents(_cv, errors, _other) do
    {[], [%{register: "C100", field: :documents, reason: :invalid_list, path: []} | errors]}
  end

  defp c100(cv, errors, document, path) when is_map(document) do
    {difal, document} = Map.pop(document, :difal)
    {items, document} = pop_children(document, :items)
    {analytics, document} = pop_children(document, :analytics)

    {parent, errors} = emit(cv, {[], errors}, "C100", document, path)
    errors = child_rules(cv, errors, document, difal, items, analytics, path)

    {c101, errors} = optional(cv, errors, "C101", difal, path ++ [:difal])
    {c170, errors} = many_at(cv, errors, "C170", items, path ++ [:items])
    {c190, errors} = many_at(cv, errors, "C190", analytics, path ++ [:analytics])
    {parent ++ c101 ++ c170 ++ c190, errors}
  end

  defp c100(cv, errors, document, path), do: emit(cv, {[], errors}, "C100", document, path)

  defp pop_children(document, key) do
    case Map.pop(document, key) do
      {nil, rest} -> {[], rest}
      {value, rest} -> {value, rest}
    end
  end

  defp many_at(cv, errors, code, list, path) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.reduce({[], errors}, fn {values, index}, acc ->
      emit(cv, acc, code, values, path ++ [index])
    end)
  end

  defp many_at(_cv, errors, code, _other, path) do
    {[],
     [
       %{register: code, field: List.last(path), reason: :invalid_list, path: Enum.drop(path, -1)}
       | errors
     ]}
  end

  defp child_rules(cv, errors, document, difal, items, analytics, path) do
    case cod_sit(cv, "C100", document) do
      sit when sit in @no_children_sit ->
        if is_nil(difal) and items == [] and analytics == [] do
          errors
        else
          [
            %{register: "C100", field: :cod_sit, reason: {:children_not_allowed, sit}, path: path}
            | errors
          ]
        end

      sit when sit in @with_analytics_sit ->
        if is_list(analytics) and analytics != [] do
          errors
        else
          [
            %{register: "C100", field: :analytics, reason: {:required_child, "C190"}, path: path}
            | errors
          ]
        end

      _ ->
        errors
    end
  end

  defp cod_sit(cv, code, document) do
    spec = Enum.find(Layout.fields(cv, code), &(&1.name == :cod_sit))

    case Field.format(spec, Register.fetch(document, spec), required: false) do
      {:ok, text} -> text
      {:error, _} -> nil
    end
  end

  # -- D100 with its D101 and D190 ---------------------------------------------------

  defp transport_documents(_cv, errors, nil), do: {[], errors}

  defp transport_documents(cv, errors, list) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.reduce({[], errors}, fn {document, index}, {lines, errors} ->
      {doc_lines, errors} = d100(cv, errors, document, [:transport_documents, index])
      {lines ++ doc_lines, errors}
    end)
  end

  defp transport_documents(_cv, errors, _other) do
    {[],
     [%{register: "D100", field: :transport_documents, reason: :invalid_list, path: []} | errors]}
  end

  defp d100(cv, errors, document, path) when is_map(document) do
    {difal, document} = Map.pop(document, :difal)
    {analytics, document} = pop_children(document, :analytics)

    {parent, errors} = emit(cv, {[], errors}, "D100", document, path)
    errors = d100_child_rules(cv, errors, document, difal, analytics, path)

    {d101, errors} = optional(cv, errors, "D101", difal, path ++ [:difal])
    {d190, errors} = many_at(cv, errors, "D190", analytics, path ++ [:analytics])
    {parent ++ d101 ++ d190, errors}
  end

  defp d100(cv, errors, document, path), do: emit(cv, {[], errors}, "D100", document, path)

  defp d100_child_rules(cv, errors, document, difal, analytics, path) do
    case cod_sit(cv, "D100", document) do
      sit when sit in @no_children_sit ->
        if is_nil(difal) and analytics == [] do
          errors
        else
          [
            %{register: "D100", field: :cod_sit, reason: {:children_not_allowed, sit}, path: path}
            | errors
          ]
        end

      sit when sit in @with_analytics_sit ->
        if is_list(analytics) and analytics != [] do
          errors
        else
          [
            %{register: "D100", field: :analytics, reason: {:required_child, "D190"}, path: path}
            | errors
          ]
        end

      _ ->
        errors
    end
  end

  # -- H005 with its H010, H020 and H030 --------------------------------------------

  @inventory_with_icms_info ~w(03 04 05)

  defp inventories(_cv, errors, nil, _document), do: {[], errors}

  defp inventories(cv, errors, list, document) when is_list(list) do
    header = Map.get(document, :header)

    list
    |> Enum.with_index()
    |> Enum.reduce({[], errors}, fn {inventory, index}, {lines, errors} ->
      {inventory_lines, errors} = h005(cv, errors, inventory, [:inventories, index], header)
      {lines ++ inventory_lines, errors}
    end)
  end

  defp inventories(_cv, errors, _other, _document) do
    {[], [%{register: "H005", field: :inventories, reason: :invalid_list, path: []} | errors]}
  end

  defp h005(cv, errors, inventory, path, header) when is_map(inventory) do
    {items, inventory} = pop_children(inventory, :items)

    {parent, errors} = emit(cv, {[], errors}, "H005", inventory, path)
    errors = inventory_date_errors(cv, errors, inventory, header, path)
    errors = inventory_child_rules(cv, errors, inventory, items, path)

    {h010, errors} = h010_list(cv, errors, inventory, items, path ++ [:items])
    {parent ++ h010, errors}
  end

  defp h005(cv, errors, inventory, path, _header),
    do: emit(cv, {[], errors}, "H005", inventory, path)

  defp h010_list(cv, errors, inventory, items, path) when is_list(items) do
    mot_inv = text_of(cv, "H005", inventory, :mot_inv)

    items
    |> Enum.with_index()
    |> Enum.reduce({[], errors}, fn {item, index}, {lines, errors} ->
      {item_lines, errors} = h010(cv, errors, item, mot_inv, path ++ [index])
      {lines ++ item_lines, errors}
    end)
  end

  defp h010_list(cv, errors, _inventory, items, path),
    do: many_at(cv, errors, "H010", items, path)

  defp h010(cv, errors, item, mot_inv, path) when is_map(item) do
    {icms, item} = Map.pop(item, :icms)
    {st_info, item} = Map.pop(item, :st_info)

    {parent, errors} = emit(cv, {[], errors}, "H010", item, path)
    errors = item_child_rules(errors, mot_inv, icms, st_info, path)

    {h020, errors} = optional(cv, errors, "H020", icms, path ++ [:icms])
    {h030, errors} = optional(cv, errors, "H030", st_info, path ++ [:st_info])
    {parent ++ h020 ++ h030, errors}
  end

  defp h010(cv, errors, item, _mot_inv, path), do: emit(cv, {[], errors}, "H010", item, path)

  # H020 is asked for MOT_INV 03 to 05 (and optional for 02, only the items whose
  # taxation changed); H030 only for MOT_INV 06.
  defp item_child_rules(errors, mot_inv, icms, st_info, path) do
    errors =
      if mot_inv in @inventory_with_icms_info and is_nil(icms) do
        [
          %{register: "H010", field: :icms, reason: {:required_child, "H020"}, path: path}
          | errors
        ]
      else
        errors
      end

    cond do
      mot_inv == "06" and is_nil(st_info) ->
        [
          %{register: "H010", field: :st_info, reason: {:required_child, "H030"}, path: path}
          | errors
        ]

      is_binary(mot_inv) and mot_inv != "06" and not is_nil(st_info) ->
        [
          %{
            register: "H010",
            field: :st_info,
            reason: {:not_allowed_for_mot_inv, mot_inv},
            path: path
          }
          | errors
        ]

      true ->
        errors
    end
  end

  # H010 is required when VL_INV > 0, forbidden when it is zero, and VL_INV is the
  # sum of the VL_ITEM of the H010 (a non-list is reported by the H010 build).
  defp inventory_child_rules(cv, errors, inventory, items, path) when is_list(items) do
    case decimal_of(cv, "H005", inventory, :vl_inv) do
      nil ->
        errors

      vl_inv ->
        cond do
          Decimal.gt?(vl_inv, 0) and items == [] ->
            [
              %{register: "H005", field: :items, reason: {:required_child, "H010"}, path: path}
              | errors
            ]

          Decimal.eq?(vl_inv, 0) and items != [] ->
            [
              %{
                register: "H005",
                field: :items,
                reason: {:children_not_allowed, :zero_inventory},
                path: path
              }
              | errors
            ]

          Decimal.gt?(vl_inv, 0) ->
            sum_errors(cv, errors, vl_inv, items, path)

          true ->
            errors
        end
    end
  end

  defp inventory_child_rules(_cv, errors, _inventory, _items, _path), do: errors

  defp sum_errors(cv, errors, vl_inv, items, path) do
    values = for item <- items, is_map(item), do: decimal_of(cv, "H010", item, :vl_item)

    if Enum.all?(values, &match?(%Decimal{}, &1)) do
      expected = Enum.reduce(values, Decimal.new(0), &Decimal.add/2)

      if Decimal.eq?(expected, vl_inv) do
        errors
      else
        [
          %{
            register: "H005",
            field: :vl_inv,
            reason: {:vl_inv_mismatch, %{expected: expected}},
            path: path
          }
          | errors
        ]
      end
    else
      errors
    end
  end

  # DT_INV may not be after the DT_FIN of 0000; an inventory at the end of the
  # period (MOT_INV 01) cannot be presented after the second month after DT_INV.
  defp inventory_date_errors(cv, errors, inventory, header, path) when is_map(header) do
    with %Date{} = dt_fin <- date_of(cv, "0000", header, :dt_fin),
         %Date{} = dt_inv <- date_of(cv, "H005", inventory, :dt_inv) do
      months = dt_fin.year * 12 + dt_fin.month - (dt_inv.year * 12 + dt_inv.month)

      cond do
        Date.compare(dt_inv, dt_fin) == :gt ->
          [
            %{register: "H005", field: :dt_inv, reason: {:after_dt_fin, dt_fin}, path: path}
            | errors
          ]

        months > 2 and text_of(cv, "H005", inventory, :mot_inv) == "01" ->
          [%{register: "H005", field: :dt_inv, reason: :inventory_too_late, path: path} | errors]

        true ->
          errors
      end
    else
      _ -> errors
    end
  end

  defp inventory_date_errors(_cv, errors, _inventory, _header, _path), do: errors

  defp text_of(cv, code, values, name) do
    spec = Enum.find(Layout.fields(cv, code), &(&1.name == name))

    case Field.format(spec, Register.fetch(values, spec), required: false) do
      {:ok, ""} -> nil
      {:ok, text} -> text
      {:error, _} -> nil
    end
  end

  defp decimal_of(cv, code, values, name) do
    case text_of(cv, code, values, name) do
      nil -> nil
      text -> text |> String.replace(",", ".") |> Decimal.new()
    end
  end

  # -- E100 with its E110 ---------------------------------------------------------

  defp assessments(_cv, errors, nil), do: {[], errors}

  defp assessments(cv, errors, list) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.reduce({[], errors}, fn {assessment, index}, {lines, errors} ->
      {assessment_lines, errors} = e100(cv, errors, assessment, [:assessments, index])
      {lines ++ assessment_lines, errors}
    end)
  end

  defp assessments(_cv, errors, _other) do
    {[], [%{register: "E100", field: :assessments, reason: :invalid_list, path: []} | errors]}
  end

  defp e100(cv, errors, assessment, path) when is_map(assessment) do
    {icms, assessment} = Map.pop(assessment, :icms)
    {adjustments, icms} = pop_if_map(icms, :adjustments)
    {obligations, icms} = pop_if_map(icms, :obligations)

    {parent, errors} = emit(cv, {[], errors}, "E100", assessment, path)
    {e110, errors} = emit(cv, {[], errors}, "E110", icms || :missing, path ++ [:icms])
    errors = obligation_rules(cv, errors, "E110", icms, obligations, path ++ [:icms])

    {e111, errors} =
      many_at(cv, errors, "E111", adjustments || [], path ++ [:icms, :adjustments])

    {e116, errors} =
      many_at(cv, errors, "E116", obligations || [], path ++ [:icms, :obligations])

    {parent ++ e110 ++ e111 ++ e116, errors}
  end

  defp e100(cv, errors, assessment, path), do: emit(cv, {[], errors}, "E100", assessment, path)

  # -- E200 with its E210 and E220 ------------------------------------------------

  defp group(_cv, errors, nil, _key, _fun, _header), do: {[], errors}

  defp group(cv, errors, list, key, fun, header) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.reduce({[], errors}, fn {item, index}, {lines, errors} ->
      {item_lines, errors} = fun.(cv, errors, item, [key, index], header)
      {lines ++ item_lines, errors}
    end)
  end

  defp group(_cv, errors, _other, key, _fun, _header) do
    code = if key == :st_assessments, do: "E200", else: "E300"
    {[], [%{register: code, field: key, reason: :invalid_list, path: []} | errors]}
  end

  defp e200(cv, errors, st, path, header) when is_map(st) do
    {icms_st, st} = Map.pop(st, :icms_st)
    {adjustments, icms_st} = pop_if_map(icms_st, :adjustments)
    {obligations, icms_st} = pop_if_map(icms_st, :obligations)

    {parent, errors} = emit(cv, {[], errors}, "E200", st, path)
    errors = period_errors(cv, errors, "E200", st, header, path)
    {e210, errors} = emit(cv, {[], errors}, "E210", icms_st || :missing, path ++ [:icms_st])
    errors = obligation_rules(cv, errors, "E210", icms_st, obligations, path ++ [:icms_st])

    {e220, errors} =
      many_at(cv, errors, "E220", adjustments || [], path ++ [:icms_st, :adjustments])

    {e250, errors} =
      many_at(cv, errors, "E250", obligations || [], path ++ [:icms_st, :obligations])

    {parent ++ e210 ++ e220 ++ e250, errors}
  end

  defp e200(cv, errors, st, path, _header), do: emit(cv, {[], errors}, "E200", st, path)

  # -- E300 with its E310 and E316 -------------------------------------------------

  defp e300(cv, errors, difal_assessment, path, header) when is_map(difal_assessment) do
    {difal, difal_assessment} = Map.pop(difal_assessment, :difal)
    {obligations, difal} = pop_if_map(difal, :obligations)

    {parent, errors} = emit(cv, {[], errors}, "E300", difal_assessment, path)
    errors = period_errors(cv, errors, "E300", difal_assessment, header, path)
    {e310, errors} = emit(cv, {[], errors}, "E310", difal || :missing, path ++ [:difal])
    errors = obligation_rules(cv, errors, "E310", difal, obligations, path ++ [:difal])

    {e316, errors} =
      many_at(cv, errors, "E316", obligations || [], path ++ [:difal, :obligations])

    {parent ++ e310 ++ e316, errors}
  end

  defp e300(cv, errors, difal_assessment, path, _header),
    do: emit(cv, {[], errors}, "E300", difal_assessment, path)

  # Pops `key` out of `map` when it is a map; `{nil, map}` for `nil`, and
  # `{nil, other}` for anything else (the register build then reports it).
  defp pop_if_map(map, key) when is_map(map) do
    case Map.pop(map, key) do
      {nil, rest} -> {nil, rest}
      {value, rest} -> {value, rest}
    end
  end

  defp pop_if_map(other, _key), do: {nil, other}

  # The Guia: the obligations (E116, E250, E316) add up to the amounts to pay of
  # their parent, so an amount to pay needs at least one of them. The sum itself
  # is not compared, only whether there is something to pay.
  @amount_due_fields %{
    "E110" => {"E116", ~w(vl_icms_recolher deb_esp)a},
    "E210" => {"E250", ~w(vl_icms_recol_st deb_esp_st)a},
    "E310" => {"E316", ~w(vl_recol_difal deb_esp_difal vl_recol_fcp deb_esp_fcp)a}
  }

  defp obligation_rules(cv, errors, parent_code, parent, obligations, path)
       when is_map(parent) do
    {child_code, fields} = Map.fetch!(@amount_due_fields, parent_code)

    if amount_due?(cv, parent_code, fields, parent) and obligations in [nil, []] do
      [
        %{
          register: parent_code,
          field: :obligations,
          reason: {:required_child, child_code},
          path: path
        }
        | errors
      ]
    else
      errors
    end
  end

  defp obligation_rules(_cv, errors, _parent_code, _parent, _obligations, _path), do: errors

  defp amount_due?(cv, code, fields, values) do
    specs = Layout.fields(cv, code)

    fields
    |> Enum.map(fn name ->
      spec = Enum.find(specs, &(&1.name == name))

      case Field.format(spec, Register.fetch(values, spec), required: false) do
        {:ok, ""} -> Decimal.new(0)
        {:ok, text} -> text |> String.replace(",", ".") |> Decimal.new()
        {:error, _} -> Decimal.new(0)
      end
    end)
    |> Enum.reduce(Decimal.new(0), &Decimal.add/2)
    |> Decimal.gt?(0)
  end

  # E200 and E300 periods must lie inside the period of 0000, and the start may
  # not be after the end. Unreadable dates are left to the register build.
  defp period_errors(cv, errors, code, values, header, path) when is_map(header) do
    with %Date{} = from <- date_of(cv, "0000", header, :dt_ini),
         %Date{} = to <- date_of(cv, "0000", header, :dt_fin) do
      dt_ini = date_of(cv, code, values, :dt_ini)
      dt_fin = date_of(cv, code, values, :dt_fin)
      reason = {:outside_period, %{from: from, to: to}}

      outside =
        for {field, date} <- [dt_ini: dt_ini, dt_fin: dt_fin],
            match?(%Date{}, date),
            Date.compare(date, from) == :lt or Date.compare(date, to) == :gt,
            do: %{register: code, field: field, reason: reason, path: path}

      inverted =
        if match?(%Date{}, dt_ini) and match?(%Date{}, dt_fin) and
             Date.compare(dt_ini, dt_fin) == :gt,
           do: [%{register: code, field: :dt_fin, reason: :before_dt_ini, path: path}],
           else: []

      Enum.reverse(outside ++ inverted, errors)
    else
      _ -> errors
    end
  end

  defp period_errors(_cv, errors, _code, _values, _header, _path), do: errors

  defp date_of(cv, code, values, name) do
    spec = Enum.find(Layout.fields(cv, code), &(&1.name == name))

    with {:ok, <<_::binary-size(8)>> = text} <-
           Field.format(spec, Register.fetch(values, spec), required: false),
         {:ok, date} <- parse_date(text) do
      date
    else
      _ -> nil
    end
  end

  # -- assembly --------------------------------------------------------------------

  # Turns the content blocks into the final list of lines: openers, closers and
  # Bloco 9 are computed here from what the caller supplied.
  defp assemble(cv, blocks) do
    body =
      Enum.flat_map(blocks, fn {block, ind_mov, pre, content} ->
        opener =
          line!(cv, "#{block}001", %{
            opener_field(cv, "#{block}001") => Integer.to_string(ind_mov)
          })

        total = length(pre) + 1 + length(content) + 1
        closer = line!(cv, "#{block}990", %{Map.fetch!(@closer_fields, block) => total})
        pre ++ [opener] ++ content ++ [closer]
      end)

    Enum.map(body, &elem(&1, 1)) ++ block_9(cv, body)
  end

  # The Guia names the field of B001 IND_DAD, the others IND_MOV.
  defp opener_field(cv, code), do: cv |> Layout.fields(code) |> hd() |> Map.fetch!(:name)

  defp block_9(cv, body) do
    codes = Enum.map(body, &elem(&1, 0))
    distinct = Enum.uniq(codes ++ ["9001", "9900", "9990", "9999"])
    counts = Enum.frequencies(codes)

    totals =
      Map.merge(counts, %{"9001" => 1, "9900" => length(distinct), "9990" => 1, "9999" => 1})

    lines_9 =
      [line!(cv, "9001", %{ind_mov: "0"})] ++
        for(
          code <- distinct,
          do: line!(cv, "9900", %{reg_blc: code, qtd_reg_blc: Map.fetch!(totals, code)})
        )

    block_9_total = length(lines_9) + 2
    file_total = length(body) + block_9_total

    all =
      lines_9 ++
        [
          line!(cv, "9990", %{qtd_lin_9: block_9_total}),
          line!(cv, "9999", %{qtd_lin: file_total})
        ]

    Enum.map(all, &elem(&1, 1))
  end

  defp line!(cv, code, values) do
    {:ok, line} = Register.build(cv, code, values)
    {code, line}
  end
end
