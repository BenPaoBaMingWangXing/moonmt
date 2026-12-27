# Examples

`examples/` contains two kinds of material:

- `.fin` files: plain SWIFT FIN messages used by the runnable programs below
  (byte-for-byte the same messages embedded in `cmd/main/main.mbt`, with a
  trailing newline). The library itself is zero-I/O, so these files are for
  reading, diffing or feeding into tests rather than loaded at runtime.
  - `mt103.fin` - MT103 customer credit transfer.
  - `mt940_page1.fin`, `mt940_page2.fin` - a two-page MT940 statement chain
    (`60F -> 62M` then `60M -> 62F`).
- `mapping_report/` - a small runnable MoonBit program that prints every
  candidate MT -> ISO 20022 mapping row (`message | tag | mx_path | quality`).
- `quick_start/` - the minimal program from the README "Quick example"
  section (validates one MT103 and prints `0`).

Run from the repository root:

```bash
moon run cmd/main
moon run examples/mapping_report
moon run examples/quick_start
```
