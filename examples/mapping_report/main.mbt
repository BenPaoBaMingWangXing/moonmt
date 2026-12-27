///|
/// Minimal runnable example: print every candidate MT->ISO 20022 mapping row
/// (MT103 -> pacs.008 and MT940 -> camt.053) with path and quality label.
fn main {
  for entry in @moonmt.mt103_to_pacs008_mapping() {
    let path = if entry.mx_path == "" { "(none)" } else { entry.mx_path }
    println(
      entry.message +
      " | " +
      entry.mt_tag +
      " | " +
      path +
      " | " +
      entry.quality,
    )
  }
  println("--")
  for entry in @moonmt.mt940_to_camt053_mapping() {
    let path = if entry.mx_path == "" { "(none)" } else { entry.mx_path }
    println(
      entry.message +
      " | " +
      entry.mt_tag +
      " | " +
      path +
      " | " +
      entry.quality,
    )
  }
}
