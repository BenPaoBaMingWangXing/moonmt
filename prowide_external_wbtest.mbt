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
test "external corpus: Prowide MT940 #1 validates and reconciles" {
  let text = prowide_940_1()
  match parse(text) {
    Err(e) => fail("parse failed: " + e.message())
    Ok(msg) => {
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
test "external corpus: Prowide MT940 #2 validates and reconciles" {
  let text = prowide_940_2()
  match parse(text) {
    Err(e) => fail("parse failed: " + e.message())
    Ok(msg) => {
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
