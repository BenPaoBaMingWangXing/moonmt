///|
/// Minimal runnable example used by the README "Quick example" section:
/// validate one MT103 and print the number of validation issues (0 when clean).
fn main {
  let msg : String = "{1:F01BANKCNBJAXXX0000000000}{2:I103BANKDEFFAXXXN}{4:\n" +
    ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n" +
    ":50K:/12345678\nACME TRADING CO LTD\n:59:/1\nACME\n:71A:SHA\n-}"
  match @moonmt.validate_text(msg) {
    Ok(issues) => println(issues.length()) // 0 when clean
    Err(e) => println(e.message())
  }
}
