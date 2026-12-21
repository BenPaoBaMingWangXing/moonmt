# BenPaoBaMingWangXing/moonmt

Author: BenPaoBaMingWangXing

SWIFT MT (ISO 15022 FIN) parser, validator, statement reconciliation and MT->ISO 20022 mapping analysis helper, written in pure MoonBit.

> Status: **v0.3.1**. 47 tests pass with `moon test -d`; `moon check -d` is clean;
> `moon run cmd/main` runs the example.
> What is implemented: FIN block/field parsing and lossless round-trip, SWIFT format
> expressions, MT103 validation, MT940/MT950 statement parsing and single / multi-page
> balance reconciliation, read-only MT->MX candidate mapping tables, and an external
> corpus check against three fixtures from Prowide Core (Apache-2.0).
> What is not implemented: execution-level differential testing against another
> parser, and production MX generation (see Limits).

## What it does

### 1. FIN blocks, fields and formats

- `parse : String -> Result[FinMessage, MtError]` - blocks `{1:}`..`{5:}` (nested
  braces in block 5 supported) plus non-standard single-letter user blocks such
  as `{S:...}` kept verbatim; duplicate/unknown block checks. `serialize`
  reproduces the `{id:text}` blocks in order with each block's text byte-for-byte
  (LF and CRLF line endings inside blocks are preserved). Whitespace between
  blocks is accepted by `parse` but is not part of the parsed value and is not
  reproduced by `serialize`.
- `FinMessage::fields` / `parse_fields` - `:TAG:value` fields, continuation
  lines (blank narrative lines are kept as empty continuation lines), colons
  inside values.
- `validate_format(value, spec)` - SWIFT field-format expressions: `n a c d x`,
  `N!k` exact, `Nk` up-to, `[...]` optional group, `N*35x` multi-line narrative.

### 2. MT103 validation

`validate_mt103(msg)` / `validate_text(text)` check block 1 length (25), block 2
message type (103), required fields and repeat limits, unknown fields, formats,
MT103 sequence order, 32A/33B/71F date/currency/amount and 71A charge codes.
The ordering customer is required: when none of `50A`/`50F`/`50K` is present a
`MISSING_REQUIRED` issue with tag `50a` is reported (only `50K` has a field
spec; `50A`/`50F` are reported as `UNKNOWN_FIELD`).
Issue codes: `PARSE`, `BASIC_HEADER_LENGTH`, `MSG_TYPE_MISMATCH`,
`MISSING_REQUIRED`, `TOO_MANY`, `UNKNOWN_FIELD`, `OUT_OF_ORDER`, `FORMAT`,
`INVALID_DATE`, `INVALID_CURRENCY`, `INVALID_AMOUNT`, `INVALID_CHARGES_CODE`.

Field table (`mt103_specs`, 17 tags): `20 21 23B 32A 33B 50K 52A 53A 54A 56A 57A
59 70 71A 71F 72 77B`.

`52A`/`53A`/`54A`/`56A`/`57A` use the option-A layout `[/34x\n]4!a2!a2!c[3!c]`:
an optional party identifier line (`/` + up to 34 X-chars, e.g. `/C/12345678`)
before the BIC line. Options B/C/D of these fields are not modelled and are
reported as `UNKNOWN_FIELD`.

### 3. MT940 / MT950 statements and balance reconciliation

- `parse_statement_line` follows the component layout of Prowide Core
  `Field61` (SRU2025): `6!n [4!n] (C|D|RC|RD|EC|ED) [1!a funds code] 15d 1!a3!c
  [16x][//16x] [CRLF 34x]`. Value date + optional entry date are the leading
  numeric prefix; `RC`/`ED`/`EC`/`RD` are two-character marks, the remaining
  letters before the amount are the optional funds code; references split on
  the first `//` into customer reference (`16x`) and account-servicing
  institution reference (`16x`, per the public MT940/MT950 field table); a
  second physical line is the optional `34x`
  supplementary details. `RC`/`ED` subtract, `RD`/`EC` add.
- `parse_balance_value` parses `60F/60M/62F/62M/64/65` balances (`1!a6!n3!a15d`);
  amounts may end with a comma (`0,`) for zero fractional digits.
- `reconcile_statement(msg)` computes `opening + sum(:61:) - closing` using
  exact Int64 arithmetic scaled by 10000 (four decimal places) and returns a
  `StatementReport` (`balanced`, signed amounts, entry count, difference).
- `reconcile_statement_chain(msgs)` / `reconcile_statement_chain_texts(texts)`
  reconcile multi-page statements: page 1 opens with `60F`, middle pages close
  with `62M`, later pages open with `60M`, the last closes with `62F`; checks
  every `60M` against the previous `62M` (`links_ok`) and totals
  `first opening + all movements == last closing` (`balanced`). Wrong
  continuation tags return `Err(InvalidStatementChain(..))`.
- `validate_statement(msg)` / `validate_mt940` / `validate_mt950` /
  `validate_statement_text(text)` add statement checks: required/duplicate
  fields, formats, order (`20 21 25|25P 28C` header, opening `60F/60M`, `61`/`86`
  entries, closing `62F/62M`, `64` before `65`), `28C` format, balance
  semantics, currency consistency, `STATEMENT_NOT_BALANCED`, and field 86
  narrative limits (max 6 lines of 65 X-chars; blank lines allowed; 86 may
  appear after the opening balance, including after the closing balance).
  Account identification accepts `25` (`35x`) or `25P` (`35x` account line
  followed by a BIC line). MT950 rejects `86` and `21` as `UNKNOWN_FIELD`
  (neither is in the MT950 field table).
- `validate_statement_chain(msgs)` / `validate_statement_chain_texts(texts)` add
  `CHAIN_EMPTY`, `CHAIN_STRUCTURE`, `CHAIN_LINK_MISMATCH`, `CHAIN_NOT_BALANCED`.

### 4. MT->ISO 20022 candidate mapping matrix (analysis only)

- `mt103_to_pacs008_mapping()` - 19 rows over the 17 MT103 tags (32A contributes
  three rows: date, amount, currency attribute).
- `mt940_to_camt053_mapping()` - 12 rows over statement fields.
- Each row has `message`, `mt_tag`, `mx_path`, `quality` (`direct` / `transform`
  / `needs_review`), `note`. Helpers: `mapping_for`, `mapping_for_tags`,
  `unmapped_tags`, `summarize_mapping`.
- **These are candidate analysis rows, not a normative CBPR+ transformation.**
  They were cross-checked on 2026-12-21 against public references (Bank of
  America camt.053 guide, paymentbrief.com, Radarbg mapping CSV, finray.tech);
  SWIFT MyStandards / CBPR+ rules are authoritative but paywalled and were not
  consulted, so `needs_review` rows still need confirmation against the rule
  book in use before anything beyond migration gap reporting.

## Quick example

With the package added as a dependency (import alias `@moonmt`, as in
`cmd/main/moon.pkg`), this function validates an MT103 and prints `0`:

```moonbit
fn check_mt103() -> Unit {
  let msg : String =
    "{1:F01BANKCNBJAXXX0000000000}{2:I103BANKDEFFAXXXN}{4:\n" +
    ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n" +
    ":50K:/12345678\nACME TRADING CO LTD\n:59:/1\nACME\n:71A:SHA\n-}"
  match @moonmt.validate_text(msg) {
    Ok(issues) => println(issues.length()) // 0 when clean
    Err(e) => println(e.message())
  }
}
```

A complete runnable program is in `cmd/main/main.mbt` (`moon run cmd/main`).

## Limits (explicit)

- Only the 17 MT103 tags above are modelled; other tags report `UNKNOWN_FIELD`.
- Amounts are structurally checked within one fixed-point domain shared with
  reconciliation: 1..=15 characters, digits with at most one comma, at most 14
  integer digits and at most 4 fractional digits (a trailing comma such as `0,`
  is allowed). ISO 4217 code lists and currency-specific decimal places are not
  enforced. Block 1/2 headers are only shallow-checked.
- `:61:` parsing follows the Prowide `Field61` component layout and is covered
  by the external fixtures below, but it is still a layout/format check, not the
  full SWIFT network validation rule set (for example semantic transaction-code
  tables are not validated).
- MT940/MT950 reconciliation is per statement chain: chained pages must keep the
  `60F -> 62M -> 60M ... -> 62F` tag shape; pages starting without a first page
  (`60M` first) are rejected.
- The MT->MX matrix is a candidate mapping aid, not a conformant converter.
- External evidence: 3 statement messages extracted from Prowide Core test
  sources (Apache-2.0) are embedded and pass parse / validate / reconcile; there
  is no execution-level differential run against another parser yet.
- API is not frozen.

## Build and test

```bash
moon check -d
moon test -d
moon run cmd/main
```

`cmd/main` is a minimal runnable example: it validates one MT103, validates one
MT940 and reconciles the statement, printing the issue counts and the balance
result. The module is verified with MoonBit `0.1.20261207` / `moonc v1.0.0-rc2`
(the version installed by the CI script) and uses the current `#derive` syntax. CI (`.github/workflows/ci.yml`) runs `moon check -d`, `moon build`,
`moon test -d` and `moon run cmd/main` on pushes to `main` and on pull requests.

## License

Apache-2.0 (see `LICENSE` and `NOTICE`). SWIFT, ISO 15022 and ISO 20022 are
trademarks or standards of their respective owners; this project is independent
and not endorsed by SWIFT. Tests use synthetic messages only (including the
Prowide Core synthetic fixtures noted above).
