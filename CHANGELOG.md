# Changelog

All notable changes to `moonmt` are recorded here. Unless an entry says
otherwise, verification numbers come from local `moon check -d` /
`moon test -d` / coverage runs on the toolchain current at that release:
`0.1.20261218` (`moonc v1.0.0-rc3+59b6157b9`) for 0.3.3 and later, and
`0.1.20261207` (`moonc v1.0.0-rc2`) for 0.3.1–0.3.2. CI installs the latest
release with the MoonBit install script on every push.

## 0.3.4 - 2026-12-27

- Docs: README coverage statement now matches the actual command output
  (`moon coverage analyze -- -f summary` reports `Total: 874/988`; excluding
  the three example packages, library files cover 874/921 = 94.9%). The
  CHANGELOG header toolchain statement is corrected (`0.3.3+` was verified on
  `0.1.20261218` / `moonc v1.0.0-rc3+59b6157b9`).
- Evidence: `testdata/PROVENANCE.md` pins the upstream Prowide Core commit
  `6a9976440b86c44630a287e0b8081b2079d6191c` (2026-12-18) for the reference
  files and records all five local SHA-256 prefixes.
- Examples: added runnable `examples/quick_start` (the README quick example,
  run by CI); `moon.mod` keywords add `iso20022`.
- No library API or behaviour changes; 57 tests unchanged.

## 0.3.3 - 2026-12-27

- Docs: README now documents requirements (`moonc >= 1.0.0-rc3`), installation
  (`moon add BenPaoBaMingWangXing/moonmt` and clone-from-source), a runnable
  quick example with expected output, the repository layout and the current
  locally verified toolchain (`0.1.20261218` / `moonc v1.0.0-rc3+59b6157b9`).
- Examples: `cmd/main` now also shows the MT103 lossless round-trip, a two-page
  MT940 chain validation/reconciliation and both mapping summaries; added the
  runnable `examples/mapping_report` program and plain `examples/*.fin` sample
  messages.
- CI: added a step running `examples/mapping_report`; the format/interface
  drift gate still tolerates generator-comment drift in `*.mbti`.
- Chore: regenerated `*.mbti` with the current `moon info` (generator comment
  updated); no library API or behaviour changes; 57 tests unchanged.

## 0.3.2 - 2026-12-24

- Validation: missing block 1 / block 2 and malformed block 2 headers are now
  reported as issues (`MISSING_REQUIRED` tag `1`/`2`, `MSG_TYPE_MISMATCH`) for
  both MT103 and MT940/MT950 instead of being silently accepted.
- Validation: more than one ordering-customer field (`50A`/`50F`/`50K`)
  reports `TOO_MANY` tag `50a`; empty `:86:` is rejected; `:86:` is only
  accepted after a `:61:` line or after the closing balance.
- Format engine: `a`/`c` remain uppercase-only; literal separators are limited
  to `/` and newline; `[...]` nesting is limited to 16 levels
  (`MtError::NestingTooDeep`).
- Mapping: `mx_path` values normalized to relative element paths rooted at
  `FIToFICstmrCdtTrf/CdtTrfTxInf/...` (pacs.008) and `BkToCstmrStmt/Stmt/...`
  (camt.053); empty path only for the `needs_review` row with no direct element.
- Tests: 57 tests (was 47). Prowide Core oracle assertions added for the three
  external fixtures (11 + 6 field values, block components, block 5, user block
  S); `MtError::message` and error branches covered; deterministic property
  and large-input stability tests added. Library line coverage 874/921 = 94.9%.
- CI: formatting/interface drift check, wasm-gc and js test targets, coverage
  summary, example run and wasm example build added.
- Docs: README title normalized to `moonmt`, provenance updated with oracle
  details and reference-file hashes, CHANGELOG added.

## 0.3.1 - 2026-12-21

- MT103: mandatory `50a` rule (`50A`/`50F`/`50K`), option-A party identifier
  prefix for `52A`/`53A`/`54A`/`56A`/`57A`, uppercase-only `a`/`c` format
  classes, fixed-point amount domain shared with reconciliation.
- MT940/MT950: `25P` support, real MMDD calendar check, MT950 rejects `21`,
  `:61:` bank reference tightened to `16x`, code/message version labels cleaned.
- Added GitHub Actions CI, runnable example `cmd/main`, and removed `moon new`
  template leftovers; synced README and application draft.
- Migrated to current MoonBit toolchain (`#derive`, `to_int64`).

## 0.3.0 - 2026-12-21

- `:61:` parsing follows Prowide `Field61` layout (`//` reference split,
  supplementary line, EC/ED marks, trailing comma amounts).
- MT940/MT950 `:86:` rules (6 lines x 65 X-chars, blank lines, position) and
  multi-page `60M` chain reconciliation (`reconcile_statement_chain*`,
  `validate_statement_chain*`).
- External corpus of three Prowide Core fixtures; corrected candidate
  MT->ISO 20022 mapping rows based on public references.

## 0.2.0 - 2026-12-21

- MT940/MT950 statement parsing, validation and single-message reconciliation
  (`mt940.mbt`, `mt940_validate.mbt`).
- Candidate MT103->pacs.008 and MT940->camt.053 mapping tables (`mapping.mbt`).

## 0.1.0 - 2026-12-21

- FIN block/field parser with lossless `serialize`, SWIFT format expression
  engine, MT103 validation subset (`mt103_specs`, `validate_mt103`).
