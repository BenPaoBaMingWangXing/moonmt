///|
/// Minimal runnable example: validate one MT103 and reconcile one MT940.
fn main {
  let mt103 = "{1:F01BANKCNBJAXXX0000000000}{2:I103BANKDEFFAXXXN}{4:\n" +
    ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n" +
    ":50K:/12345678\nACME TRADING CO LTD\n:59:/1\nACME\n:71A:SHA\n-}"
  match @moonmt.validate_text(mt103) {
    Ok(issues) =>
      println("MT103 validation issues: " + issues.length().to_string())
    Err(e) => println("MT103 parse error: " + e.message())
  }
  let mt940 = "{1:F01BANKCNBJAXXX0000000000}{2:I940BANKDEFFAXXXN}{4:\n" +
    ":20:STMT20261221\n:25:ACC12345\n:28C:00001/001\n" +
    ":60F:C261220USD1000,00\n:61:261221C250,50NTRFREF001\n" +
    ":86:PAYMENT RECEIVED\n:62F:C261221USD1250,50\n-}"
  match @moonmt.validate_statement_text(mt940) {
    Ok(issues) =>
      println("MT940 validation issues: " + issues.length().to_string())
    Err(e) => println("MT940 parse error: " + e.message())
  }
  match @moonmt.reconcile_statement_chain_texts([mt940]) {
    Ok(rep) =>
      println(
        "MT940 pages=" +
        rep.pages.to_string() +
        " balanced=" +
        rep.balanced.to_string() +
        " difference=" +
        @moonmt.format_scaled(rep.difference_scaled),
      )
    Err(e) => println("MT940 reconcile error: " + e.message())
  }
}
