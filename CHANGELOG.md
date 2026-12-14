# Changelog

## 0.1.1 - 2026-12-14

### Fixed

- `C100` of an NFC-e (`COD_MOD` 65) no longer requires `COD_PART` for `COD_SIT` 00 and 01. Guia Prático 3.1.8 and 3.2.4
  (`C100` field 04 and exception 9, identical in both): for an NFC-e `COD_PART` is not filled, and neither are
  `VL_BC_ICMS_ST`, `VL_ICMS_ST`, `VL_IPI`, `VL_PIS`, `VL_COFINS`, `VL_PIS_ST` and `VL_COFINS_ST`. They are now rejected
  when present (`{:not_allowed_when, {:cod_mod, "65"}}`, a zero counts as filled). `C170` is not rejected (the Guia says
  only "via de regra" `C100` and `C190`).

### Added

- Layout files: `required_when` may be a list of conditions that must all hold, and a condition may be `not_values`
  (the existing `{"field", "values"}` entries work unchanged); new `forbidden_when`. `SpedEfd.Layout.FieldSpec`
  carries both as lists of `{field, :in | :not_in, values}`.
- `E111` (ajuste/benefício/incentivo da apuração do ICMS próprio, optional list `:adjustments` inside the `E110` map),
  `E116` (obrigações do ICMS recolhido ou a recolher, list `:obligations` inside the `E110` map) and `E250` (the same
  for ICMS-ST, list `:obligations` inside the `E210` map) in layouts 018/019 (Guia 3.1.8) and 020 (Guia 3.2.4).
  `E111` has 3 fields (`IND_BENEFICIO` is 2027 and left out), `E116` and `E250` 9 fields each; identical in both Guias.
  `E116` is required when `VL_ICMS_RECOLHER + DEB_ESP` of the `E110` is greater than zero, `E250` when
  `VL_ICMS_RECOL_ST + DEB_ESP_ST` of the `E210` is greater than zero (`{:required_child, "E116" | "E250"}`).
  Order in Bloco E: `E100`, `E110`, `E111`..., `E116`..., `E200`, `E210`, `E220`..., `E250`..., `E300`, `E310`, `E316`...
  The sums of the `VL_OR` are not compared with the parent. `E112` and `E113` are not covered.
- Golden fixture extended with an `E111`, an `E116` and an `E250`.

## 0.1.0 - 2026-12-14

First release.

### Added

- `SpedEfd.build/2`: SPED Fiscal (EFD ICMS/IPI) file as ISO-8859-1 bytes (or UTF-8 text) with CRLF line endings.
- Layouts as data selected by the `COD_VER` of `0000` and validated against `DT_FIN`: 018 (2024) and 019 (2025) from
  `priv/layouts/efd_icms_ipi_018.json` (Guia Prático 3.1.8), 020 (2026) from `priv/layouts/efd_icms_ipi_020.json`
  (Guia Prático 3.2.4: alphanumeric CNPJ and chave). 021 (2027) is not supported yet.
- Registers covered: Bloco 0 (`0000`, `0005`, `0100`, `0150`, `0190`, `0200`), Bloco C (`C100`, `C101`, `C170`, `C190`),
  Bloco D (`D100`, `D101`, `D190`), Bloco E (`E100`, `E110`, `E200`, `E210`, `E220`, `E300`, `E310`, `E316`), Bloco H
  (`H005`, `H010`, `H020`, `H030`), Bloco 1 (`1010`), all the `X001`/`X990` openers and closers (B, G and K only
  empty) and Bloco 9 (`9001`, `9900`, `9990`, `9999`).
- `SpedEfd.Field`, `SpedEfd.Register`, `SpedEfd.File`, `SpedEfd.Layout`.
- Block openers/closers and Bloco 9 totals generated from the content registers.

- `C101` (DIFAL/FCP of an NF-e sold to a consumer who is not an ICMS taxpayer in another UF, EC 87/15) in layouts
  018/019 (Guia Prático 3.1.8) and 020 (Guia 3.2.4): `VL_FCP_UF_DEST`, `VL_ICMS_UF_DEST` and `VL_ICMS_UF_REM`, all
  mandatory with 2 decimals. Optional 1:1 child of `C100`, input key `:difal` (as `D101` under `D100`); lines come out as
  `C100`, `C101`, `C170`..., `C190`.... Not allowed for `COD_SIT` `02` to `05`. The Guia text and table are identical in
  3.1.8 and 3.2.4. The interstate and non-taxpayer conditions are not checked.

- Bloco H (inventory): registers `H005`, `H010`, `H020` and `H030` in layouts 018/019 (Guia Prático 3.1.8) and 020 (Guia
  3.2.4). Document key `:inventories` (each `H005` with `:items` = `H010`, which take `:icms` = `H020` and `:st_info` =
  `H030`, both 1:1). `H010` `QTD` has 3 decimals and `VL_UNIT` 6. Block H `IND_MOV` is `0` when it has content; Bloco 9
  counts include the new registers. Encoded: `DT_INV` not after the `DT_FIN` of `0000` and the two month limit of
  `MOT_INV` `01`; `H010` required when `VL_INV` > 0 and not allowed when it is zero; `VL_INV` equal to the sum of
  `VL_ITEM`; `H020` required for `MOT_INV` `03` to `05`; `H030` required for `06` and not allowed for the other motives;
  `COD_PART` required when `IND_PROP` is `1` or `2`. Same structure in 3.1.8 and 3.2.4. `COD_ITEM`, `UNID` and `COD_PART`
  are not looked up in block 0.

- Bloco D for CT-e (model 57) and CT-e OS (67): registers `D100`, `D101` (DIFAL/FCP of the transport service) and
  `D190` in layouts 018/019 (Guia Prático 3.1.8) and 020 (Guia 3.2.4). Document key `:transport_documents`, each
  `D100` with `:difal` (`D101`, optional) and `:analytics` (`D190`). `COD_SIT` exceptions encoded as for `C100`;
  `CHV_CTE` and `CHV_CTE_REF` are alphanumeric-capable in 020. Block D `IND_MOV` is `0` when it has content; Bloco 9
  counts include the new registers. `D500`/`D590`, `D700`/`D750` and the other D registers are not covered.

- ICMS-ST and DIFAL/FCP apuração in Bloco E: `E200`, `E210`, `E220` and `E300`, `E310`, `E316` in layouts 018/019 (Guia
  Prático 3.1.8) and 020 (Guia 3.2.4). Document keys `:st_assessments` (each `E200` with `:icms_st` = `E210`, which has
  an optional `:adjustments` list of `E220`) and `:difal_assessments` (each `E300` with `:difal` = `E310`, which has
  `:obligations`, a list of `E316`). Order in the block: `E100` group, `E200` group, `E300` group. Encoded: `E210`/`E310`
  required under their parent; `E316` required when the `E310` has an amount due; `E200`/`E300` dates inside the period of
  `0000`. Same structure in 3.1.8 and 3.2.4 (`E220` `IND_BENEFICIO` starts in 2027). Amounts are not cross-checked.
  `E230`..`E250` and `E311`..`E313` are not covered.
