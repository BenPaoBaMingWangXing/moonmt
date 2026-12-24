// External fixtures extracted from Prowide Core test sources
// (https://github.com/prowide/prowide-core), Copyright 2006 Prowide,
// SPDX-License-Identifier: Apache-2.0. See NOTICE and PROVENANCE.md.
//   - MT940ParserTest.test940_1 (leading space trimmed)
//   - MT940ParserTest.test940_2
//   - MT950ParserTest.test535_1
// They are used as an independent external corpus for parse / validate / reconcile.

///|
fn prowide_940_1() -> String {
  "{1:F01FOOBARXXAXXX0000000000}{2:I940FOOBARXXXXXXN}{4:\n:20:REFXXXXX\n:25:K005201001004509050156\n:28C:00001\n:60F:C051007XOF2644893271,0\n:61:0710241024DF4105400,0FMSC1234567890\nTEST LIBELLE\n:61:0710251025DF3000000000,0FMSC1234567890\nTEST LIBELLE\n:61:0710251025CF959919691,0FMSC1234567890\nTEST LIBELLE\n:61:0710251025CF523237057,0FMSC1234567890\nTEST LIBELLE\n:61:0710251025CF3000000000,0FMSC1234567890\nTEST LIBELLE\n:62F:C061207XOF4123944619,0\n:86:Message de bienvenue\n-}"
}

///|
fn prowide_940_2() -> String {
  "{1:F01SBZAZAJJXXXX0000999999}{2:I940SBZAZAJJTINXN2999}{4:\r\n:20:S00147 L00001\r\n:25:401450139\r\n:28C:00147/00001\r\n:60F:C100915ZAR504917,30\r\n:61:1009150915C228,00FTRF019440587//019440587\r\n:86:CREDIT TRANSFER\r\n019440587\r\n9119\r\n000000000000036\r\n0,00\r\n:61:1009150915D500,00FDDT000000083//000000083\r\n:86:MONEY TRANSFER DEBIT\r\n000000083\r\n\r\n000000000000072\r\n0,00\r\n:61:1009150915D100,00FDDT000000083//000000083\r\n:86:MONEY TRANSFER DEBIT\r\n000000083\r\n\r\n000000000000072\r\n0,00\r\n:61:1009150915D6,70FDDT000000094//000000094\r\n:86:PAYMENT\r\n000000094\r\n1509\r\n000000000000071\r\n0,00\r\n:61:1009150915D4,85FDDT000000094//000000094\r\n:86:MONEY TRANSFER DEBIT\r\n000000094\r\n1509\r\n000000000000072\r\n0,00\r\n:61:1009170917D500,00FCHG000301284//000301284\r\n:86:CHEQUE CASHED\r\n000301284\r\n\r\n000000000000062\r\n0,00\r\n:61:1009170917D350,00FDDT000000083//000000083\r\n:86:MONEY TRANSFER DEBIT\r\n000000083\r\n\r\n000000000000072\r\n0,00\r\n:61:1009170917D6,70FDDT000000094//000000094\r\n:86:PAYMENT\r\n000000094\r\n1709\r\n000000000000071\r\n0,00\r\n:61:1009170917D7,60FDDT000000094//000000094\r\n:86:MONEY TRANSFER DEBIT\r\n000000094\r\n1709\r\n000000000000072\r\n0,00\r\n:61:1009200920D350,00FDDT000000083//000000083\r\n:86:MONEY TRANSFER DEBIT\r\n000000083\r\n\r\n000000000000072\r\n0,00\r\n:61:1009200920D3554,92FDDT000000083//000000083\r\n:86:MONEY TRANSFER DEBIT\r\n000000083\r\n\r\n000000000000072\r\n0,00\r\n:61:1009200920D6,70FDDT000000094//000000094\r\n:86:PAYMENT\r\n000000094\r\n2009\r\n000000000000071\r\n0,00\r\n:61:1009200920D7,60FDDT000000094//000000094\r\n:86:MONEY TRANSFER DEBIT\r\n000000094\r\n2009\r\n000000000000072\r\n0,00\r\n:61:1009210921D100,00FDDT000000083//000000083\r\n:86:MONEY TRANSFER DEBIT\r\n000000083\r\n\r\n000000000000072\r\n0,00\r\n:62M:C100921ZAR499650,23\r\n-}"
}

///|
fn prowide_950_1() -> String {
  "{1:F01FOOBARXXAXXX3227607589}{2:I950FOOBARXXXXXXN}{4:\n:20:12345678070403\n:25:12345678\n:28C:93/1\n:60F:C070403USD0,\n:61:0704050402C115454,92NSALNONREF\n/US/037833100/SHS/1235,\n:62M:C070403USD115454,92\n-}{5:{CHK:12C48A7C53B2}}{S:{REF:I20070404.763727356.out/1/1}}"
}

///|
/// Field tags of block 4 (Prowide's countAll/tag order).
fn oracle_field_tags(msg : FinMessage) -> Array[String] {
  let tags : Array[String] = []
  match msg.fields() {
    Ok(fs) =>
      for f in fs {
        tags.push(f.tag)
      }
    Err(_) => ()
  }
  tags
}

///|
/// Field values of block 4, in order, for comparison with Prowide's getTagValue assertions.
fn oracle_field_values(msg : FinMessage) -> Array[String] {
  let values : Array[String] = []
  match msg.fields() {
    Ok(fs) =>
      for f in fs {
        values.push(f.value)
      }
    Err(_) => ()
  }
  values
}

///|
test "external corpus: Prowide MT940 #1 validates and reconciles" {
  let text = prowide_940_1()
  match parse(text) {
    Err(e) => fail("parse failed: " + e.message())
    Ok(msg) => {
      assert_eq(msg.serialize(), text)
      assert_eq(msg.message_type(), Some("940"))
      // Oracle: Prowide Core MT940ParserTest.test940_1 asserts these values for the
      // same fixture (block values, b4.countAll()=11, getTagValue and each :61: tag).
      assert_eq(msg.block("1"), Some("F01FOOBARXXAXXX0000000000"))
      match msg.block("1") {
        Some(b1) => {
          assert_eq(b1[0:1].to_owned(), "F")
          assert_eq(b1[1:3].to_owned(), "01")
        }
        None => fail("block 1 missing")
      }
      assert_eq(msg.block("2"), Some("I940FOOBARXXXXXXN"))
      assert_eq(oracle_field_tags(msg), [
        "20", "25", "28C", "60F", "61", "61", "61", "61", "61", "62F", "86",
      ])
      let vals = oracle_field_values(msg)
      assert_eq(vals.length(), 11)
      assert_eq(vals[0], "REFXXXXX")
      assert_eq(vals[1], "K005201001004509050156")
      assert_eq(vals[2], "00001")
      assert_eq(vals[3], "C051007XOF2644893271,0")
      assert_eq(vals[4], "0710241024DF4105400,0FMSC1234567890\nTEST LIBELLE")
      assert_eq(vals[5], "0710251025DF3000000000,0FMSC1234567890\nTEST LIBELLE")
      assert_eq(vals[6], "0710251025CF959919691,0FMSC1234567890\nTEST LIBELLE")
      assert_eq(vals[7], "0710251025CF523237057,0FMSC1234567890\nTEST LIBELLE")
      assert_eq(vals[8], "0710251025CF3000000000,0FMSC1234567890\nTEST LIBELLE")
      assert_eq(vals[9], "C061207XOF4123944619,0")
      assert_eq(vals[10], "Message de bienvenue")
      match validate_statement_text(text) {
        Err(e) => fail("statement parse failed: " + e.message())
        Ok(issues) => assert_eq(issue_codes(issues), [])
      }
      match reconcile_statement(msg) {
        Ok(rep) => assert_true(rep.balanced)
        Err(e) => fail("reconcile failed: " + e.message())
      }
    }
  }
}

///|
test "external corpus: Prowide MT940 #2 validates and reconciles" {
  let text = prowide_940_2()
  match parse(text) {
    Err(e) => fail("parse failed: " + e.message())
    Ok(msg) => {
      // Oracle: Prowide Core MT940ParserTest.test940_2 parses this CRLF fixture and
      // asserts ConversionService round-trip equality; serialize() == text is the counterpart.
      assert_eq(msg.serialize(), text)
      assert_eq(msg.message_type(), Some("940"))
      match validate_statement_text(text) {
        Err(e) => fail("statement parse failed: " + e.message())
        Ok(issues) => assert_eq(issue_codes(issues), [])
      }
      match reconcile_statement(msg) {
        Ok(rep) => assert_true(rep.balanced)
        Err(e) => fail("reconcile failed: " + e.message())
      }
    }
  }
}

///|
test "external corpus: Prowide MT950 #1 validates and reconciles" {
  let text = prowide_950_1()
  match parse(text) {
    Err(e) => fail("parse failed: " + e.message())
    Ok(msg) => {
      assert_eq(msg.serialize(), text)
      assert_eq(msg.message_type(), Some("950"))
      // Oracle: Prowide Core MT950ParserTest.test535_1 assertions on the same fixture
      // (block 1 components, block 2 receiver/priority, b4.countAll()=6 and tag values,
      // block 5 CHK and user block S REF).
      assert_eq(msg.block("1"), Some("F01FOOBARXXAXXX3227607589"))
      match msg.block("1") {
        Some(b1) => {
          assert_eq(b1[0:1].to_owned(), "F")
          assert_eq(b1[1:3].to_owned(), "01")
          assert_eq(b1[3:15].to_owned(), "FOOBARXXAXXX")
          assert_eq(b1[15:19].to_owned(), "3227")
          assert_eq(b1[19:25].to_owned(), "607589")
        }
        None => fail("block 1 missing")
      }
      assert_eq(msg.block("2"), Some("I950FOOBARXXXXXXN"))
      match msg.block("2") {
        Some(b2) => {
          assert_eq(b2[4:16].to_owned(), "FOOBARXXXXXX")
          assert_eq(b2[16:17].to_owned(), "N")
        }
        None => fail("block 2 missing")
      }
      assert_eq(oracle_field_tags(msg), ["20", "25", "28C", "60F", "61", "62M"])
      let vals = oracle_field_values(msg)
      assert_eq(vals.length(), 6)
      assert_eq(vals[0], "12345678070403")
      assert_eq(vals[1], "12345678")
      assert_eq(vals[2], "93/1")
      assert_eq(vals[3], "C070403USD0,")
      assert_eq(
        vals[4],
        "0704050402C115454,92NSALNONREF\n/US/037833100/SHS/1235,",
      )
      assert_eq(vals[5], "C070403USD115454,92")
      assert_eq(msg.block("5"), Some("{CHK:12C48A7C53B2}"))
      assert_eq(msg.block("S"), Some("{REF:I20070404.763727356.out/1/1}"))
      match validate_statement_text(text) {
        Err(e) => fail("statement parse failed: " + e.message())
        Ok(issues) => assert_eq(issue_codes(issues), [])
      }
      match reconcile_statement(msg) {
        Ok(rep) => assert_true(rep.balanced)
        Err(e) => fail("reconcile failed: " + e.message())
      }
    }
  }
}
