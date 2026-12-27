///|
/// Minimal runnable example. It
/// 1. parses an MT103 and checks the lossless block round-trip,
/// 2. validates the MT103,
/// 3. validates a two-page MT940 chain and reconciles its balances,
/// 4. summarizes both candidate MT->ISO 20022 mapping tables.
fn main {
  let mt103 = "{1:F01BANKCNBJAXXX0000000000}{2:I103BANKDEFFAXXXN}{4:\n" +
    ":20:REF1\n:23B:CRED\n:32A:261221USD1,00\n" +
    ":50K:/12345678\nACME TRADING CO LTD\n:59:/1\nACME\n:71A:SHA\n-}"
  match @moonmt.parse(mt103) {
    Ok(msg) =>
      println(
        "MT103 blocks: " +
        msg.blocks.length().to_string() +
        " round-trip=" +
        (msg.serialize() == mt103).to_string(),
      )
    Err(e) => println("MT103 parse error: " + e.message())
  }
  match @moonmt.validate_text(mt103) {
    Ok(issues) =>
      println("MT103 validation issues: " + issues.length().to_string())
    Err(e) => println("MT103 parse error: " + e.message())
  }
  let page1 = "{1:F01BANKCNBJAXXX0000000000}{2:I940BANKDEFFAXXXN}{4:\n" +
    ":20:STMT1\n:25:ACC\n:28C:00001/001\n" +
    ":60F:C261220USD1000,00\n:61:2612201020C200,00NTRFREF1\n" +
    ":62M:C261220USD1200,00\n-}"
  let page2 = "{1:F01BANKCNBJAXXX0000000000}{2:I940BANKDEFFAXXXN}{4:\n" +
    ":20:STMT2\n:25:ACC\n:28C:00001/002\n" +
    ":60M:C261220USD1200,00\n:61:2612211021D50,00NMSCREF2\n" +
    ":62F:C261221USD1150,00\n-}"
  match @moonmt.validate_statement_text(page1) {
    Ok(issues) =>
      println("MT940 page 1 validation issues: " + issues.length().to_string())
    Err(e) => println("MT940 page 1 parse error: " + e.message())
  }
  match @moonmt.validate_statement_chain_texts([page1, page2]) {
    Ok(issues) =>
      println("MT940 chain validation issues: " + issues.length().to_string())
    Err(e) => println("MT940 chain parse error: " + e.message())
  }
  match @moonmt.reconcile_statement_chain_texts([page1, page2]) {
    Ok(rep) =>
      println(
        "MT940 pages=" +
        rep.pages.to_string() +
        " links_ok=" +
        rep.links_ok.to_string() +
        " balanced=" +
        rep.balanced.to_string() +
        " difference=" +
        @moonmt.format_scaled(rep.difference_scaled),
      )
    Err(e) => println("MT940 reconcile error: " + e.message())
  }
  let pacs = @moonmt.summarize_mapping(@moonmt.mt103_to_pacs008_mapping())
  println(
    "MT103->pacs.008 mapping rows: " +
    pacs.total.to_string() +
    " (direct=" +
    pacs.direct.to_string() +
    ", transform=" +
    pacs.transform.to_string() +
    ", needs_review=" +
    pacs.needs_review.to_string() +
    ")",
  )
  let camt = @moonmt.summarize_mapping(@moonmt.mt940_to_camt053_mapping())
  println(
    "MT940->camt.053 mapping rows: " +
    camt.total.to_string() +
    " (direct=" +
    camt.direct.to_string() +
    ", transform=" +
    camt.transform.to_string() +
    ", needs_review=" +
    camt.needs_review.to_string() +
    ")",
  )
}
