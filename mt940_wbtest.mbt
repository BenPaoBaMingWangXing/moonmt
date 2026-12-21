///|
fn stmt940_body() -> String {
  ":20:STMT20261221\n:21:RELREF1\n:25:12345678USD\n:28C:00001/001\n:60F:C261220USD10000,00\n:61:2612201220C1500,00NTRFREF001\n:86:PAYMENT RECEIVED INVOICE 1001\n:61:2612211221D250,50NMSCREF002//BANKREF2\n:62F:C261221USD11249,50\n:64:C261221USD11000,00\n:65:C261222USD11249,50"
}

///|
fn wrap_stmt(body : String) -> String {
  "{1:F01BANKCNBJAXXX0000000000}{2:I940BANKDEFFAXXXN}{4:\n" + body + "\n-}"
}

///|
fn msg_of_stmt(text : String) -> FinMessage {
  match parse(text) {
    Ok(m) => m
    Err(_) => panic() // test helper: fixture is well-formed blocks
  }
}

///|
test "mt940: valid statement validates and reconciles" {
  let text = wrap_stmt(stmt940_body())
  match validate_statement_text(text) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_eq(issue_codes(issues), [])
  }
  match reconcile_statement(msg_of_stmt(text)) {
    Err(e) => fail("unexpected reconcile error: " + e.message())
    Ok(rep) => {
      assert_true(rep.balanced)
      assert_eq(rep.currency, "USD")
      assert_eq(rep.entry_count, 2)
      assert_eq(rep.opening_scaled, 100000000L)
      assert_eq(rep.movements_scaled, 12495000L)
      assert_eq(rep.closing_scaled, 112495000L)
      assert_eq(rep.difference_scaled, 0L)
    }
  }
}

///|
test "mt940: statement line parser shapes" {
  match parse_statement_line("2612201220C1500,00NTRFREF001") {
    Err(e) => fail("unexpected error: " + e.message())
    Ok(l) => {
      assert_eq(l.value_date, "261220")
      assert_eq(l.entry_date, Some("1220"))
      assert_eq(l.dc_mark, "C")
      assert_eq(l.funds_code, None)
      assert_eq(l.amount, "1500,00")
      assert_eq(l.tx_type, "NTRF")
      assert_eq(l.customer_ref, "REF001")
      assert_eq(l.bank_ref, None)
    }
  }
  // no entry date, optional funds code
  match parse_statement_line("261220C1500,00NTRFREF001") {
    Ok(l) => {
      assert_eq(l.entry_date, None)
      assert_eq(l.dc_mark, "C")
      assert_eq(l.funds_code, None)
    }
    Err(e) => fail("unexpected error: " + e.message())
  }
  match parse_statement_line("2612201220CD1500,00NTRFREF001") {
    Ok(l) => assert_eq(l.funds_code, Some("D"))
    Err(e) => fail("unexpected error: " + e.message())
  }
  // reference is split on the first "//" (Prowide Field61 layout)
  match parse_statement_line("261221C100,00NTRFABCDEFGHIJKLMNOP//QRST") {
    Ok(l) => {
      assert_eq(l.customer_ref, "ABCDEFGHIJKLMNOP")
      assert_eq(l.bank_ref, Some("QRST"))
      assert_eq(l.supplementary, None)
    }
    Err(e) => fail("unexpected error: " + e.message())
  }
  // no "//": the whole reference is the customer reference, limited to 16x
  assert_true(
    parse_statement_line("261221C100,00NTRFABCDEFGHIJKLMNOPQRST") is Err(_),
  )
  // bank reference after "//" is also limited to 16x
  match parse_statement_line("261221C100,00NTRFREF//1234567890123456") {
    Ok(l) => assert_eq(l.bank_ref, Some("1234567890123456"))
    Err(e) => fail("16-char bank ref should pass: " + e.message())
  }
  assert_true(
    parse_statement_line("261221C100,00NTRFREF//12345678901234567") is Err(_),
  )
  match parse_statement_line("261221C100,00NTRFREF//") {
    Ok(l) => {
      assert_eq(l.customer_ref, "REF")
      assert_eq(l.bank_ref, None)
    }
    Err(e) => fail("trailing // should keep customer ref only: " + e.message())
  }
  // second physical line is optional 34x supplementary details
  match
    parse_statement_line(
      "2612201220C1500,00NTRFREF001\n/US/037833100/SHS/1235,",
    ) {
    Ok(l) => {
      assert_eq(l.supplementary, Some("/US/037833100/SHS/1235,"))
      assert_eq(l.customer_ref, "REF001")
    }
    Err(e) => fail("unexpected error: " + e.message())
  }
  assert_true(
    parse_statement_line("2612201220C1500,00NTRFREF001\n" + "X".repeat(35))
    is Err(_),
  )
}

///|
test "mt940: reversal marks and signed movements" {
  match parse_statement_line("261221RC100,00NTRFREF001") {
    Ok(l) => {
      assert_eq(l.dc_mark, "RC")
      assert_eq(l.signed_scaled(), Ok(-1000000L))
    }
    Err(e) => fail("unexpected error: " + e.message())
  }
  match parse_statement_line("261221RD100,00NTRFREF001") {
    Ok(l) => {
      assert_eq(l.dc_mark, "RD")
      assert_eq(l.signed_scaled(), Ok(1000000L))
    }
    Err(e) => fail("unexpected error: " + e.message())
  }
  match parse_statement_line("261221D100,00NTRFREF001") {
    Ok(l) => assert_eq(l.signed_scaled(), Ok(-1000000L))
    Err(e) => fail("unexpected error: " + e.message())
  }
  match parse_statement_line("261221EC100,00NTRFREF001") {
    Ok(l) => {
      assert_eq(l.dc_mark, "EC")
      assert_eq(l.signed_scaled(), Ok(1000000L))
    }
    Err(e) => fail("unexpected error: " + e.message())
  }
  match parse_statement_line("261221ED100,00NTRFREF001") {
    Ok(l) => {
      assert_eq(l.dc_mark, "ED")
      assert_eq(l.signed_scaled(), Ok(-1000000L))
    }
    Err(e) => fail("unexpected error: " + e.message())
  }
}

///|
test "mt940: malformed statement lines are rejected" {
  assert_true(parse_statement_line("261221C100,00NTRF") is Err(_))
  assert_true(parse_statement_line("261221X100,00NTRFREF") is Err(_))
  assert_true(parse_statement_line("261221C12,34,56NTRFREF") is Err(_))
  assert_true(parse_statement_line("261321C100,00NTRFREF") is Err(_))
  assert_true(parse_statement_line("261221C100,00NT") is Err(_))
  assert_true(parse_statement_line("261221C100,00NTRF") is Err(_))
  assert_true(parse_statement_line("261221C100,0") is Err(_))
  // two-letter funds code is not a valid 1!a funds code
  assert_true(parse_statement_line("261221CDF100,00NTRFREF") is Err(_))
  // transaction type is 1!a3!c: uppercase only
  assert_true(parse_statement_line("261221C100,00ntrfREF") is Err(_))
  // entry date must be a real MMDD calendar date, not just day 01..31
  assert_true(parse_statement_line("2612210231C100,00NTRFREF") is Err(_))
  assert_true(parse_statement_line("2612211301C100,00NTRFREF") is Err(_))
  match parse_statement_line("2612210229C100,00NTRFREF") {
    Ok(l) => assert_eq(l.entry_date, Some("0229"))
    Err(e) => fail("0229 should be a valid MMDD entry date: " + e.message())
  }
  // trailing-comma amount is valid in real statements ("0,")
  match parse_statement_line("261221C0,NTRFREF001") {
    Ok(l) => assert_eq(l.signed_scaled(), Ok(0L))
    Err(e) => fail("trailing comma amount should parse: " + e.message())
  }
}

///|
test "mt940: overdraft balances are signed" {
  let body = ":20:OD1\n:25:ACC1\n:28C:00002/001\n:60F:D261220USD100,00\n:61:261221C40,00NTRFREF\n:62F:D261221USD60,00"
  let text = wrap_stmt(body)
  match validate_statement_text(text) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_eq(issue_codes(issues), [])
  }
  match reconcile_statement(msg_of_stmt(text)) {
    Ok(rep) => {
      assert_eq(rep.opening_scaled, -1000000L)
      assert_eq(rep.movements_scaled, 400000L)
      assert_eq(rep.closing_scaled, -600000L)
      assert_true(rep.balanced)
    }
    Err(e) => fail("unexpected reconcile error: " + e.message())
  }
}

///|
test "mt940: unbalanced statement reports difference" {
  let body = stmt940_body().replace_all(
    old="C261221USD11249,50",
    new="C261221USD11249,49",
  )
  let text = wrap_stmt(body)
  match validate_statement_text(text) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => {
      assert_true(has_issue(issues, "STATEMENT_NOT_BALANCED", "62F"))
      assert_eq(issue_codes(issues).length(), 1)
    }
  }
  match reconcile_statement(msg_of_stmt(text)) {
    Ok(rep) => {
      assert_false(rep.balanced)
      assert_eq(rep.difference_scaled, -100L)
    }
    Err(e) => fail("unexpected reconcile error: " + e.message())
  }
}

///|
test "mt940: currency mismatch between balances" {
  let body = ":20:CCY1\n:25:ACC1\n:28C:00001/001\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:62F:C261221EUR140,00"
  match validate_statement_text(wrap_stmt(body)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "CURRENCY_MISMATCH", "62F"))
  }
}

///|
test "mt940: missing or duplicated opening and closing balances" {
  let no_close = ":20:N1\n:25:ACC1\n:28C:00001/001\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF"
  match validate_statement_text(wrap_stmt(no_close)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => {
      assert_true(has_issue(issues, "MISSING_REQUIRED", "62a"))
      assert_true(
        reconcile_statement(msg_of_stmt(wrap_stmt(no_close))) is Err(_),
      )
    }
  }
  let no_open = ":20:N2\n:25:ACC1\n:28C:00001/001\n:61:261221C40,00NTRFREF\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(no_open)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "MISSING_REQUIRED", "60a"))
  }
  let both_open = ":20:N3\n:25:ACC1\n:28C:00001/001\n:60F:C261220USD100,00\n:60M:C261220USD100,00\n:61:261221C40,00NTRFREF\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(both_open)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "TOO_MANY", "60a"))
  }
}

///|
test "mt940: balance field semantic checks" {
  let base = ":20:S1\n:25:ACC1\n:28C:00001/001\n"
  // bad date
  let bad_date = base +
    ":60F:C261320USD100,00\n:61:261221C40,00NTRFREF\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(bad_date)) {
    Ok(issues) => assert_true(has_issue(issues, "INVALID_DATE", "60F"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  // bad D/C mark
  let bad_dc = base +
    ":60F:X261220USD100,00\n:61:261221C40,00NTRFREF\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(bad_dc)) {
    Ok(issues) => assert_true(has_issue(issues, "INVALID_DC_MARK", "60F"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  // lowercase currency is rejected by the format layer ('a' is uppercase-only)
  let bad_ccy = base +
    ":60F:C261220usd100,00\n:61:261221C40,00NTRFREF\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(bad_ccy)) {
    Ok(issues) => assert_true(has_issue(issues, "FORMAT", "60F"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  // multiple commas in amount
  let bad_amt = base +
    ":60F:C261220USD12,34,56\n:61:261221C40,00NTRFREF\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(bad_amt)) {
    Ok(issues) => assert_true(has_issue(issues, "INVALID_AMOUNT", "60F"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
}

///|
test "mt940: header field formats" {
  let base60 = ":60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:62F:C261221USD140,00"
  let bad_28c = ":20:S1\n:25:ACC1\n:28C:AB/001\n" + base60
  match validate_statement_text(wrap_stmt(bad_28c)) {
    Ok(issues) => assert_true(has_issue(issues, "FORMAT", "28C"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  let bad_20 = ":20:12345678901234567\n:25:ACC1\n:28C:00001\n" + base60
  match validate_statement_text(wrap_stmt(bad_20)) {
    Ok(issues) => assert_true(has_issue(issues, "FORMAT", "20"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  let bad_25 = ":20:S1\n:25:" + "A".repeat(36) + "\n:28C:00001\n" + base60
  match validate_statement_text(wrap_stmt(bad_25)) {
    Ok(issues) => assert_true(has_issue(issues, "FORMAT", "25"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
}

///|
test "mt940: statement sequence order" {
  // 61 before opening balance
  let early_61 = ":20:S1\n:25:ACC1\n:28C:00001\n:61:261221C40,00NTRFREF\n:60F:C261220USD100,00\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(early_61)) {
    Ok(issues) => assert_true(has_issue(issues, "OUT_OF_ORDER", "61"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  // 86 before the opening balance
  let early_86 = ":20:S1\n:25:ACC1\n:28C:00001\n:86:ORPHAN NARRATIVE\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(early_86)) {
    Ok(issues) => assert_true(has_issue(issues, "OUT_OF_ORDER", "86"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  // 61 after closing balance
  let late_61 = ":20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:62F:C261221USD100,00\n:61:261221C40,00NTRFREF"
  match validate_statement_text(wrap_stmt(late_61)) {
    Ok(issues) => assert_true(has_issue(issues, "OUT_OF_ORDER", "61"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  // 64 after 65
  let late_64 = ":20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:62F:C261221USD100,00\n:65:C261222USD100,00\n:64:C261221USD100,00"
  match validate_statement_text(wrap_stmt(late_64)) {
    Ok(issues) => assert_true(has_issue(issues, "OUT_OF_ORDER", "64"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
}

///|
test "mt940: 86 narrative lines and MT950 differences" {
  // two narrative lines after a 61 line is fine
  let two_lines = ":20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:86:LINE ONE\nLINE TWO\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(two_lines)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_eq(issue_codes(issues), [])
  }
  // 86 after the closing balance is legal in real statements
  let trailing_86 = ":20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:62F:C261221USD140,00\n:86:TRAILING NARRATIVE"
  match validate_statement_text(wrap_stmt(trailing_86)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_eq(issue_codes(issues), [])
  }
  // blank narrative lines inside 86 are allowed
  let blank_86 = ":20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:86:LINE ONE\n\nLINE THREE\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(blank_86)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_eq(issue_codes(issues), [])
  }
  // a 66-character narrative line exceeds 65x
  let long_line = ":20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:86:" +
    "A".repeat(66) +
    "\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(long_line)) {
    Ok(issues) => assert_true(has_issue(issues, "FORMAT", "86"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  // MT950 must not carry field 86
  let body950 = ":20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:86:NOTE\n:62F:C261221USD140,00"
  let text950 = "{1:F01BANKCNBJAXXX0000000000}{2:I950BANKDEFFAXXXN}{4:\n" +
    body950 +
    "\n-}"
  match validate_statement_text(text950) {
    Ok(issues) => assert_true(has_issue(issues, "UNKNOWN_FIELD", "86"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  // MT950 without 86 is clean
  let clean950 = "{1:F01BANKCNBJAXXX0000000000}{2:I950BANKDEFFAXXXN}{4:\n:20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:62F:C261221USD140,00\n-}"
  match validate_statement_text(clean950) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_eq(issue_codes(issues), [])
  }
  // MT950 must not carry field 21 either (MT940 allows it)
  let body950_21 = ":20:S1\n:21:RELREF1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:62F:C261221USD140,00"
  let text950_21 = "{1:F01BANKCNBJAXXX0000000000}{2:I950BANKDEFFAXXXN}{4:\n" +
    body950_21 +
    "\n-}"
  match validate_statement_text(text950_21) {
    Ok(issues) => assert_eq(issue_codes(issues), ["UNKNOWN_FIELD:21"])
    Err(e) => fail("unexpected parse error: " + e.message())
  }
}

///|
test "mt940: message type mismatch and empty-activity statement" {
  let body = ":20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:62F:C261220USD100,00"
  let wrong_type = "{1:F01BANKCNBJAXXX0000000000}{2:I103BANKDEFFAXXXN}{4:\n" +
    body +
    "\n-}"
  match validate_statement_text(wrong_type) {
    Ok(issues) => assert_true(has_issue(issues, "MSG_TYPE_MISMATCH", "2"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  match validate_statement_text(wrap_stmt(body)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_eq(issue_codes(issues), [])
  }
  match reconcile_statement(msg_of_stmt(wrap_stmt(body))) {
    Ok(rep) => {
      assert_eq(rep.entry_count, 0)
      assert_true(rep.balanced)
    }
    Err(e) => fail("unexpected reconcile error: " + e.message())
  }
  // intermediate closing balance 62M is accepted
  let body62m = ":20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:62M:C261221USD140,00"
  match validate_statement_text(wrap_stmt(body62m)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_eq(issue_codes(issues), [])
  }
}

///|
test "mt940: amount scaling and formatting boundaries" {
  assert_eq(parse_amount_scaled("1,5"), Ok(15000L))
  assert_eq(parse_amount_scaled("0,0001"), Ok(1L))
  assert_eq(parse_amount_scaled("0"), Ok(0L))
  assert_eq(parse_amount_scaled("123456789012,34"), Ok(1234567890123400L))
  assert_eq(
    parse_amount_scaled("1234567890123,45"),
    Err(InvalidAmount("1234567890123,45")),
  )
  assert_eq(parse_amount_scaled("1,23456"), Err(InvalidAmount("1,23456")))
  assert_eq(
    parse_amount_scaled("123456789012345"),
    Err(InvalidAmount("123456789012345")),
  )
  assert_eq(parse_amount_scaled("12,34,56"), Err(InvalidAmount("12,34,56")))
  assert_eq(parse_amount_scaled("1234,"), Ok(12340000L))
  assert_eq(parse_amount_scaled("0,"), Ok(0L))
  assert_eq(format_scaled(0L), "0.0000")
  assert_eq(format_scaled(12495000L), "1249.5000")
  assert_eq(format_scaled(-2505000L), "-250.5000")
  assert_eq(format_scaled(1234567890123400L), "123456789012.3400")
}

///|
test "mt940: balance parser" {
  match parse_balance_value("C261220USD10000,00") {
    Ok(b) => {
      assert_eq(b.dc, "C")
      assert_eq(b.date, "261220")
      assert_eq(b.currency, "USD")
      assert_eq(b.amount, "10000,00")
      assert_eq(b.signed_scaled(), Ok(100000000L))
    }
    Err(e) => fail("unexpected error: " + e.message())
  }
  match parse_balance_value("D261220USD10000,00") {
    Ok(b) => assert_eq(b.signed_scaled(), Ok(-100000000L))
    Err(e) => fail("unexpected error: " + e.message())
  }
  assert_true(parse_balance_value("X261220USD100,00") is Err(_))
  assert_true(parse_balance_value("C261320USD100,00") is Err(_))
  assert_true(parse_balance_value("C261220USD100.00") is Err(_))
}

///|
test "mt940: option P account identification (25P)" {
  let body = ":20:S1\n:25P:ACC1\nBANKDEFF\n:28C:00001\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(body)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_eq(issue_codes(issues), [])
  }
  // 25P requires the BIC line after the account line
  let no_bic = ":20:S1\n:25P:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(no_bic)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "FORMAT", "25P"))
  }
  // 25 and 25P together exceed the single account field allowance
  let both = ":20:S1\n:25:ACC1\n:25P:ACC2\nBANKDEFF\n:28C:00001\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(both)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "TOO_MANY", "25"))
  }
}
