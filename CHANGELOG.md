# Changelog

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
