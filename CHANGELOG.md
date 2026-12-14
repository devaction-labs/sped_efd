# Changelog

## Unreleased

### Added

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

## 0.1.0

### Added

- `SpedEfd.build/2`: SPED Fiscal (EFD ICMS/IPI) file as ISO-8859-1 bytes (or UTF-8 text) with CRLF line endings.
- Layouts as data selected by the `COD_VER` of `0000` and validated against `DT_FIN`: 018 (2024) and 019 (2025) from
  `priv/layouts/efd_icms_ipi_018.json` (Guia Prático 3.1.8), 020 (2026) from `priv/layouts/efd_icms_ipi_020.json`
  (Guia Prático 3.2.4: alphanumeric CNPJ and chave). 021 (2027) is not supported yet. Registers covered:
  registers 0000, 0001, 0005, 0100, 0150, 0190, 0200, 0990, C001, C100, C170, C190, C990, E001, E100, E110, E990,
  1001, 1010, 1990, 9001, 9900, 9990, 9999 and the openers/closers of blocks B, D, G, H and K.
- `SpedEfd.Field`, `SpedEfd.Register`, `SpedEfd.File`, `SpedEfd.Layout`.
- Block openers/closers and Bloco 9 totals generated from the content registers.
