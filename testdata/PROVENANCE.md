# Test fixture provenance

`prowide_external_wbtest.mbt` embeds three SWIFT statement messages and oracle
assertions derived from the test sources of
[Prowide Core](https://github.com/prowide/prowide-core):

- `MT940ParserTest.test940_1` (11-field fixture; the one leading space of the
  Java message literal is trimmed; Prowide's own assertions on blocks 1/2, the
  11 field values and each `:61:` value are replicated with `assert_eq`)
- `MT940ParserTest.test940_2` (CRLF round-trip fixture, byte-identical; Prowide
  asserts `ConversionService` parse/serialize equality, mirrored by
  `serialize() == text`)
- `MT950ParserTest.test535_1` (6-field fixture, byte-identical; Prowide's
  assertions on block 1 components, block 2 receiver/priority, the 6 field
  values, block 5 `CHK` and user block `S` `REF` are replicated)

Prowide Core is Copyright 2006 Prowide and licensed under the Apache License,
Version 2.0 (SPDX-License-Identifier: Apache-2.0). The messages are used here
only as an independent external corpus and oracle for parse / validate /
reconcile checks; they are synthetic test data from that project, not real
customer traffic.

Upstream snapshot anchor: the reference files were retrieved from
`prowide/prowide-core` at commit
`6a9976440b86c44630a287e0b8081b2079d6191c` (2026-12-18, "Normalize copyright
headers and enforce them with Spotless (#376)"). Local copies under
`external/prowide/` use LF line endings; the upstream files use CRLF, and the
content is identical after line-ending and trailing-blank-line normalization.

Reference-file SHA-256 prefixes of the local LF-normalized copies read on
2026-12-21 (workspace `external/prowide/`, not redistributed):

- `MT940ParserTest.java`: `17c94a6281de0d89`
- `MT950ParserTest.java`: `7cba882828431721`
- `Field61.java` (component layout reference): `6188d239fab532b7`
- `MT103ParserTest.java` (additional reference file): `5708a63e4aca8ad2`
- `MT940.java` (additional reference file): `ce68c7f3f8f930b3`
