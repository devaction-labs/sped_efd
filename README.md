# sped_efd

Elixir library that generates the **SPED Fiscal (EFD ICMS/IPI)** text file.

A pure library: no database, no Phoenix, no network. It formats what it receives. It does **not** calculate taxes:
the `E110` values, the `C190` totals and everything else come from the caller, and are not cross-checked.

## Installation

```elixir
def deps do
  [
    {:sped_efd, "~> 0.1.1"}
  ]
end
```

Requires Elixir 1.20 or later. The only runtime dependency is `decimal`.

## Supported registers

| Block | Registers | Input key in the document |
|---|---|---|
| 0 | `0000`, `0005`, `0100`, `0150`, `0190`, `0200` | `:header`, `:company`, `:accountant`, `:participants`, `:units`, `:items` |
| C | `C100` > `C101`, `C170`, `C190` | `:documents` (each with `:difal`, `:items`, `:analytics`) |
| D | `D100` > `D101`, `D190` | `:transport_documents` (each with `:difal`, `:analytics`) |
| E | `E100` > `E110` > `E111`, `E116`; `E200` > `E210` > `E220`, `E250`; `E300` > `E310` > `E316` | `:assessments`, `:st_assessments`, `:difal_assessments` |
| H | `H005` > `H010` > `H020`, `H030` | `:inventories` |
| 1 | `1010` | `:indicators` |
| 9 | `9001`, `9900`, `9990`, `9999`, generated | none |
| B, G, K | opener and closer only (always `IND_MOV = 1`), generated | none |

Every `X001` and `X990` is generated. Layout versions: `COD_VER` `018`, `019` and `020` (see the table below).

## Layout versions

The layout is picked from the `COD_VER` of register `0000` and must be the one valid on its `DT_FIN` (the period of
the file, not the transmission date). There is no default: a `COD_VER` that does not match the period is an error
(`{:cod_ver_period_mismatch, %{cod_ver:, dt_fin:, expected:}}`), and so is an unsupported one
(`{:unsupported_cod_ver, cod_ver}`).

| COD_VER | Period | Layout file | Guia Prático | Source of the dates |
|---|---|---|---|---|
| `018` | 2024 | `efd_icms_ipi_018.json` | 3.1.8 (31/10/2024) | `sped-efd` `vigencias.json`: 018 = layout 1.17, from 01/01/2024 |
| `019` | 2025 | `efd_icms_ipi_018.json` (same data) | 3.1.8 | **Inferred**: one layout per year since 002, 018 starts 2024, 020 starts 2026. No source file states it. Phase 1 registers are identical to 018 (the 2025 changes of the Guia touch only D700/D750) |
| `020` | 2026 | `efd_icms_ipi_020.json` | 3.2.4 (30/07/2026) | NT 2025.001, Ato COTEPE/ICMS 79/2025 |

**`COD_VER` 021 (2027, NT 2026.001) is not supported** and `DT_FIN` in 2027 is rejected, until its Guia Prático is
published. Versions up to 017 are not supported either. The Guia Prático has no table of versions (that is item 3.1.1
of the Nota Técnica), so the dates above are the library's own table, in `SpedEfd.Layout`.

Field names and order come from [nfephp-org/sped-efd](https://github.com/nfephp-org/sped-efd) (layout 018). Types,
sizes, decimals, fixed-size flags, mandatory flags, hierarchy level and occurrence come from the Guia Prático, because the
source does not carry sizes and its mandatory flags are unreliable (for `C100` nearly all of them are `false`). Each
file records its provenance; `SpedEfd.layout_version/1` returns it.

Guia 3.1.8 against 3.2.4 for the phase 1 registers: no change in fields, order, size, decimals, mandatory flags or the
`C100` exceptions 1 to 4, except that from the 2026 layout the type of `CNPJ` (`0000`, `0100`, `0150`) and of
`CHV_NFE` (`C100`) is `C`, not `N`, because the CNPJ becomes alphanumeric. Layout 020 reflects that: those fields are
accepted as 14 (`CNPJ`) and 44 (`CHV_NFE`) character texts. `COD_SIT` 09 and 10 and `C100` exception 12 start in 2027
and are not in any supported layout.

Same comparison for `D100`, `D101` and `D190` (Bloco D, CT-e): no change in fields, order, size, decimals, mandatory
flags or exceptions, except that the type of `CHV_CTE` and `CHV_CTE_REF` (`D100`) is `C`, not `N`, from the 2026
layout (accepted as 44 character texts there; digits only in 018/019). The Guia 3.2.4 text of `COD_MUN_DEST` adds that
`9999998` (simplified CT-e) cannot be used from 2027; the library does not check it. `D190` is identical.

## Usage

```elixir
document = %{
  header: %{
    cod_ver: "020", cod_fin: 0, dt_ini: ~D[2026-01-01], dt_fin: ~D[2026-01-31],
    nome: "ACME COMERCIO LTDA", cnpj: "11222333000181", uf: "SP", ie: "110042490114",
    cod_mun: 3_550_308, ind_perfil: "B", ind_ativ: 1
  },
  company: %{fantasia: "ACME", cep: "01310100", end: "Avenida Paulista", bairro: "Bela Vista"},
  participants: [%{cod_part: "CLI001", nome: "CLIENTE RJ", cod_pais: 1058, cod_mun: 3_304_557, end: "Rua A"}],
  units: [%{unid: "UN", descr: "Unidade"}],
  items: [%{cod_item: "P1", descr_item: "Parafuso", unid_inv: "UN", tipo_item: "00"}],
  documents: [
    %{
      ind_oper: "1", ind_emit: "0", cod_part: "CLI001", cod_mod: "55", cod_sit: "00", ser: "1",
      num_doc: 1235, chv_nfe: "35260111222333000181550010000012351000012355",
      dt_doc: ~D[2026-01-18], vl_doc: Decimal.new("200.00"), ind_pgto: "0", ind_frt: "9",
      vl_bc_icms: Decimal.new("200.00"), vl_icms: Decimal.new("24.00"),
      difal: %{vl_fcp_uf_dest: Decimal.new("4.00"), vl_icms_uf_dest: Decimal.new("16.00"), vl_icms_uf_rem: 0},
      analytics: [
        %{cst_icms: "000", cfop: "6108", aliq_icms: 12, vl_opr: 200, vl_bc_icms: 200, vl_icms: 24,
          vl_bc_icms_st: 0, vl_icms_st: 0, vl_red_bc: 0, vl_ipi: 0}
      ]
    }
  ],
  indicators: %{
    ind_exp: "N", ind_ccrf: "N", ind_comb: "N", ind_usina: "N", ind_va: "N", ind_ee: "N", ind_cart: "N",
    ind_form: "N", ind_aer: "N", ind_giaf1: "N", ind_giaf3: "N", ind_giaf4: "N", ind_rest_ressarc_compl_icms: "N"
  }
}

{:ok, bytes} = SpedEfd.build(document)                        # ISO-8859-1, CRLF, ready for File.write!/2
{:ok, text} = SpedEfd.build(document, encoding: :utf8)        # the same text as UTF-8 (for tests, logs)
{:error, errors} = SpedEfd.build(put_in(document, [:header, :cod_ver], "999"))
# [%{register: "0000", field: :cod_ver, reason: {:unsupported_cod_ver, "999"}, path: [:header]}]
```

`errors` is a list of `%{register:, field:, reason:, path:}` maps, one per problem, with `path` pointing into the
document (for example `[:documents, 0, :items, 0]`). The library validates everything it can and returns all errors
at once, never a partial file. The map keys are the lower case field names of the layout (`SpedEfd.Layout.fields/2`);
a document with `COD_SIT` `02` to `05` takes only the short list of fields. Beyond the registers shown here, the
document keys `:st_assessments`, `:difal_assessments`, `:inventories`, `:transport_documents` and `:assessments` are
documented in `SpedEfd.File`.

`test/sped_efd/file_test.exs` builds a complete file and compares it to the hand-written
`test/fixtures/efd_golden.txt`.

### What the caller supplies, what the library generates

The caller gives content registers only: `0000`, `0005`, `0100`, `0150`, `0190`, `0200`, `C100` (with its `C101` as `:difal`, `C170` and
`C190` nested under it), `D100` (CT-e 57 and CT-e OS 67, with its `D101` as `:difal` and `D190` as `:analytics`
nested under it, key `:transport_documents`), `E100` (with its `E110`, and the `E111`/`E116` of the `E110`), `E200` (with its `E210`, and the `E220`/`E250` of the `E210`), `E300` (with its `E310` and `E316`), `H005` (with its `H010`, and their `H020`/`H030`, key `:inventories`) and `1010`. The library generates every `X001` and `X990`, and Bloco
9 (`9001`, one `9900` per register type including `9001`, `9900`, `9990` and `9999`, `9990`, `9999`).

Block order is `0, B, C, D, E, G, H, K, 1, 9`. Block 0 and block 1 are always `IND_MOV = 0`; C, D, E and H are `0` only
when they have content. B, G and K are always emitted empty (`IND_MOV = 1`). The Guia asks every taxpayer outside the
Distrito Federal for just `B001` and `B990`; Bloco B content (ISS, DF only) is out of scope. Counts follow the Guia:
`0990` includes `0000`; `9990` includes `9999`.

### Value formatting (`SpedEfd.Field`)

- `|` at the start and end of every line; empty optional fields are nothing between pipes.
- Decimals with a comma and the exact number of decimals of the field (`1234,50`), no thousands separator, no sign.
  `Decimal`, integers and numeric strings are accepted, floats never. More decimals than the field allows is an error:
  nothing is rounded.
- Dates are `ddmmyyyy` (`Date` or an eight digit string).
- Integer fields of fixed size are zero-padded when given as integers (`cod_sit: 0` is `00`); strings are kept as they
  are, so `"020"` and `"0001"` survive.
- Text: `|` and control characters (tabs and line breaks too) become spaces, ends are trimmed, 255 characters by default.
- Encoding is ISO-8859-1. Latin-1 characters pass; typographic dashes, quotes and the ellipsis become ASCII; letters
  with other marks lose the mark (`ō` is `o`); anything else (`€`, CJK, emoji) is rejected with
  `{:unsupported_char, codepoint}`.

### What it does not do

- **No tax calculation.** `ICMS`, `ICMS-ST`, `DIFAL`, `FCP`, the `C190` totals, the `E110`/`E210`/`E310` balances: all of
  it comes from the caller and is formatted as given.
- **No cross-register lookups.** Whether the `COD_PART` of a `C100` exists in `0150`, the `COD_ITEM` of a `C170` in
  `0200`, a `UNID` in `0190`, or whether `E110` agrees with the `C190`, is not checked. The only sum the library makes
  is the `H005` `VL_INV` against its `H010` (the Guia states the equality).
- **No signing, no transmission, no PVA.** The output is the text file; validate and transmit it with the
  Receita/SEFAZ validator (PVA) and your own digital certificate.
- **No guessing.** There is no default `COD_VER`, nothing is rounded (more decimals than the field allows is an error)
  and an unsupported character is an error, not a substitution (apart from the typographic ones listed below).

### C100 rules

From the exceptions in the Guia: a document with `COD_SIT` 02, 03, 04 or 05 takes no children and only the short list of
fields; 00 and 01 require `COD_PART`, `DT_DOC`, `VL_DOC`, `IND_PGTO` and `IND_FRT` and at least one `C190`; 06, 07 and
08 require `COD_PART` and `DT_DOC` and a `C190`. `C170` is optional. **NFC-e (`COD_MOD` 65, Guia exception 9 and field
04)**: `COD_PART` is not required and is rejected when filled, and so are `VL_BC_ICMS_ST`, `VL_ICMS_ST`, `VL_IPI`, `VL_PIS`,
`VL_COFINS`, `VL_PIS_ST` and `VL_COFINS_ST` (error `{:not_allowed_when, {:cod_mod, "65"}}`; a zero counts as filled).
The text is identical in Guia 3.1.8 and 3.2.4. `C170` is not rejected for an NFC-e (the Guia says "via de regra" only
`C100` and `C190`); `C195`/`C197` are not covered. `C101`
(`:difal`, a single map: `VL_FCP_UF_DEST`, `VL_ICMS_UF_DEST`, `VL_ICMS_UF_REM`, all mandatory) is optional and, like
the other children, not allowed for `COD_SIT` 02 to 05; the Guia conditions (NF-e 55, interstate sale to a consumer who is
not an ICMS taxpayer) are not checked. Lines come out as `C100`, `C101`, `C170`..., `C190`...; `C101` is identical in
Guia 3.1.8 and 3.2.4.

### D100 rules

Same exceptions as `C100`: `COD_SIT` 02, 03, 04 and 05 take no children (`D190` or `D101`) and only the short list of
fields (`IND_OPER`, `IND_EMIT`, `COD_MOD`, `COD_SIT`, `SER`, `NUM_DOC`, plus `CHV_CTE` except for 05; `SUB` is
optional in the layout); 00 and 01 also require `COD_PART`, `DT_DOC`, `VL_DOC`, `IND_FRT`, `VL_SERV` and
`COD_MUN_ORIG`, and at least one `D190`; 06, 07 and 08 require `COD_PART`, `DT_DOC`, `CHV_CTE` and a `D190`. `D101` is
optional (the interstate condition of the Guia is not checked). The `COD_PART` of a `D100` is not looked up in `0150`.
`D110`, `D120`, `D130`..`D197` (other than `D190`), `D500` and `D700` are not covered.

### Bloco E groups

Bloco E carries the `E100` group (`E100`, `E110`, `E111`..., `E116`...), then the `E200` group (ICMS-ST apuração, one per
UF where ST applies, key `:st_assessments`; `E200`, `E210`, `E220`..., `E250`...), then the `E300` group (FCP and DIFAL apuração, EC 87/15, one per UF, key `:difal_assessments`).
`E110` (`:icms`), `E210` (`:icms_st`) and `E310` (`:difal`) are required under their parent. `E111` (`:adjustments`,
inside the `E110` map) and `E220` (`:adjustments`, inside the `E210` map) are optional. `E116` (`:obligations`, inside
the `E110` map) is required when `VL_ICMS_RECOLHER + DEB_ESP` is greater than zero, `E250` (`:obligations`, inside the
`E210` map) when `VL_ICMS_RECOL_ST + DEB_ESP_ST` is greater than zero, and `E316` (`:obligations`, inside the `E310`
map) when `VL_RECOL_DIFAL + DEB_ESP_DIFAL + VL_RECOL_FCP + DEB_ESP_FCP` is greater than zero (the Guia says the
`VL_OR` of each add up to those amounts). The `E310` is the form valid from 2017 (22 fields, `IND_MOV_FCP_DIFAL`).
The dates of `E200`/`E300` must lie inside the period of `0000` and `DT_INI` may not be after `DT_FIN`.

The caller supplies the totals: `E210` is not cross-checked against `C190`/`E220`, `E310` is not cross-checked against
`C101`/`D101`/`E311`, and the sum of the `E116`/`E250`/`E316` is not compared with the `E110`/`E210`/`E310`. Not covered either: the contiguity of the
periods of a UF, the presence of the `E200`/`E300` when documents call for it, `E112`, `E113`, `E230`, `E240`, `E311`, `E312`
and `E313`.

Guia 3.1.8 against 3.2.4 for `E111`, `E116`, `E200`, `E210`, `E220`, `E250`, `E300`, `E310` and `E316`: same fields, order,
size, decimals and mandatory flags. The only structural change is `IND_BENEFICIO` in `E111` and `E220` (field 05,
mandatory), which the Guia 3.2.4 lists under the changes of the **2027** layout, so it is in neither 018/019 nor 020.
`E111` has `COD_AJ_APUR`, `DESCR_COMPL_AJ` and `VL_AJ_APUR`; `E116` and `E250` have the nine fields of `E316`. The rest is prose (`COD_SIT` 10 in the validations of
`E210` and `E310`).

### Bloco H (inventory)

`H005` (`:inventories`) carries its `H010` in `:items`; each `H010` may carry `:icms` (`H020`) and `:st_info` (`H030`),
both 1:1. `QTD` has 3 decimals and `VL_UNIT` 6 (`H030` values have 6); `COD_PART` is required when `IND_PROP` is `1` or
`2`. Encoded: `DT_INV` not after the `DT_FIN` of `0000`; a `MOT_INV` `01` inventory not presented after the second month
after `DT_INV`; `H010` required when `VL_INV` > 0 and not allowed when it is 0; `VL_INV` equal to the sum of the `VL_ITEM`
(the one place the library adds, because the Guia states the equality); `H020` required on every `H010` when `MOT_INV`
is `03`, `04` or `05` (optional for `02`, which the Guia limits to the items whose taxation changed); `H030` required
when `MOT_INV` is `06` and not allowed otherwise.
Not covered: that `COD_ITEM`, `UNID` and `COD_PART` exist in `0200`/`0190`/`0150`, the `H005` `06` that the Guia asks
when `C180`/`C181`/`C185`/`C186`/`C330`/`C380`/`C430`/`C480`/`C815`/`C870` exist (those registers are not covered), the
February `H005` (`01`, 31/12) warning of the PVA, `COD_CTA` (mandatory only for profiles A and B), and that `H020` is
absent for `MOT_INV` `01` and `06`.

Guia 3.1.8 against 3.2.4 for `H005`, `H010`, `H020` and `H030`: the text and the tables are identical (fields, order,
size, decimals, mandatory flags), nothing in Bloco H is marked 2027. Both Guias carry an internal inconsistency: the
summary table of the registers gives `H020` as `1:N` (`1.N` in another table), while the register itself says `1:1`;
the library follows the register (one `H020` per `H010`).

## Not in this version

Blocks G and K content, D content other than `D100`/`D101`/`D190`, B content, other E registers (`E112`, `E113`, `E230`, `E240`, `E311`..`E313`, `E500`...), `0002`, `0015`, `0175`, `0205` and the other
child registers of block 0, C registers other than `C100`/`C101`/`C170`/`C190`, EFD-Contribuições, referential checks between
registers (does the `COD_PART` of a `C100` exist in `0150`?), tax calculation, signing and transmission.

## Development

```
mix precommit   # compile --warnings-as-errors, format check, credo --strict, test
```

License: Apache-2.0.
