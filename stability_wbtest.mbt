///|
/// Deterministic LCG so failures are reproducible (no external randomness).
fn next_seed(seed : Int64) -> Int64 {
  (seed * 1103515245L + 12345L) % 2147483648L
}

///|
test "stability: generated MT103 messages round-trip and validate cleanly" {
  let mut seed : Int64 = 20261224L
  let mut i = 0
  while i < 60 {
    seed = next_seed(seed)
    let refnum = "REF" + (seed % 1000000L).to_string()
    seed = next_seed(seed)
    let amount = (seed % 100000L).to_string() + "," + (seed % 97L).to_string()
    let body = ":20:" +
      refnum +
      "\n:23B:CRED\n:32A:261221USD" +
      amount +
      "\n:50K:/" +
      refnum +
      "\nACME TRADING CO LTD\n100 MAIN STREET\n:59:/987654321\nGLOBAL SUPPLIER GMBH\nBERLIN\n:70:INVOICE " +
      refnum +
      "\n:71A:SHA"
    let lf = "{1:F01BANKCNBJAXXX0000000000}{2:I103BANKDEFFAXXXN}{4:\n" +
      body +
      "\n-}"
    let msg = if i % 2 == 0 { lf } else { lf.replace_all(old="\n", new="\r\n") }
    match parse(msg) {
      Err(e) => fail("generated message failed to parse: " + e.message())
      Ok(m) => {
        assert_eq(m.serialize(), msg)
        match validate_text(msg) {
          Err(e) =>
            fail("generated message validate parse error: " + e.message())
          Ok(issues) => assert_eq(issue_codes(issues), [])
        }
      }
    }
    i = i + 1
  }
}

///|
test "stability: large and malformed inputs do not crash" {
  let big_field = "{1:F01BANKCNBJAXXX0000000000}{2:I103BANKDEFFAXXXN}{4:\n:20:REF1\n:70:" +
    "X".repeat(200000) +
    "\n-}"
  match parse(big_field) {
    Err(e) => fail("large field failed to parse: " + e.message())
    Ok(m) => assert_eq(m.serialize(), big_field)
  }
  let big_block5 = "{1:F01BANKCNBJAXXX0000000000}{2:I103BANKDEFFAXXXN}{4:\n:20:REF1\n-}{5:{CHK:" +
    "A".repeat(100000) +
    "}}"
  match parse(big_block5) {
    Err(e) => fail("large block 5 failed to parse: " + e.message())
    Ok(m) => assert_eq(m.serialize(), big_block5)
  }
  let bad_inputs : Array[String] = [
    "", "{", "{1", "{1:", "{1:}", "{1:{2:I103BANKDEFFAXXXN}{4:\n-}", "{4:", "{4:\n:20:A",
    "{1:X}{4:\n:20:A\n-}", "{}",
  ]
  for bad in bad_inputs {
    match parse(bad) {
      Ok(m) => {
        let _ = m.serialize()
      }
      Err(_) => ()
    }
  }
}
