# BenPaoBaMingWangXing/moonmt

Author: BenPaoBaMingWangXing

SWIFT MT (ISO 15022 FIN) parser, validator and MT->ISO 20022 mapping analysis helper, written in pure MoonBit.

> Status: **v0.2.0**. 37 tests pass with `moon test -d`; `moon check -d` is clean.
> What is implemented: FIN block/field parsing and lossless round-trip, SWIFT format
> expressions, MT103 validation, MT940/MT950 statement parsing and balance
> reconciliation, and read-only MT->MX candidate mapping tables.
> What is not implemented: external differential testing against another engine,
> multi-page statement aggregation, and production MX generation (see Limits).

## What it does

### 1. FIN blocks, fields and formats

- `parse : String -> Result[FinMessage, MtError]` - blocks `{1:}`..`{5:}` (nested
  braces in block 5 supported), duplicate/unknown block checks; `serialize`
  round-trips LF and CRLF input byte-for-byte.
- `FinMessage::fields` / `parse_fields` - `:TAG:value` fields, continuation
  lines, colons inside values.
- `validate_format(value, spec)` - SWIFT field-format expressions: `n a c d x`,
  `N!k` exact, `Nk` up-to, `[...]` optional group, `N*35x` multi-line narrative.

### 2. MT103 validation

`validate_mt103(msg)` / `validate_text(text)` check block 1 length (25), block 2
message type (103), required fields and repeat limits, unknown fields, formats,
MT103 sequence order, 32A/33B/71F date/currency/amount and 71A charge codes.
Issue codes: `PARSE`, `BASIC_HEADER_LENGTH`, `MSG_TYPE_MISMATCH`,
`MISSING_REQUIRED`, `TOO_MANY`, `UNKNOWN_FIELD`, `OUT_OF_ORDER`, `FORMAT`,
`INVALID_DATE`, `INVALID_CURRENCY`, `INVALID_AMOUNT`, `INVALID_CHARGES_CODE`.

Field table (`mt103_specs`, 17 tags): `20 21 23B 32A 33B 50K 52A 53A 54A 56A 57A
59 70 71A 71F 72 77B`.

### 3. MT940 / MT950 statements and balance reconciliation

- `parse_statement_line` parses `:61:` lines:
  `6!n [4!n] (C|D|RC|RD) [1!a funds code] 15d 1!a3!c 16x [34x]`, with reversal
  marks `RC`/`RD` flipping the sign of the movement.
- `parse_balance_value` parses `60F/60M/62F/62M/64/65` balances (`1!a6!n3!a15d`).
- `reconcile_statement(msg)` computes `opening + sum(:61:) - closing` using
  exact Int64 arithmetic scaled by 10000 (four decimal places) and returns a
  `StatementReport` (`balanced`, signed amounts, entry count, difference).
- `validate_statement(msg)` / `validate_mt940` / `validate_mt950` /
  `validate_statement_text(text)` add statement checks: required/duplicate
  fields, formats, order (`20 21 25 28C` header, opening `60F/60M`, `61`/`86`
  entries, closing `62F/62M`, `64` then `65`), `28C` format, balance semantics,
  currency consistency and `STATEMENT_NOT_BALANCED`. `86` is rejected on MT950.

### 4. MT->ISO 20022 candidate mapping matrix (analysis only)

- `mt103_to_pacs008_mapping()` - 19 rows over the 17 MT103 tags (32A contributes
  three rows: date, amount, currency attribute).
- `mt940_to_camt053_mapping()` - 12 rows over statement fields.
- Each row has `message`, `mt_tag`, `mx_path`, `quality` (`direct` / `transform`
  / `needs_review`), `note`. Helpers: `mapping_for`, `mapping_for_tags`,
  `unmapped_tags`, `summarize_mapping`.
- **These are candidate analysis rows, not a normative CBPR+ transformation.**
  Verify against official SWIFT CBPR+ / ISO 20022 MDR documentation before using
  them for anything beyond migration gap reporting.

## Quick example

```moonbit
let msg =
  "{1:F01BANKCNBJAXXX0000000000}{2:I103BANKDEFFAXXXN}{4:\n" +
  ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n" +
  ":59:/1\nACME\n:71A:SHA\n-}"
match @moonmt.validate_text(msg) {
  Ok(issues) => println(issues.length())   // 0 when clean
  Err(e) => println(e.message())
}
```

## Limits (explicit)

- Only the 17 MT103 tags above are modelled; other tags report `UNKNOWN_FIELD`.
- Amounts are structurally checked; ISO 4217 code lists and currency-specific
  decimal places are not enforced. Block 1/2 headers are only shallow-checked.
- `:61:` reference text is split after 16 characters into customer/bank
  reference; this accepts common `REF//BANKREF` lines but is a heuristic, not
  full SWIFT validation of the reference sub-fields.
- MT940/MT950 reconciliation is per message: it does not merge a multi-page
  statement split across several messages (`60M` continuation chains).
- The MT->MX matrix is a candidate mapping aid, not a conformant converter.
- No external differential test corpus is bundled; all fixtures are synthetic.
- API is not frozen.

## Build and test

```bash
moon check -d
moon test -d
```

## License

Apache-2.0 (see `LICENSE` and `NOTICE`). SWIFT, ISO 15022, ISO 8583 and ISO
20022 are trademarks or standards of their respective owners; this project is
independent and not endorsed by SWIFT. Tests use synthetic messages only.
