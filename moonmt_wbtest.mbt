///|
fn fmt_ok(value : String, spec : String) -> Bool {
  match validate_format(value, spec) {
    Ok(_) => true
    Err(_) => false
  }
}

///|
test "format: 32A composite and amount kinds" {
  assert_true(fmt_ok("261221USD1234,56", "6!n3!a15d"))
  assert_true(fmt_ok("261221USD1,5", "6!n3!a15d"))
  assert_false(fmt_ok("26122USD1234,56", "6!n3!a15d"))
  assert_false(fmt_ok("261221USD", "6!n3!a15d"))
  assert_false(fmt_ok("261221USD1234567890123456", "6!n3!a15d"))
  // SWIFT format kinds: 'a' and 'c' accept uppercase only; lowercase is rejected
  assert_false(fmt_ok("261221usd1,00", "6!n3!a15d"))
  assert_false(fmt_ok("cred", "4!c"))
  assert_false(fmt_ok("261221U1D1,00", "6!n3!a15d"))
  assert_false(fmt_ok("261221USD1.00", "6!n3!a15d"))
}

///|
test "format: exact, up-to and optional groups" {
  assert_true(fmt_ok("CRED", "4!c"))
  assert_false(fmt_ok("CRE", "4!c"))
  assert_false(fmt_ok("CREDX", "4!c"))
  assert_true(fmt_ok("REF1", "16x"))
  assert_false(fmt_ok("", "16x"))
  assert_true(fmt_ok("/12345678", "[/34x]"))
  assert_true(fmt_ok("", "[/34x]"))
  assert_true(fmt_ok("BANKDEFF", "4!a2!a2!c[3!c]"))
  assert_true(fmt_ok("BANKDEFFXXX", "4!a2!a2!c[3!c]"))
  assert_false(fmt_ok("BANKDEFFXX", "4!a2!a2!c[3!c]"))
  assert_false(fmt_ok("BANKDEFFXXXY", "4!a2!a2!c[3!c]"))
  assert_true(fmt_ok("/AB", "/2!a"))
  assert_false(fmt_ok("AB", "/2!a"))
  // institution option A: optional party identifier line before the BIC
  assert_true(fmt_ok("/12345678\nBANKDEFF", "[/34x\n]4!a2!a2!c[3!c]"))
  assert_true(fmt_ok("/C/12345678\nBANKDEFFXXX", "[/34x\n]4!a2!a2!c[3!c]"))
  assert_true(fmt_ok("BANKDEFF", "[/34x\n]4!a2!a2!c[3!c]"))
  assert_false(fmt_ok("/12345678\nBANKDEFFXX", "[/34x\n]4!a2!a2!c[3!c]"))
  assert_false(fmt_ok("/12345678BANKDEFF", "[/34x\n]4!a2!a2!c[3!c]"))
}

///|
test "format: multi-line narrative fields" {
  assert_true(fmt_ok("INVOICE 2026-001", "4*35x"))
  assert_true(fmt_ok("LINE 1\nLINE 2\nLINE 3\nLINE 4", "4*35x"))
  assert_false(fmt_ok("L1\nL2\nL3\nL4\nL5", "4*35x"))
  assert_false(fmt_ok("A\n\nB", "4*35x"))
  assert_false(fmt_ok("", "4*35x"))
  let line36 = "123456789012345678901234567890123456"
  assert_false(fmt_ok(line36, "4*35x"))
  // party format: optional account line followed by name/address lines
  assert_true(
    fmt_ok("/12345678\nACME TRADING CO LTD\n100 MAIN STREET", "[/34x\n]4*35x"),
  )
  assert_true(fmt_ok("ACME TRADING CO LTD\n100 MAIN STREET", "[/34x\n]4*35x"))
  // account line + 4 address lines is valid; a 5th address line is not
  assert_true(fmt_ok("/12345678\nA\nB\nC\nD", "[/34x\n]4*35x"))
  assert_false(fmt_ok("/12345678\nA\nB\nC\nD\nE", "[/34x\n]4*35x"))
}

///|
test "format: malformed expressions are rejected" {
  assert_eq(parse_format("4!q"), Err(UnknownFormat('q')))
  assert_eq(parse_format("4!c[30x"), Err(UnclosedGroup))
  assert_eq(parse_format("]4x"), Err(UnclosedGroup))
  assert_eq(parse_format("4"), Err(UnknownFormat(' ')))
  match parse_format("") {
    Ok(Seq(nodes)) => assert_eq(nodes.length(), 0)
    _ => fail("empty format should compile to an empty sequence")
  }
}

///|
test "format: value mismatches report both value and spec" {
  assert_eq(validate_format("CRE", "4!c"), Err(FormatMismatch("CRE", "4!c")))
}

///|
fn sample_body() -> String {
  ":20:REF20261221001\n:23B:CRED\n:32A:261221USD1234,56\n:50K:/12345678\nACME TRADING CO LTD\n100 MAIN STREET\nSPRINGFIELD\n:59:/987654321\nGLOBAL SUPPLIER GMBH\nBERLIN\n:70:INVOICE 2026-001\n:71A:BEN\n:71F:USD12,00\n:72:/ACC/ORDER-42"
}

///|
fn wrap_body(body : String) -> String {
  "{1:F01BANKCNBJAXXX0000000000}{2:I103BANKDEFFAXXXN}{4:\n" + body + "\n-}"
}

///|
fn sample_mt103() -> String {
  wrap_body(sample_body()) + "{5:{CHK:ABCDEF123456}}"
}

///|
fn has_issue(issues : Array[Issue], code : String, tag : String) -> Bool {
  for i in issues {
    if i.code == code && i.tag == tag {
      return true
    }
  }
  false
}

///|
fn issue_codes(issues : Array[Issue]) -> Array[String] {
  let out : Array[String] = []
  for i in issues {
    out.push(i.code + ":" + i.tag)
  }
  out
}

///|
test "parse: blocks, headers and lossless round-trip" {
  let input = sample_mt103()
  match parse(input) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(msg) => {
      assert_eq(msg.blocks.length(), 4)
      assert_eq(msg.block("1"), Some("F01BANKCNBJAXXX0000000000"))
      match msg.block("1") {
        Some(h) => assert_eq(h.length(), 25)
        None => fail("block 1 missing")
      }
      assert_eq(msg.message_type(), Some("103"))
      assert_eq(msg.block("5"), Some("{CHK:ABCDEF123456}"))
      // serialize must reproduce the input byte-for-byte
      assert_eq(msg.serialize(), input)
    }
  }
}

///|
test "parse: CRLF input round-trips exactly" {
  let lf = sample_mt103()
  let crlf = lf.replace_all(old="\n", new="\r\n")
  match parse(crlf) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(msg) => assert_eq(msg.serialize(), crlf)
  }
}

///|
test "fields: order, multi-line values and colons inside values" {
  match parse(sample_mt103()) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(msg) =>
      match msg.fields() {
        Err(e) => fail("unexpected field error: " + e.message())
        Ok(fs) => {
          let tags : Array[String] = []
          for f in fs {
            tags.push(f.tag)
          }
          assert_eq(tags, [
            "20", "23B", "32A", "50K", "59", "70", "71A", "71F", "72",
          ])
          assert_eq(fs[0].value, "REF20261221001")
          assert_eq(
            fs[3].value,
            "/12345678\nACME TRADING CO LTD\n100 MAIN STREET\nSPRINGFIELD",
          )
          assert_eq(fs[8].value, "/ACC/ORDER-42")
          assert_eq(count_tag(fs, "71F"), 1)
          assert_eq(find_fields(fs, "32A").length(), 1)
          assert_eq(find_fields(fs, "99A").length(), 0)
        }
      }
  }
  match parse_fields("\n:70:REF:ABC\n:32A:261221USD1,00\n-") {
    Err(e) => fail("unexpected field error: " + e.message())
    Ok(fs) => {
      assert_eq(fs.length(), 2)
      assert_eq(fs[0].value, "REF:ABC")
      assert_eq(fs[1].value, "261221USD1,00")
    }
  }
}

///|
test "parse: structural error cases" {
  assert_eq(parse(""), Err(EmptyInput))
  assert_eq(parse("abc"), Err(UnexpectedChar(0)))
  assert_eq(parse("{9:X}"), Err(InvalidBlockHeader("9")))
  assert_eq(parse("{1:A}{1:B}"), Err(DuplicateBlock("1")))
  assert_eq(parse("{1:A"), Err(UnterminatedBlock(0)))
  assert_eq(parse_fields("\n:20:ABC"), Err(MissingFieldTerminator))
  assert_eq(parse_fields("\n:2X:ABC\n-"), Err(InvalidFieldTag(1, ":2X:ABC")))
  assert_eq(parse_fields("\nHELLO\n-"), Err(ContinuationWithoutField(1)))
  match parse_fields("\n:86:LINE1\n\nLINE3\n-") {
    Ok(fs) => {
      assert_eq(fs.length(), 1)
      assert_eq(fs[0].value, "LINE1\n\nLINE3")
    }
    Err(e) => fail("blank narrative line should be kept: " + e.message())
  }
  assert_eq(parse_fields("\n:20:A\n-\nX"), Err(TrailingAfterTerminator(3)))
  match parse_fields("\n:20:A\n-") {
    Ok(fs) => assert_eq(fs.length(), 1)
    Err(e) => fail("unexpected field error: " + e.message())
  }
}

///|
test "validate: sample MT103 passes with zero issues" {
  match validate_text(sample_mt103()) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_eq(issue_codes(issues), [])
  }
}

///|
test "validate: required fields and unknown fields" {
  let body = ":20:REF1\n:23B:CRED\n:59:/1\nACME\n:71A:SHA"
  match validate_text(wrap_body(body)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => {
      assert_true(has_issue(issues, "MISSING_REQUIRED", "32A"))
      // 50a (50A/50F/50K) is mandatory in MT103 even though only 50K is modelled
      assert_true(has_issue(issues, "MISSING_REQUIRED", "50a"))
      assert_eq(issue_codes(issues).length(), 2)
    }
  }
  // any of 50A/50F/50K satisfies the 50a requirement; unmodelled 50A is reported only as unknown
  let with_50a = ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n:50A:BANKDEFFXXX\n:59:/1\nACME\n:71A:SHA"
  match validate_text(wrap_body(with_50a)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => {
      assert_true(has_issue(issues, "UNKNOWN_FIELD", "50A"))
      assert_false(has_issue(issues, "MISSING_REQUIRED", "50a"))
    }
  }
  let with_50k = ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n:50K:/1\nACME\n:59:/1\nACME\n:71A:SHA"
  match validate_text(wrap_body(with_50k)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_eq(issue_codes(issues), [])
  }
  let body2 = sample_body() + "\n:13C:/ABC"
  match validate_text(wrap_body(body2)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "UNKNOWN_FIELD", "13C"))
  }
}

///|
test "validate: sequence order and repeat limits" {
  let body = ":20:REF1\n:32A:261221USD1,00\n:23B:CRED\n:59:/1\nACME\n:71A:SHA"
  match validate_text(wrap_body(body)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "OUT_OF_ORDER", "23B"))
  }
  let dup = ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n:32A:261222USD2,00\n:59:/1\nACME\n:71A:SHA"
  match validate_text(wrap_body(dup)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "TOO_MANY", "32A"))
  }
}

///|
test "validate: format violations" {
  // field 20 is 16x, this value is 17 characters
  let long20 = ":20:REF20261221001001\n:23B:CRED\n:32A:261221USD1,00\n:59:/1\nACME\n:71A:SHA"
  match validate_text(wrap_body(long20)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "FORMAT", "20"))
  }
  let short23b = ":20:REF1\n:23B:CR\n:32A:261221USD1,00\n:59:/1\nACME\n:71A:SHA"
  match validate_text(wrap_body(short23b)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "FORMAT", "23B"))
  }
  // lowercase is not allowed by SWIFT 'c' / 'a' format kinds
  let lower23b = ":20:REF1\n:23B:cred\n:32A:261221USD1,00\n:50K:/1\nACME\n:59:/1\nACME\n:71A:SHA"
  match validate_text(wrap_body(lower23b)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "FORMAT", "23B"))
  }
  let lower_bic = ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n:50K:/1\nACME\n:52A:deutdeff\n:59:/1\nACME\n:71A:SHA"
  match validate_text(wrap_body(lower_bic)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "FORMAT", "52A"))
  }
}

///|
test "validate: semantic checks on 32A, 71A and 71F" {
  let bad_date = ":20:REF1\n:23B:CRED\n:32A:261321USD1,00\n:59:/1\nACME\n:71A:SHA"
  match validate_text(wrap_body(bad_date)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "INVALID_DATE", "32A"))
  }
  let bad_ccy = ":20:REF1\n:23B:CRED\n:32A:261221usd1,00\n:59:/1\nACME\n:71A:SHA"
  match validate_text(wrap_body(bad_ccy)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "INVALID_CURRENCY", "32A"))
  }
  let bad_amt = ":20:REF1\n:23B:CRED\n:32A:261221USD12,34,56\n:59:/1\nACME\n:71A:SHA"
  match validate_text(wrap_body(bad_amt)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "INVALID_AMOUNT", "32A"))
  }
  let bad_charges = ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n:59:/1\nACME\n:71A:XYZ"
  match validate_text(wrap_body(bad_charges)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "INVALID_CHARGES_CODE", "71A"))
  }
  // 15 integer digits are valid 15d syntax but exceed the fixed-point domain
  let too_large = ":20:REF1\n:23B:CRED\n:32A:261221USD123456789012345\n:50K:/1\nACME\n:59:/1\nACME\n:71A:SHA"
  match validate_text(wrap_body(too_large)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "INVALID_AMOUNT", "32A"))
  }
  let bad_71f = ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n:59:/1\nACME\n:71A:SHA\n:71F:US1,00"
  match validate_text(wrap_body(bad_71f)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "FORMAT", "71F"))
  }
  // 52A option A with a party identifier line
  let pty_52a = ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n:50K:/1\nACME\n:52A:/12345678\nBANKDEFF\n:59:/1\nACME\n:71A:SHA"
  match validate_text(wrap_body(pty_52a)) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_eq(issue_codes(issues), [])
  }
}

///|
test "validate: header checks" {
  let body = ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n:59:/1\nACME\n:71A:SHA"
  // wrong message type in block 2
  let wrong_type = "{1:F01BANKCNBJAXXX0000000000}{2:I202BANKDEFFAXXXN}{4:\n" +
    body +
    "\n-}"
  match validate_text(wrong_type) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "MSG_TYPE_MISMATCH", "2"))
  }
  // short basic header
  let short_b1 = "{1:F01SHORT}{2:I103BANKDEFFAXXXN}{4:\n" + body + "\n-}"
  match validate_text(short_b1) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "BASIC_HEADER_LENGTH", "1"))
  }
}

///|
test "validate: leap-year boundary for YYMMDD" {
  assert_true(is_valid_yymmdd("240229"))
  assert_false(is_valid_yymmdd("250229"))
  assert_true(is_valid_yymmdd("200229"))
  assert_false(is_valid_yymmdd("261301"))
  assert_false(is_valid_yymmdd("26120"))
  assert_false(is_valid_yymmdd("2612a1"))
}

///|
test "validate: amount and currency helpers" {
  assert_true(is_valid_amount("1234,56"))
  assert_true(is_valid_amount("0"))
  assert_true(is_valid_amount("12345678901234"))
  // 15 integer digits and >4 fractional digits exceed the fixed-point domain
  assert_false(is_valid_amount("123456789012345"))
  assert_false(is_valid_amount("1234567890123456"))
  assert_false(is_valid_amount("12,34,56"))
  assert_true(is_valid_amount("1234,"))
  assert_true(is_valid_amount("0,"))
  assert_true(is_valid_amount("1,2345"))
  assert_false(is_valid_amount("1,12345"))
  assert_false(is_valid_amount(",50"))
  assert_true(is_valid_currency("USD"))
  assert_false(is_valid_currency("usd"))
  assert_false(is_valid_currency("US"))
  assert_true(is_charges_code("OUR"))
  assert_false(is_charges_code("SHA "))
}
