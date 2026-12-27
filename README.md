# moonmt

Module: `BenPaoBaMingWangXing/moonmt` · Author: BenPaoBaMingWangXing

SWIFT MT (ISO 15022 FIN) parser, validator, statement reconciliation and MT->ISO 20022 mapping analysis helper, written in pure MoonBit.

> Status: **v0.3.4**. 57 tests pass with `moon test -d`; `moon check -d` is clean;
> `moon run cmd/main`, `moon run examples/mapping_report` and `moon run
> examples/quick_start` run the examples. `moon coverage analyze -- -f summary`
> reports `Total: 874/988` (88.5%): the three example packages (`cmd/main` 0/49,
> `examples/mapping_report` 0/12, `examples/quick_start` 0/6) are demo programs
> exercised via `moon run`; excluding them, library files cover 874/921 (94.9%;
> see `CHANGELOG.md`).
> What is implemented: FIN block/field parsing and lossless round-trip, SWIFT format
> expressions, MT103 validation, MT940/MT950 statement parsing and single / multi-page
> balance reconciliation, read-only MT->MX candidate mapping tables, and an external
> corpus/oracle check against three fixtures from Prowide Core (Apache-2.0).
> What is not implemented: execution-level differential testing against another
> parser, and production MX generation (see Limits).

## Requirements

- MoonBit CLI with `moonc >= 1.0.0-rc3`. Verified locally with `moon
  0.1.20261218` / `moonc v1.0.0-rc3+59b6157b9`; CI installs the current release
  with the MoonBit install script.

## Installation

Add the package to an existing MoonBit module:

```bash
moon add BenPaoBaMingWangXing/moonmt
```

Or clone the repository and run the bundled example from source:

```bash
git clone https://github.com/BenPaoBaMingWangXing/moonmt.git
cd moonmt
moon run cmd/main
```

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
- `validate_format(value, spec)` - SWIFT field-format expressions: `n a c d x`
  (`a`/`c` accept uppercase only), `N!k` exact, `Nk` up-to, `[...]` optional
  group, `N*35x` multi-line narrative. Literal separators in a format string are
  limited to `/` and newline; `[...]` nesting is limited to 16 levels
  (`NestingTooDeep`); any other stray character is `UnknownFormat`.

### 2. MT103 validation

`validate_mt103(msg)` / `validate_text(text)` check required blocks 1 and 2:
missing block 1/2 reports `MISSING_REQUIRED` tag `1`/`2`, block 1 length must be
25 (`BASIC_HEADER_LENGTH`), block 2 must be `I/O` + 3 digits with message type
103 (otherwise `MSG_TYPE_MISMATCH`). It also checks required fields and repeat
limits, unknown fields, formats, MT103 sequence order, 32A/33B/71F
date/currency/amount and 71A charge codes. The ordering customer is required:
when none of `50A`/`50F`/`50K` is present a `MISSING_REQUIRED` issue with tag
`50a` is reported; more than one of them reports `TOO_MANY` tag `50a` (only
`50K` has a field spec; `50A`/`50F` are reported as `UNKNOWN_FIELD`).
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
  `validate_statement_text(text)` add statement checks: required blocks 1 and 2
  (same rules as MT103, missing -> `MISSING_REQUIRED` tag `1`/`2`, malformed
  header -> `MSG_TYPE_MISMATCH`), required/duplicate fields, formats, order
  (`20 21 25|25P 28C` header, opening `60F/60M`, `61`/`86` entries, closing
  `62F/62M`, `64` before `65`), `28C` format, balance semantics, currency
  consistency, `STATEMENT_NOT_BALANCED`, and field 86 narrative limits (1..=6
  lines of at most 65 X-chars; empty value rejected; blank lines inside a
  non-empty narrative allowed; 86 must follow a `61` line or appear after the
  closing balance). Account identification accepts `25` (`35x`) or `25P` (`35x`
  account line followed by a BIC line). MT950 rejects `86` and `21` as
  `UNKNOWN_FIELD` (neither is in the MT950 field table).
- `validate_statement_chain(msgs)` / `validate_statement_chain_texts(texts)` add
  `CHAIN_EMPTY`, `CHAIN_STRUCTURE`, `CHAIN_LINK_MISMATCH`, `CHAIN_NOT_BALANCED`.

### 4. MT->ISO 20022 candidate mapping matrix (analysis only)

- `mt103_to_pacs008_mapping()` - 19 rows over the 17 MT103 tags (32A contributes
  three rows: date, amount, currency attribute).
- `mt940_to_camt053_mapping()` - 12 rows over statement fields.
- Each row has `message`, `mt_tag`, `mx_path`, `quality` (`direct` / `transform`
  / `needs_review`), `note`. `mx_path` is a normalized relative element path
  rooted at `FIToFICstmrCdtTrf/CdtTrfTxInf/...` (pacs.008) or
  `BkToCstmrStmt/Stmt/...` (camt.053); a trailing `@Attr` names an attribute;
  the empty path is used only for the `needs_review` row with no direct element
  (MT940 `21`). Helpers: `mapping_for`, `mapping_for_tags`, `unmapped_tags`,
  `summarize_mapping`.
- **These are candidate analysis rows, not a normative CBPR+ transformation.**
  They were cross-checked on 2026-12-21 against public references (Bank of
  America camt.053 guide, paymentbrief.com, Radarbg mapping CSV, finray.tech);
  SWIFT MyStandards / CBPR+ rules are authoritative but paywalled and were not
  consulted, so `needs_review` rows still need confirmation against the rule
  book in use before anything beyond migration gap reporting.

## Quick example

With the package added (`moon add BenPaoBaMingWangXing/moonmt`) and imported as
`@moonmt` in a package's `moon.pkg` (see `cmd/main/moon.pkg`), this runnable
program validates an MT103 and prints `0` when the message is clean:

```moonbit
fn main {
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

The same snippet is the runnable package `examples/quick_start` (`moon run
examples/quick_start`, also run by CI) and was additionally verified in a fresh
consumer module created with `moon new` and `moon add
BenPaoBaMingWangXing/moonmt`: `moon run` printed `0`.

A larger runnable program is in `cmd/main/main.mbt` (`moon run cmd/main`). It
also checks the MT103 block round-trip, validates and reconciles a two-page
MT940 chain and summarizes both mapping tables. Output:

```text
MT103 blocks: 3 round-trip=true
MT103 validation issues: 0
MT940 page 1 validation issues: 0
MT940 chain validation issues: 0
MT940 pages=2 links_ok=true balanced=true difference=0.0000
MT103->pacs.008 mapping rows: 19 (direct=1, transform=9, needs_review=9)
MT940->camt.053 mapping rows: 12 (direct=0, transform=7, needs_review=5)
```

`moon run examples/mapping_report` prints every candidate mapping row as
`message | tag | mx_path | quality`. The messages used by the examples are
also stored as plain files in `examples/mt103.fin`, `examples/mt940_page1.fin`
and `examples/mt940_page2.fin` (see `examples/README.md`).

## Repository layout

| Path | Contents |
| --- | --- |
| `fin.mbt` | FIN block/field parsing and lossless `serialize` |
| `format.mbt` | SWIFT format-expression engine (`validate_format`) |
| `errors.mbt` | `MtError` and human-readable `message()` |
| `mt103.mbt` | MT103 field table (`mt103_specs`) and `validate_mt103` |
| `mt940.mbt` | statement line/balance parsing and reconciliation |
| `mt940_validate.mbt` | MT940/MT950 checks and chain validation |
| `mapping.mbt` | candidate MT->ISO 20022 mapping tables and helpers |
| `moonmt.mbt` | package overview and entry points |
| `cmd/main/` | runnable example program (`moon run cmd/main`) |
| `examples/` | runnable examples (`mapping_report/`, `quick_start/`) and `.fin` samples |
| `*_wbtest.mbt`, `moonmt_test.mbt` | 57 tests (unit, regression, external oracle, stability) |
| `moon.mod`, `moon.pkg`, `LICENSE`, `NOTICE`, `CHANGELOG.md` | module metadata, Apache-2.0 license, attribution, change log |
| `testdata/PROVENANCE.md`, `NOTICE` | third-party test-data provenance and attribution |
| `.github/workflows/ci.yml` | CI: fmt/interface gate, check, build, tests, coverage, examples |

## Limits (explicit)

- Only the 17 MT103 tags above are modelled; other tags report `UNKNOWN_FIELD`.
- Amounts are structurally checked within one fixed-point domain shared with
  reconciliation: 1..=15 characters, digits with at most one comma, at most 14
  integer digits and at most 4 fractional digits (a trailing comma such as `0,`
  is allowed). ISO 4217 code lists and currency-specific decimal places are not
  enforced. Block 1/2 headers are checked for existence, block 1 length, block 2
  shape (`I/O` + 3 digits) and message type; BIC/session/sequence content is
  not validated, and blocks 3/5 are optional and not validated.
- `:61:` parsing follows the Prowide `Field61` component layout and is covered
  by the external fixtures below, but it is still a layout/format check, not the
  full SWIFT network validation rule set (for example semantic transaction-code
  tables are not validated).
- MT940/MT950 reconciliation is per statement chain: chained pages must keep the
  `60F -> 62M -> 60M ... -> 62F` tag shape; pages starting without a first page
  (`60M` first) are rejected.
- The MT->MX matrix is a candidate mapping aid, not a conformant converter.
- External evidence: 3 statement messages extracted from Prowide Core test
  sources (Apache-2.0) are embedded and pass parse / validate / reconcile. The
  tests also replicate Prowide's own expected values for those fixtures (11 and
  6 field values, block 1/2 components, block 5 `CHK`, user block `S` `REF`,
  and the CRLF round-trip) — see `testdata/PROVENANCE.md`. There is still no
  execution-level differential run against another parser.
- API is not frozen.

## Build and test

```bash
moon check -d
moon build
moon test -d
moon test --target wasm-gc -d
moon test --target js -d
moon coverage analyze -- -f summary
moon run cmd/main
moon run examples/mapping_report
moon run examples/quick_start
```

`cmd/main` is a minimal runnable example (parse round-trip, MT103 validation,
two-page MT940 validation/reconciliation and mapping summaries).
`examples/mapping_report` prints the mapping rows; `examples/quick_start` is
the README quick example and prints `0`. The module requires
`moonc >= 1.0.0-rc3` and is verified locally with MoonBit `0.1.20261218` /
`moonc v1.0.0-rc3+59b6157b9` (clean `moon check -d --target all`, 57/57 tests on
native, wasm-gc and js); it uses the current `#derive` syntax.

CI (`.github/workflows/ci.yml`) runs, on pushes to `main` and pull requests:
formatting/interface drift (`moon fmt` + `moon info` + `git diff --exit-code`),
`moon check -d`, `moon build`, `moon test -d`, wasm-gc and js test targets, a
coverage summary, `moon run cmd/main`, `moon run examples/mapping_report`,
`moon run examples/quick_start`, and `moon build --target wasm`.
See `CHANGELOG.md` for per-version changes.

## License

Apache-2.0 (see `LICENSE` and `NOTICE`). SWIFT, ISO 15022 and ISO 20022 are
trademarks or standards of their respective owners; this project is independent
and not endorsed by SWIFT. Tests use synthetic messages only (including the
Prowide Core synthetic fixtures noted above).
