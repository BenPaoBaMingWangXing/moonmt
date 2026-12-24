///|
/// Validate an MT940/MT950 statement message (amounts in the statement currency
/// are checked structurally; no currency-specific decimal rules are applied).
///
/// Checks: required block 1 (length 25) and block 2 (I/O + 3-digit message
/// type 940 or 950), required/duplicate fields, SWIFT format expressions,
/// statement sequence order, balance D/C mark / date / currency / amount,
/// currency consistency across balances, `:61:` line parsing and
/// `opening + movements == closing` reconciliation.
pub fn validate_statement(msg : FinMessage) -> Array[Issue] {
  let issues : Array[Issue] = []
  let fields = match msg.fields() {
    Ok(fs) => fs
    Err(e) => {
      push_issue(issues, "PARSE", "4", e.message())
      return issues
    }
  }
  match msg.block("1") {
    Some(h) =>
      if h.length() != 25 {
        push_issue(
          issues,
          "BASIC_HEADER_LENGTH",
          "1",
          "basic header must be 25 characters, got " + h.length().to_string(),
        )
      }
    None =>
      push_issue(
        issues, "MISSING_REQUIRED", "1", "required block 1 (basic header) is missing",
      )
  }
  match msg.block("2") {
    None =>
      push_issue(
        issues, "MISSING_REQUIRED", "2", "required block 2 (application header) is missing",
      )
    Some(_) =>
      match msg.message_type() {
        Some(t) =>
          if t != "940" && t != "950" {
            push_issue(
              issues,
              "MSG_TYPE_MISMATCH",
              "2",
              "block 2 message type is " + t + ", expected 940 or 950",
            )
          }
        None =>
          push_issue(
            issues, "MSG_TYPE_MISMATCH", "2", "block 2 header is malformed: expected I/O followed by 3 digits",
          )
      }
  }
  let mt = msg.message_type()
  let is_950 = match mt {
    Some(t) => t == "950"
    None => false
  }
  // required / repeat counts for header and balance fields
  let required_1 = ["20", "28C"]
  for tag in required_1 {
    let c = count_tag(fields, tag)
    if c == 0 {
      push_issue(
        issues,
        "MISSING_REQUIRED",
        tag,
        "required field " + tag + " is missing",
      )
    }
    if c > 1 {
      push_issue(
        issues,
        "TOO_MANY",
        tag,
        "field " + tag + " appears " + c.to_string() + " times, at most 1",
      )
    }
  }
  let account_count = count_tag(fields, "25") + count_tag(fields, "25P")
  if account_count == 0 {
    push_issue(
      issues, "MISSING_REQUIRED", "25", "required account identification 25/25P is missing",
    )
  }
  if account_count > 1 {
    push_issue(
      issues,
      "TOO_MANY",
      "25",
      "account identification 25/25P appears " +
      account_count.to_string() +
      " times, at most 1",
    )
  }
  let c21 = count_tag(fields, "21")
  if !is_950 && c21 > 1 {
    push_issue(
      issues,
      "TOO_MANY",
      "21",
      "field 21 appears " + c21.to_string() + " times, at most 1",
    )
  }
  let opening_count = count_tag(fields, "60F") + count_tag(fields, "60M")
  if opening_count == 0 {
    push_issue(
      issues, "MISSING_REQUIRED", "60a", "required opening balance 60F/60M is missing",
    )
  }
  if opening_count > 1 {
    push_issue(
      issues,
      "TOO_MANY",
      "60a",
      "opening balance 60F/60M appears " +
      opening_count.to_string() +
      " times, at most 1",
    )
  }
  let closing_count = count_tag(fields, "62F") + count_tag(fields, "62M")
  if closing_count == 0 {
    push_issue(
      issues, "MISSING_REQUIRED", "62a", "required closing balance 62F/62M is missing",
    )
  }
  if closing_count > 1 {
    push_issue(
      issues,
      "TOO_MANY",
      "62a",
      "closing balance 62F/62M appears " +
      closing_count.to_string() +
      " times, at most 1",
    )
  }
  let c64 = count_tag(fields, "64")
  if c64 > 1 {
    push_issue(
      issues,
      "TOO_MANY",
      "64",
      "field 64 appears " + c64.to_string() + " times, at most 1",
    )
  }
  // per-field format and semantic checks
  let mut stmt_ccy : String? = None
  for f in fields {
    let tag = f.tag
    if tag == "20" {
      check_field_format(f, "16x", issues)
    } else if tag == "21" {
      if is_950 {
        push_issue(
          issues, "UNKNOWN_FIELD", "21", "field 21 is not part of MT950",
        )
      } else {
        check_field_format(f, "16x", issues)
      }
    } else if tag == "25" {
      check_field_format(f, "35x", issues)
    } else if tag == "25P" {
      check_field_format(f, "35x\n4!a2!a2!c[3!c]", issues)
    } else if tag == "28C" {
      check_field_format(f, "5n[/5n]", issues)
    } else if tag == "60F" ||
      tag == "60M" ||
      tag == "62F" ||
      tag == "62M" ||
      tag == "64" ||
      tag == "65" {
      check_balance_field(f, issues)
      if f.value.length() >= 10 {
        let ccy = f.value[7:10].to_owned()
        if is_valid_currency(ccy) {
          match stmt_ccy {
            None => stmt_ccy = Some(ccy)
            Some(prev) =>
              if prev != ccy {
                push_issue(
                  issues,
                  "CURRENCY_MISMATCH",
                  tag,
                  "balance " +
                  tag +
                  " currency " +
                  ccy +
                  " differs from statement currency " +
                  prev,
                )
              }
          }
        }
      }
    } else if tag == "61" {
      match parse_statement_line(f.value) {
        Ok(_) => ()
        Err(_) =>
          push_issue(
            issues, "FORMAT", "61", "field 61 value does not match the supported statement-line layout",
          )
      }
    } else if tag == "86" {
      if is_950 {
        push_issue(
          issues, "UNKNOWN_FIELD", "86", "field 86 is not part of MT950",
        )
      } else if !validate_86_narrative(f.value) {
        push_issue(
          issues, "FORMAT", "86", "field 86 must be at most 6 lines of at most 65 X-charset characters",
        )
      }
    } else {
      push_issue(
        issues,
        "UNKNOWN_FIELD",
        tag,
        "field " + tag + " is not a supported statement field",
      )
    }
  }
  // statement sequence order
  statement_order_issues(fields, issues)
  // balance reconciliation
  match reconcile_statement(msg) {
    Err(_) => ()
    Ok(rep) =>
      if !rep.balanced {
        let closing_tag = match last_field(fields, ["62F", "62M"]) {
          Some(f) => f.tag
          None => "62a"
        }
        let expected = rep.opening_scaled + rep.movements_scaled
        push_issue(
          issues,
          "STATEMENT_NOT_BALANCED",
          closing_tag,
          "closing balance " +
          format_scaled(rep.closing_scaled) +
          " != opening " +
          format_scaled(rep.opening_scaled) +
          " + movements " +
          format_scaled(rep.movements_scaled) +
          " (expected " +
          format_scaled(expected) +
          ", difference " +
          format_scaled(rep.difference_scaled) +
          ")",
        )
      }
  }
  issues
}

///|
/// Field 86 narrative: 1..=6 lines, each at most 65 SWIFT X characters.
/// an empty value is rejected (matches `6*65x` requiring at least one line);
/// blank lines inside a non-empty narrative are allowed (real bank statements
/// keep blank narrative lines).
pub fn validate_86_narrative(value : String) -> Bool {
  if value.length() == 0 {
    return false
  }
  let lines = split_lines(value.to_array())
  if lines.length() > 6 {
    return false
  }
  for line in lines {
    if line.length() > 65 {
      return false
    }
    for c in line.to_array() {
      if !is_x_char(c) {
        return false
      }
    }
  }
  true
}

///|
fn check_field_format(f : Field, spec : String, issues : Array[Issue]) -> Unit {
  match validate_format(f.value, spec) {
    Ok(_) => ()
    Err(_) =>
      push_issue(
        issues,
        "FORMAT",
        f.tag,
        "field " + f.tag + " value does not match format " + spec,
      )
  }
}

///|
fn check_balance_field(f : Field, issues : Array[Issue]) -> Unit {
  let v = f.value
  match validate_format(v, "1!a6!n3!a15d") {
    Err(_) => {
      push_issue(
        issues,
        "FORMAT",
        f.tag,
        "field " + f.tag + " value does not match balance format 1!a6!n3!a15d",
      )
      return
    }
    Ok(_) => ()
  }
  let dc = v[0:1].to_owned()
  if dc != "C" && dc != "D" {
    push_issue(
      issues,
      "INVALID_DC_MARK",
      f.tag,
      "field " + f.tag + " D/C mark must be C or D, got " + dc,
    )
  }
  let date = v[1:7].to_owned()
  if !is_valid_yymmdd(date) {
    push_issue(
      issues,
      "INVALID_DATE",
      f.tag,
      "field " + f.tag + " has an invalid YYMMDD date: " + date,
    )
  }
  let ccy = v[7:10].to_owned()
  if !is_valid_currency(ccy) {
    push_issue(
      issues,
      "INVALID_CURRENCY",
      f.tag,
      "field " + f.tag + " must carry a 3-letter uppercase currency, got " + ccy,
    )
  }
  let amt = v[10:].to_owned()
  match parse_amount_scaled(amt) {
    Ok(_) => ()
    Err(_) =>
      push_issue(
        issues,
        "INVALID_AMOUNT",
        f.tag,
        "field " + f.tag + " has an invalid amount: " + amt,
      )
  }
}

///|
fn header_rank(tag : String) -> Int32 {
  if tag == "20" {
    return 1
  }
  if tag == "21" {
    return 2
  }
  if tag == "25" || tag == "25P" {
    return 3
  }
  if tag == "28C" {
    return 4
  }
  return 0
}

///|
fn statement_order_issues(fields : Array[Field], issues : Array[Issue]) -> Unit {
  // stage: 0 = header, 1 = after opening balance, 2 = after closing balance
  let mut stage = 0
  let mut rank = 0
  let mut seen_61 = false
  let mut seen_64 = false
  let mut seen_65 = false
  for f in fields {
    let tag = f.tag
    let r = header_rank(tag)
    if r > 0 {
      if stage != 0 || r < rank {
        push_issue(
          issues,
          "OUT_OF_ORDER",
          tag,
          "field " + tag + " is out of the statement sequence order",
        )
      } else {
        rank = r
      }
    } else if tag == "60F" || tag == "60M" {
      if stage != 0 {
        push_issue(
          issues,
          "OUT_OF_ORDER",
          tag,
          "field " + tag + " is out of the statement sequence order",
        )
      } else {
        stage = 1
      }
    } else if tag == "61" {
      if stage != 1 {
        push_issue(
          issues, "OUT_OF_ORDER", tag, "field 61 is out of the statement sequence order",
        )
      } else {
        seen_61 = true
      }
    } else if tag == "86" {
      if !((stage == 1 && seen_61) || stage == 2) {
        push_issue(
          issues, "OUT_OF_ORDER", "86", "field 86 must follow a 61 statement line or appear after the closing balance",
        )
      }
    } else if tag == "62F" || tag == "62M" {
      if stage != 1 {
        push_issue(
          issues,
          "OUT_OF_ORDER",
          tag,
          "field " + tag + " is out of the statement sequence order",
        )
      } else {
        stage = 2
      }
    } else if tag == "64" {
      if stage != 2 || seen_64 || seen_65 {
        push_issue(
          issues, "OUT_OF_ORDER", "64", "field 64 must appear once after the closing balance and before any 65",
        )
      } else {
        seen_64 = true
      }
    } else if tag == "65" {
      if stage != 2 {
        push_issue(
          issues, "OUT_OF_ORDER", "65", "field 65 must appear after the closing balance",
        )
      }
      seen_65 = true
    } else {

    }
  }
}

///|
/// Alias of `validate_statement` for MT940.
pub fn validate_mt940(msg : FinMessage) -> Array[Issue] {
  validate_statement(msg)
}

///|
/// Alias of `validate_statement` for MT950.
pub fn validate_mt950(msg : FinMessage) -> Array[Issue] {
  validate_statement(msg)
}

///|
/// Parse and validate an MT940/MT950 text.
pub fn validate_statement_text(input : String) -> Result[Array[Issue], MtError] {
  match parse(input) {
    Err(e) => Err(e)
    Ok(msg) => Ok(validate_statement(msg))
  }
}

///|
/// Validate a multi-page statement chain: per-page rules plus chain rules
/// (`CHAIN_EMPTY`, `CHAIN_STRUCTURE`, `CHAIN_LINK_MISMATCH`,
/// `CHAIN_NOT_BALANCED`). Per-page issue messages are prefixed with `page N: `.
pub fn validate_statement_chain(msgs : Array[FinMessage]) -> Array[Issue] {
  let issues : Array[Issue] = []
  if msgs.length() == 0 {
    push_issue(
      issues, "CHAIN_EMPTY", "chain", "statement chain has no messages",
    )
    return issues
  }
  let mut idx = 0
  while idx < msgs.length() {
    let page_issues = validate_statement(msgs[idx])
    for iss in page_issues {
      push_issue(
        issues,
        iss.code,
        iss.tag,
        "page " + (idx + 1).to_string() + ": " + iss.message,
      )
    }
    idx = idx + 1
  }
  match reconcile_statement_chain(msgs) {
    Err(InvalidStatementChain(msg)) =>
      push_issue(issues, "CHAIN_STRUCTURE", "chain", msg)
    Err(_) => ()
    Ok(rep) => {
      if !rep.links_ok {
        push_issue(
          issues, "CHAIN_LINK_MISMATCH", "60M", "a 60M opening balance or currency differs from the previous 62M closing balance",
        )
      }
      if rep.difference_scaled != 0L {
        push_issue(
          issues,
          "CHAIN_NOT_BALANCED",
          "62F",
          "first opening + all movements != last closing (difference " +
          format_scaled(rep.difference_scaled) +
          ")",
        )
      }
    }
  }
  issues
}

///|
/// Parse each text and validate the resulting statement chain.
pub fn validate_statement_chain_texts(
  texts : Array[String],
) -> Result[Array[Issue], MtError] {
  let msgs : Array[FinMessage] = []
  for t in texts {
    match parse(t) {
      Ok(m) => msgs.push(m)
      Err(e) => return Err(e)
    }
  }
  Ok(validate_statement_chain(msgs))
}
