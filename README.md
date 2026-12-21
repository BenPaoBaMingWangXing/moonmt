# BenPaoBaMingWangXing/moonmt

Author: BenPaoBaMingWangXing

Swift MT (ISO 15022 FIN) block/field parser and MT103 validator, written in pure MoonBit.

> Status: **v0.1 prototype**. Parsing and validation of the documented subset pass 18
> tests (`moon test -d`); the MT940 statement layer and the MT→ISO 20022 mapping
> matrix are designed but **not implemented yet** (see Roadmap).

## What it does

- `parse : String -> Result[FinMessage, MtError]` — parse `{1:...}`–`{5:...}` FIN
  blocks (nested braces in block 5 are supported), with block-id and duplicate checks.
- `FinMessage::serialize` — lossless round-trip: `parse(msg.serialize()) == msg`
  and `serialize(parse(text)) == text` for both LF and CRLF input.
- `FinMessage::fields` / `parse_fields` — parse block 4 into `:TAG:value` fields,
  supporting continuation lines and colons inside values.
- `validate_format(value, spec)` — SWIFT field-format expressions:
  - kinds: `n` digits, `a` ASCII letters, `c` letters/digits, `d` digits or `,`,
    `x` SWIFT X character set
  - `N!k` exact length, `Nk` 1..=N characters, `[...]` optional group
  - `N*35x` multi-line narrative: 1..=N lines joined by `\n`
- `validate_mt103 : FinMessage -> Array[Issue]` — MT103 rule checks (see below).

## Quick example

```moonbit nocheck
let msg =
  "{1:F01BANKCNBJAXXX0000000000}{2:I103BANKDEFFAXXXN}{4:\n" +
  ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n" +
  ":59:/1\nACME\n:71A:SHA\n-}"
match @moonmt.validate_text(msg) {
  Ok(issues) => println(issues.length())   // 0 when clean
  Err(e) => println(e.message())
}
```

## MT103 rule set in v0.1

Issue codes (stable ASCII, see `Issue.code`):

| Code | Meaning |
|---|---|
| `PARSE` | block 4 could not be parsed as fields |
| `BASIC_HEADER_LENGTH` | block 1 length is not 25 |
| `MSG_TYPE_MISMATCH` | block 2 type is not `103` |
| `MISSING_REQUIRED` / `TOO_MANY` | required field absent / repeated beyond limit |
| `UNKNOWN_FIELD` | tag is outside the v0.1 table |
| `OUT_OF_ORDER` | field breaks the MT103 sequence order |
| `FORMAT` | value does not match the SWIFT format expression |
| `INVALID_DATE` / `INVALID_CURRENCY` / `INVALID_AMOUNT` | 32A / 33B / 71F semantics |
| `INVALID_CHARGES_CODE` | 71A not in `OUR`, `SHA`, `BEN` |

Field table (`mt103_specs`, 17 tags): `20 21 23B 32A 33B 50K 52A 53A 54A 56A 57A
59 70 71A 71F 72 77B`. Format expressions follow SWIFT format notation; `50K`/`59`
use `[/34x\n]4*35x`.

## Not covered yet (explicit limits)

- Only the tags above are modelled; `23E`, `26T`, `50A/50F`, `53B`, `57D`, `59A`,
  `71B`, `77T`, etc. are reported as `UNKNOWN_FIELD` (no guessed rules).
- Amount rules are structural (length, digits, one comma, no leading/trailing
  comma); ISO 4217 code-list membership and currency-specific decimals are not checked.
- Basic/application header contents are only shallow-checked (length, direction,
  message type); session/sequence numbers and header checksums are not verified.
- No MT940/MT950 statement parsing or balance reconciliation yet.
- No MT→ISO 20022 mapping matrix yet.
- API is not frozen.

## Design notes

- Format notation is compiled to a small matcher tree; matching computes the set
  of all reachable end positions, so optional groups and variable-length elements
  backtrack correctly without a regex engine.
- Line feeds are not part of the `x` character set: multi-line fields are matched
  line-by-line by the `N*35x` node, while block-4 continuation lines are joined
  with `\n` before validation.
- `50K`/`59` format `[/34x\n]4*35x`: the optional `/NN` account line includes its
  trailing newline in the optional group, so parties with or without an account
  line are both accepted.

## Build and test

```bash
moon check -d
moon test -d
```

## License

Apache-2.0 (see `LICENSE`). SWIFT, ISO 15022, ISO 8583 and ISO 20022 are
trademarks/standards of their respective owners; this project is independent and
not endorsed by SWIFT. Tests use synthetic messages only.
