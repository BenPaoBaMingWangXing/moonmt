# Test fixture provenance

`prowide_external_wbtest.mbt` embeds three SWIFT statement messages extracted
verbatim (one leading space trimmed in the first) from the test sources of
[Prowide Core](https://github.com/prowide/prowide-core):

- `MT940ParserTest.test940_1`
- `MT940ParserTest.test940_2`
- `MT950ParserTest.test535_1`

Prowide Core is Copyright 2006 Prowide and licensed under the Apache License,
Version 2.0 (SPDX-License-Identifier: Apache-2.0). The messages are used here
only as an independent external corpus for parse / validate / reconcile checks;
they are synthetic test data from that project, not real customer traffic.
