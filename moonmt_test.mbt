///|
test "public api: sample MT103 parses and validates cleanly" {
  let msg = "{1:F01BANKCNBJAXXX0000000000}{2:I103BANKDEFFAXXXN}{4:\n:20:REF1\n:23B:CRED\n:32A:261221USD1,00\n:50K:/12345678\nACME TRADING CO LTD\n:59:/1\nACME\n:71A:SHA\n-}"
  match @moonmt.parse(msg) {
    Ok(m) => assert_eq(m.message_type(), Some("103"))
    Err(_) => fail("parse should accept the sample message")
  }
  match @moonmt.validate_text(msg) {
    Ok(issues) => assert_eq(issues.length(), 0)
    Err(_) => fail("validate_text should accept the sample message")
  }
}
