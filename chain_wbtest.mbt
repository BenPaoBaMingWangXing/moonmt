///|
fn chain_two_pages() -> Array[String] {
  let p1 = ":20:STMT1\n:25:ACC\n:28C:00001/001\n:60F:C261220USD1000,00\n:61:2612201020C200,00NTRFREF1\n:62M:C261220USD1200,00"
  let p2 = ":20:STMT2\n:25:ACC\n:28C:00001/002\n:60M:C261220USD1200,00\n:61:2612211021D50,00NMSCREF2\n:62F:C261221USD1150,00"
  [wrap_stmt(p1), wrap_stmt(p2)]
}

///|
test "chain: two-page statement links 62M to 60M and totals balance" {
  match reconcile_statement_chain_texts(chain_two_pages()) {
    Err(e) => fail("unexpected chain error: " + e.message())
    Ok(rep) => {
      assert_eq(rep.pages, 2)
      assert_true(rep.links_ok)
      assert_true(rep.balanced)
      assert_eq(rep.currency, "USD")
      assert_eq(rep.opening_scaled, 10000000L)
      assert_eq(rep.closing_scaled, 11500000L)
      assert_eq(rep.movements_scaled, 1500000L)
      assert_eq(rep.entry_count, 2)
      assert_eq(rep.difference_scaled, 0L)
    }
  }
  match validate_statement_chain_texts(chain_two_pages()) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_eq(issue_codes(issues), [])
  }
}

///|
test "chain: three pages with two intermediate 62M" {
  let p1 = ":20:S1\n:25:ACC\n:28C:00002/001\n:60F:C261220USD1000,00\n:61:261220C200,00NTRFREF1\n:62M:C261220USD1200,00"
  let p2 = ":20:S2\n:25:ACC\n:28C:00002/002\n:60M:C261220USD1200,00\n:61:261221D50,00NTRFREF2\n:62M:C261221USD1150,00"
  let p3 = ":20:S3\n:25:ACC\n:28C:00002/003\n:60M:C261221USD1150,00\n:61:261222C25,00NTRFREF3\n:62F:C261222USD1175,00"
  match
    reconcile_statement_chain_texts([
      wrap_stmt(p1),
      wrap_stmt(p2),
      wrap_stmt(p3),
    ]) {
    Err(e) => fail("unexpected chain error: " + e.message())
    Ok(rep) => {
      assert_eq(rep.pages, 3)
      assert_true(rep.links_ok)
      assert_true(rep.balanced)
      assert_eq(rep.entry_count, 3)
      assert_eq(rep.closing_scaled, 11750000L)
    }
  }
}

///|
test "chain: opening of next page differs from previous closing" {
  let p1 = ":20:S1\n:25:ACC\n:28C:00003/001\n:60F:C261220USD1000,00\n:61:261220C200,00NTRFREF1\n:62M:C261220USD1200,00"
  // 60M is 0.01 higher than the previous 62M; page 2 itself still balances
  let p2 = ":20:S2\n:25:ACC\n:28C:00003/002\n:60M:C261220USD1200,01\n:61:261221D50,00NTRFREF2\n:62F:C261221USD1150,01"
  match reconcile_statement_chain_texts([wrap_stmt(p1), wrap_stmt(p2)]) {
    Err(e) => fail("unexpected chain error: " + e.message())
    Ok(rep) => {
      assert_false(rep.links_ok)
      assert_false(rep.balanced)
      assert_eq(rep.difference_scaled, 100L)
    }
  }
  match validate_statement_chain_texts([wrap_stmt(p1), wrap_stmt(p2)]) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => {
      assert_true(has_issue(issues, "CHAIN_LINK_MISMATCH", "60M"))
      assert_true(has_issue(issues, "CHAIN_NOT_BALANCED", "62F"))
    }
  }
}

///|
test "chain: wrong continuation tags are structural errors" {
  let p1_62f = ":20:S1\n:25:ACC\n:28C:00004/001\n:60F:C261220USD1000,00\n:61:261220C200,00NTRFREF1\n:62F:C261220USD1200,00"
  let p2_60m = ":20:S2\n:25:ACC\n:28C:00004/002\n:60M:C261220USD1200,00\n:61:261221D50,00NTRFREF2\n:62F:C261221USD1150,00"
  match
    reconcile_statement_chain_texts([wrap_stmt(p1_62f), wrap_stmt(p2_60m)]) {
    Ok(_) =>
      fail("page 1 closing with 62F in a 2-page chain should be rejected")
    Err(InvalidStatementChain(_)) => ()
    Err(e) => fail("unexpected error type: " + e.message())
  }
  match validate_statement_chain_texts([wrap_stmt(p1_62f), wrap_stmt(p2_60m)]) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => assert_true(has_issue(issues, "CHAIN_STRUCTURE", "chain"))
  }
  let p1_ok = ":20:S1\n:25:ACC\n:28C:00004/001\n:60F:C261220USD1000,00\n:61:261220C200,00NTRFREF1\n:62M:C261220USD1200,00"
  let p2_60f = ":20:S2\n:25:ACC\n:28C:00004/002\n:60F:C261220USD1200,00\n:61:261221D50,00NTRFREF2\n:62F:C261221USD1150,00"
  match reconcile_statement_chain_texts([wrap_stmt(p1_ok), wrap_stmt(p2_60f)]) {
    Ok(_) => fail("page 2 opening with 60F should be rejected")
    Err(InvalidStatementChain(_)) => ()
    Err(e) => fail("unexpected error type: " + e.message())
  }
}

///|
test "chain: single page and empty chain" {
  let single = wrap_stmt(
    ":20:S1\n:25:ACC\n:28C:00005/001\n:60F:C261220USD100,00\n:62F:C261220USD100,00",
  )
  match reconcile_statement_chain_texts([single]) {
    Err(e) => fail("unexpected chain error: " + e.message())
    Ok(rep) => {
      assert_eq(rep.pages, 1)
      assert_true(rep.links_ok)
      assert_true(rep.balanced)
    }
  }
  match reconcile_statement_chain_texts([]) {
    Ok(_) => fail("empty chain should be rejected")
    Err(InvalidStatementChain(_)) => ()
    Err(e) => fail("unexpected error type: " + e.message())
  }
  let empty_issues = validate_statement_chain([])
  assert_true(has_issue(empty_issues, "CHAIN_EMPTY", "chain"))
}

///|
test "chain: final closing differs from chain total" {
  let p1 = ":20:S1\n:25:ACC\n:28C:00006/001\n:60F:C261220USD1000,00\n:61:261220C200,00NTRFREF1\n:62M:C261220USD1200,00"
  let p2 = ":20:S2\n:25:ACC\n:28C:00006/002\n:60M:C261220USD1200,00\n:61:261221D50,00NTRFREF2\n:62F:C261221USD1160,00"
  match reconcile_statement_chain_texts([wrap_stmt(p1), wrap_stmt(p2)]) {
    Err(e) => fail("unexpected chain error: " + e.message())
    Ok(rep) => {
      assert_true(rep.links_ok)
      assert_false(rep.balanced)
      assert_eq(rep.difference_scaled, 100000L)
    }
  }
  match validate_statement_chain_texts([wrap_stmt(p1), wrap_stmt(p2)]) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(issues) => {
      assert_true(has_issue(issues, "STATEMENT_NOT_BALANCED", "62F"))
      assert_true(has_issue(issues, "CHAIN_NOT_BALANCED", "62F"))
      assert_false(has_issue(issues, "CHAIN_LINK_MISMATCH", "60M"))
    }
  }
}
