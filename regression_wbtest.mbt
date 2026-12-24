///|
test "errors: MtError::message covers every variant" {
  let errors : Array[MtError] = [
    EmptyInput,
    UnexpectedChar(3),
    InvalidBlockHeader("9"),
    DuplicateBlock("1"),
    UnterminatedBlock(2),
    TrailingAfterTerminator(4),
    MissingBlock4,
    MissingFieldTerminator,
    InvalidFieldTag(1, ":2X:A"),
    ContinuationWithoutField(2),
    UnknownFormat('q'),
    UnclosedGroup,
    NestingTooDeep,
    FormatMismatch("A", "4!c"),
    UnsupportedFormat("1*35x2*35x"),
    InvalidAmount("1,2,3"),
    InvalidStatementLine("x"),
    InvalidStatementChain("x"),
    MissingStatementBalance("opening"),
  ]
  assert_eq(errors.length(), 19)
  for e in errors {
    assert_true(e.message().length() > 0)
  }
  assert_eq(EmptyInput.message(), "input is empty")
  assert_eq(UnexpectedChar(3).message(), "unexpected character at offset 3")
  assert_eq(InvalidBlockHeader("9").message(), "invalid block header: 9")
  assert_eq(DuplicateBlock("1").message(), "duplicate block 1")
  assert_eq(
    UnterminatedBlock(2).message(),
    "unterminated block starting at offset 2",
  )
  assert_eq(
    TrailingAfterTerminator(4).message(),
    "unexpected content after block 4 terminator at offset 4",
  )
  assert_eq(MissingBlock4.message(), "block 4 is missing")
  assert_eq(
    MissingFieldTerminator.message(),
    "block 4 is missing its '-' terminator line",
  )
  assert_eq(
    InvalidFieldTag(1, ":2X:A").message(),
    "invalid field tag at line 1: :2X:A",
  )
  assert_eq(
    ContinuationWithoutField(2).message(),
    "continuation line without a preceding field at line 2",
  )
  assert_eq(UnknownFormat('q').message(), "unknown format kind or character: q")
  assert_eq(UnclosedGroup.message(), "unclosed '[' group in format")
  assert_eq(
    NestingTooDeep.message(),
    "format expression nesting exceeds 16 levels",
  )
  assert_eq(
    FormatMismatch("A", "4!c").message(),
    "value 'A' does not match format '4!c'",
  )
  assert_eq(
    UnsupportedFormat("1*35x2*35x").message(),
    "unsupported format: 1*35x2*35x",
  )
  assert_eq(InvalidAmount("1,2,3").message(), "invalid amount: 1,2,3")
  assert_eq(InvalidStatementLine("x").message(), "invalid statement line: x")
  assert_eq(
    InvalidStatementChain("bad").message(),
    "invalid statement chain: bad",
  )
  assert_eq(
    MissingStatementBalance("opening").message(),
    "missing statement balance: opening",
  )
}

///|
test "format: grammar rejects stray characters and over-deep nesting" {
  assert_true(fmt_ok("/AB", "/2!a"))
  assert_eq(parse_format("a"), Err(UnknownFormat('a')))
  assert_eq(parse_format("4!c-"), Err(UnknownFormat('-')))
  match parse_format("[[[[4!c]]]]") {
    Ok(_) => ()
    Err(e) => fail("nested group should parse: " + e.message())
  }
  let deep = "[".repeat(17) + "4!c" + "]".repeat(17)
  assert_eq(parse_format(deep), Err(NestingTooDeep))
  assert_eq(validate_format("A", "4!q"), Err(UnknownFormat('q')))
  assert_eq(
    validate_format("A", "1*35x2*35x"),
    Err(UnsupportedFormat("1*35x2*35x")),
  )
  // a non-last Lines node without a trailing Lines node does not match
  assert_true(validate_format("A", "1*35x4!c") is Err(_))
  // empty spec matches only the empty string
  assert_true(validate_format("", "") is Ok(_))
  assert_true(validate_format("A", "") is Err(_))
  // newline literal before the BIC (25P option)
  assert_true(fmt_ok("ACC1\nBANKDEFF", "35x\n4!a2!a2!c[3!c]"))
  assert_false(fmt_ok("ACC1BANKDEFF", "35x\n4!a2!a2!c[3!c]"))
}

///|
test "parse: structural error branches and header helpers" {
  assert_eq(parse("{1A:X}"), Err(InvalidBlockHeader("1A")))
  assert_eq(parse("{s:X}"), Err(InvalidBlockHeader("s")))
  assert_eq(parse("{1:X"), Err(UnterminatedBlock(0)))
  assert_true(parse("{2") is Err(_))
  assert_true(parse("{") is Err(_))
  assert_true(parse("{1:X} trailing") is Err(_))
  match parse("{5:A}") {
    Ok(_) => ()
    Err(e) => fail("block 5 should parse: " + e.message())
  }
  match parse("{S:A}") {
    Ok(_) => ()
    Err(e) => fail("user block S should parse: " + e.message())
  }
  assert_true(parse("{6:A}") is Err(_))
  match parse("{2:F103BANKDEFFAXXXN}") {
    Ok(m) => assert_eq(m.message_type(), None)
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  match parse("{2:I10}") {
    Ok(m) => assert_eq(m.message_type(), None)
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  match parse("{2:I103BANKDEFFAXXXN}") {
    Ok(m) => assert_eq(m.message_type(), Some("103"))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  match parse("{1:F01BANKCNBJAXXX0000000000}") {
    Ok(m) => assert_true(m.fields() is Err(_))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  assert_eq(parse_fields("\n:20\n-"), Err(InvalidFieldTag(1, ":20")))
  assert_eq(parse_fields("\n:2X:A\n-"), Err(InvalidFieldTag(1, ":2X:A")))
  assert_eq(parse_fields("\nA\n-"), Err(ContinuationWithoutField(1)))
  assert_eq(parse_fields("\n:20:A\n-\nX"), Err(TrailingAfterTerminator(3)))
  // blank lines after the terminator are tolerated
  match parse_fields("\n:20:A\n-\n\n") {
    Ok(fs) => assert_eq(fs.length(), 1)
    Err(e) => fail("unexpected field error: " + e.message())
  }
}

///|
test "validate: missing or malformed header blocks are reported" {
  let body = ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n:50K:/1\nACME\n:59:/1\nACME\n:71A:SHA"
  // no block 1 and no block 2
  let bare = "{4:\n" + body + "\n-}"
  match validate_text(bare) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => {
      assert_true(has_issue(issues, "MISSING_REQUIRED", "1"))
      assert_true(has_issue(issues, "MISSING_REQUIRED", "2"))
      assert_false(has_issue(issues, "BASIC_HEADER_LENGTH", "1"))
    }
  }
  // block 1 present, block 2 missing
  let no_b2 = "{1:F01BANKCNBJAXXX0000000000}{4:\n" + body + "\n-}"
  match validate_text(no_b2) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => {
      assert_false(has_issue(issues, "MISSING_REQUIRED", "1"))
      assert_true(has_issue(issues, "MISSING_REQUIRED", "2"))
    }
  }
  // block 2 present but malformed (application id is not I/O)
  let bad_b2 = "{1:F01BANKCNBJAXXX0000000000}{2:F103BANKDEFFAXXXN}{4:\n" +
    body +
    "\n-}"
  match validate_text(bad_b2) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "MSG_TYPE_MISMATCH", "2"))
  }
  // malformed (short) block 1 still reported by the length check
  let short_b1 = "{1:F01SHORT}{2:I103BANKDEFFAXXXN}{4:\n" + body + "\n-}"
  match validate_text(short_b1) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "BASIC_HEADER_LENGTH", "1"))
  }
  // missing block 4 is reported as a PARSE issue
  match validate_text("{1:F01BANKCNBJAXXX0000000000}{2:I103BANKDEFFAXXXN}") {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "PARSE", "4"))
  }
  // unparseable text stays in Err
  assert_true(validate_text("not a FIN message") is Err(_))
  // two ordering-customer variants at once violate the single 50a allowance
  let body_both = ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n:50K:/1\nACME\n:50A:BANKDEFFXXX\n:59:/1\nACME\n:71A:SHA"
  let both = "{1:F01BANKCNBJAXXX0000000000}{2:I103BANKDEFFAXXXN}{4:\n" +
    body_both +
    "\n-}"
  match validate_text(both) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => {
      assert_true(has_issue(issues, "UNKNOWN_FIELD", "50A"))
      assert_true(has_issue(issues, "TOO_MANY", "50a"))
      assert_false(has_issue(issues, "MISSING_REQUIRED", "50a"))
    }
  }
}

///|
test "mt940: header blocks, 86 rules and remaining field checks" {
  let body = ":20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:62F:C261220USD100,00"
  match validate_statement_text("{4:\n" + body + "\n-}") {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => {
      assert_true(has_issue(issues, "MISSING_REQUIRED", "1"))
      assert_true(has_issue(issues, "MISSING_REQUIRED", "2"))
    }
  }
  match
    validate_statement_text(
      "{1:F01BANKCNBJAXXX0000000000}{2:F940BANKDEFFAXXXN}{4:\n" + body + "\n-}",
    ) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "MSG_TYPE_MISMATCH", "2"))
  }
  match
    validate_statement_text(
      "{1:F01SHORT}{2:I940BANKDEFFAXXXN}{4:\n" + body + "\n-}",
    ) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "BASIC_HEADER_LENGTH", "1"))
  }
  // empty statement body: every required header/balance field is missing
  match
    validate_statement_text(
      "{1:F01BANKCNBJAXXX0000000000}{2:I940BANKDEFFAXXXN}{4:\n-}",
    ) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => {
      assert_true(has_issue(issues, "MISSING_REQUIRED", "20"))
      assert_true(has_issue(issues, "MISSING_REQUIRED", "25"))
      assert_true(has_issue(issues, "MISSING_REQUIRED", "28C"))
      assert_true(has_issue(issues, "MISSING_REQUIRED", "60a"))
      assert_true(has_issue(issues, "MISSING_REQUIRED", "62a"))
    }
  }
  // duplicate fields of every capped kind
  let dup = ":20:S1\n:20:S2\n:21:R1\n:21:R2\n:25:ACC1\n:25P:ACC2\nBANKDEFF\n:28C:00001\n:28C:00002\n:60F:C261220USD100,00\n:60F:C261220USD100,00\n:62F:C261220USD100,00\n:62F:C261220USD100,00"
  match validate_statement_text(wrap_stmt(dup)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => {
      assert_true(has_issue(issues, "TOO_MANY", "20"))
      assert_true(has_issue(issues, "TOO_MANY", "21"))
      assert_true(has_issue(issues, "TOO_MANY", "25"))
      assert_true(has_issue(issues, "TOO_MANY", "28C"))
      assert_true(has_issue(issues, "TOO_MANY", "60a"))
      assert_true(has_issue(issues, "TOO_MANY", "62a"))
    }
  }
  // duplicate 64 and unknown field
  let dup64 = body +
    "\n:64:C261220USD100,00\n:64:C261220USD100,00\n:65:C261220USD100,00\n:13D:NOTE"
  match validate_statement_text(wrap_stmt(dup64)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => {
      assert_true(has_issue(issues, "TOO_MANY", "64"))
      assert_true(has_issue(issues, "UNKNOWN_FIELD", "13D"))
    }
  }
  // bad 28C / 20 / 25 formats
  let bad_fmt = ":20:THIS-REFERENCE-IS-TOO-LONG\n:25:\n:28C:ABCDE\n:60F:C261220USD100,00\n:62F:C261220USD100,00"
  match validate_statement_text(wrap_stmt(bad_fmt)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => {
      assert_true(has_issue(issues, "FORMAT", "20"))
      assert_true(has_issue(issues, "FORMAT", "25"))
      assert_true(has_issue(issues, "FORMAT", "28C"))
    }
  }
  // 86: empty narrative is rejected; 86 before any 61 is out of order; trailing 86 is fine
  assert_false(validate_86_narrative(""))
  assert_true(validate_86_narrative("LINE"))
  let empty86 = ":20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:61:261221C40,00NTRFREF\n:86:\n:62F:C261221USD140,00"
  match validate_statement_text(wrap_stmt(empty86)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "FORMAT", "86"))
  }
  let early86 = ":20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:86:BEFORE ENTRIES\n:62F:C261220USD100,00"
  match validate_statement_text(wrap_stmt(early86)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "OUT_OF_ORDER", "86"))
  }
  let trailing86 = ":20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:62F:C261220USD100,00\n:86:TRAILING"
  match validate_statement_text(wrap_stmt(trailing86)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_eq(issue_codes(issues), [])
  }
  // MT940/MT950 aliases and chain-text helpers
  let text = wrap_stmt(body)
  match parse(text) {
    Ok(m) => {
      assert_eq(issue_codes(validate_mt940(m)), [])
      assert_eq(issue_codes(validate_mt950(m)), [])
    }
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  match validate_statement_chain_texts([text]) {
    Ok(issues) => assert_eq(issue_codes(issues), [])
    Err(e) => fail("unexpected chain error: " + e.message())
  }
  match validate_statement_chain_texts([]) {
    Ok(issues) => assert_true(has_issue(issues, "CHAIN_EMPTY", "chain"))
    Err(e) => fail("unexpected chain error: " + e.message())
  }
  assert_true(validate_statement_chain_texts(["not a FIN message"]) is Err(_))
  assert_true(reconcile_statement_chain_texts(["not a FIN message"]) is Err(_))
}

///|
test "mt940: statement-line parser rejection branches" {
  assert_true(parse_statement_line("261221C100,00NTRFREF\nA\nB") is Err(_))
  assert_true(parse_statement_line("261221R100,00NTRFREF") is Err(_))
  assert_true(parse_statement_line("261221RZ100,00NTRFREF") is Err(_))
  assert_true(parse_statement_line("261221C100,00") is Err(_))
  assert_true(parse_statement_line("261221C") is Err(_))
  assert_true(
    parse_statement_line("261221C100,00NTRFREF\n" + "X".repeat(35)) is Err(_),
  )
  // empty customer reference and over-long customer reference
  assert_true(parse_statement_line("261221C100,00NTRF//BANKREF") is Err(_))
  assert_true(
    parse_statement_line("261221C100,00NTRFABCDEFGHIJKLMNOPQ//BANKREF")
    is Err(_),
  )
  assert_true(parse_balance_value("C261220USD1,23456") is Err(_))
  assert_true(parse_balance_value("C261220USD123456789012345") is Err(_))
  assert_true(parse_balance_value("C261220USD100,00X") is Err(_))
  // direct struct error branches for signed values
  let b : Balance = { dc: "C", date: "261220", currency: "USD", amount: "bad", }
  assert_true(b.signed_scaled() is Err(_))
  let line : StatementLine = {
    value_date: "261221",
    entry_date: None,
    dc_mark: "X",
    funds_code: None,
    amount: "100,00",
    tx_type: "NTRF",
    customer_ref: "REF",
    bank_ref: None,
    supplementary: None,
  }
  assert_true(line.signed_scaled() is Err(_))
}

///|
test "mt940: reconcile error branches" {
  let no_close = "{1:F01BANKCNBJAXXX0000000000}{2:I940BANKDEFFAXXXN}{4:\n:20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n-}"
  match parse(no_close) {
    Ok(m) => assert_true(reconcile_statement(m) is Err(_))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  let no_open = "{1:F01BANKCNBJAXXX0000000000}{2:I940BANKDEFFAXXXN}{4:\n:20:S1\n:25:ACC1\n:28C:00001\n:62F:C261220USD100,00\n-}"
  match parse(no_open) {
    Ok(m) => assert_true(reconcile_statement(m) is Err(_))
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  let bad_amt = "{1:F01BANKCNBJAXXX0000000000}{2:I940BANKDEFFAXXXN}{4:\n:20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD1,23456\n:62F:C261220USD100,00\n-}"
  match parse(bad_amt) {
    Ok(m) => {
      assert_true(reconcile_statement(m) is Err(_))
      assert_true(has_issue(validate_statement(m), "INVALID_AMOUNT", "60F"))
    }
    Err(e) => fail("unexpected parse error: " + e.message())
  }
  let bad_61 = "{1:F01BANKCNBJAXXX0000000000}{2:I940BANKDEFFAXXXN}{4:\n:20:S1\n:25:ACC1\n:28C:00001\n:60F:C261220USD100,00\n:61:BAD\n:62F:C261220USD100,00\n-}"
  match parse(bad_61) {
    Ok(m) => {
      assert_true(reconcile_statement(m) is Err(_))
      assert_true(has_issue(validate_statement(m), "FORMAT", "61"))
    }
    Err(e) => fail("unexpected parse error: " + e.message())
  }
}
