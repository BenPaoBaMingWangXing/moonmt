// Learn more about moon.mod configuration:
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html
//
// To add a dependency, run this command in your terminal:
//   moon add moonbitlang/x
//
// Or manually declare it in `import`, for example:
// import {
//   "moonbitlang/x@0.4.6",
// }

name = "BenPaoBaMingWangXing/moonmt"

version = "0.3.4"

readme = "README.md"

repository = "https://github.com/BenPaoBaMingWangXing/moonmt"

license = "Apache-2.0"

keywords = [
  "swift",
  "mt103",
  "mt940",
  "iso15022",
  "iso20022",
  "fin",
  "payments",
  "reconciliation",
  "parser",
]

preferred_target = "wasm"

description = "SWIFT MT (ISO 15022 FIN) parser, validator, MT940/MT950 statement reconciliation and MT->ISO 20022 mapping analysis helper in pure MoonBit"
