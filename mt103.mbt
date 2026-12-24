///|
/// One validation finding for an MT103 message. `code` is stable ASCII so it
/// can be asserted in tests or mapped to CI output; `tag` is the field tag or
/// pseudo-tag (`"1"`, `"2"`, `"4"`).
#derive(Eq, Debug)
pub struct Issue {
  code : String
  tag : String
  message : String
}

///|
pub extend Issue with Eq::{not_equal, equal}

///|
pub extend Issue with @debug.Debug::{to_repr}

///|
/// Field table entry for the supported MT103 subset.
#derive(Eq, Debug)
pub struct FieldSpec {
  tag : String
  format : String
  min : Int32
  max : Int32
  order : Int32
}

///|
pub extend FieldSpec with Eq::{not_equal, equal}

///|
pub extend FieldSpec with @debug.Debug::{to_repr}

///|
/// The supported MT103 field table: tag, format expression, min/max occurrences and
/// the SWIFT sequence order. `format == ""` means "presence only".
///
/// Scope note: this table intentionally covers the common customer-transfer
/// fields only; options such as 23E, 26T, 50A/50F, 53B, 57D, 59A, 71B, 77T are
/// reported as UNKNOWN_FIELD until they get their own reviewed spec entries.
pub fn mt103_specs() -> Array[FieldSpec] {
  // Option A institution fields (52A/53A/54A/56A/57A): optional party
  // identifier line (`[/1!a][/34x]`, matched as `/` + up to 34 X-chars)
  // followed by the BIC on the next line.
  let bic = "[/34x\n]4!a2!a2!c[3!c]"
  let party = "[/34x\n]4*35x"
  let specs : Array[FieldSpec] = [
    { tag: "20", format: "16x", min: 1, max: 1, order: 1, },
    { tag: "21", format: "16x", min: 0, max: 1, order: 2, },
    { tag: "23B", format: "4!c", min: 1, max: 1, order: 3, },
    { tag: "32A", format: "6!n3!a15d", min: 1, max: 1, order: 4, },
    { tag: "33B", format: "3!a15d", min: 0, max: 1, order: 5, },
    { tag: "50K", format: party, min: 0, max: 1, order: 6, },
    { tag: "52A", format: bic, min: 0, max: 1, order: 7, },
    { tag: "53A", format: bic, min: 0, max: 1, order: 8, },
    { tag: "54A", format: bic, min: 0, max: 1, order: 9, },
    { tag: "56A", format: bic, min: 0, max: 1, order: 10, },
    { tag: "57A", format: bic, min: 0, max: 1, order: 11, },
    { tag: "59", format: party, min: 1, max: 1, order: 12, },
    { tag: "70", format: "4*35x", min: 0, max: 1, order: 13, },
    { tag: "71A", format: "3!a", min: 1, max: 1, order: 14, },
    { tag: "71F", format: "3!a15d", min: 0, max: 2, order: 15, },
    { tag: "72", format: "6*35x", min: 0, max: 1, order: 16, },
    { tag: "77B", format: "3*35x", min: 0, max: 1, order: 17, },
  ]
  specs
}

///|
fn find_spec(specs : Array[FieldSpec], tag : String) -> FieldSpec? {
  for s in specs {
    if s.tag == tag {
      return Some(s)
    }
  }
  None
}

///|
fn digits_at(cs : Array[Char], start : Int32, len : Int32) -> Int32 {
  let mut v = 0
  let mut i = 0
  while i < len {
    v = v * 10 + (cs[start + i].to_int() - 48)
    i = i + 1
  }
  v
}

///|
/// True when `s` is a valid 6-digit YYMMDD calendar date (leap years use 2000+YY).
pub fn is_valid_yymmdd(s : String) -> Bool {
  if s.length() != 6 {
    return false
  }
  let cs = s.to_array()
  for c in cs {
    if !c.is_ascii_digit() {
      return false
    }
  }
  let yy = digits_at(cs, 0, 2)
  let mm = digits_at(cs, 2, 2)
  let dd = digits_at(cs, 4, 2)
  if mm < 1 || mm > 12 {
    return false
  }
  let year = 2000 + yy
  let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
  let days = match mm {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if leap { 29 } else { 28 }
    _ => 0
  }
  dd >= 1 && dd <= days
}

///|
/// True when `s` is a SWIFT amount within the exact fixed-point domain used by
/// this library: 1..=15 characters, digits with at most one comma, starting
/// with a digit, 1..=14 integer digits and at most 4 fractional digits. A
/// trailing comma (`0,`) is allowed because real statement balances use it for
/// zero fractional digits.
pub fn is_valid_amount(s : String) -> Bool {
  let cs = s.to_array()
  let len = cs.length()
  if len < 1 || len > 15 {
    return false
  }
  if !cs[0].is_ascii_digit() {
    return false
  }
  let mut commas = 0
  let mut int_digits = 0
  let mut frac_digits = 0
  let mut seen_comma = false
  for c in cs {
    if c == ',' {
      commas = commas + 1
      seen_comma = true
    } else if !c.is_ascii_digit() {
      return false
    } else if seen_comma {
      frac_digits = frac_digits + 1
    } else {
      int_digits = int_digits + 1
    }
  }
  commas <= 1 && int_digits <= 14 && frac_digits <= 4
}

///|
/// True when `s` is a 3-letter uppercase ASCII currency code (ISO 4217 list
/// membership is not enforced).
pub fn is_valid_currency(s : String) -> Bool {
  let cs = s.to_array()
  if cs.length() != 3 {
    return false
  }
  for c in cs {
    if !c.is_ascii_uppercase() {
      return false
    }
  }
  true
}

///|
/// True when `s` is one of the SWIFT 71A charge codes: OUR, SHA, BEN.
pub fn is_charges_code(s : String) -> Bool {
  s == "OUR" || s == "SHA" || s == "BEN"
}

///|
fn push_issue(
  issues : Array[Issue],
  code : String,
  tag : String,
  message : String,
) -> Unit {
  issues.push({ code, tag, message, })
}

///|
fn check_date(value : String, tag : String, issues : Array[Issue]) -> Unit {
  if !is_valid_yymmdd(value) {
    push_issue(
      issues,
      "INVALID_DATE",
      tag,
      "field " + tag + " has an invalid YYMMDD date: " + value,
    )
  }
}

///|
fn check_currency(value : String, tag : String, issues : Array[Issue]) -> Unit {
  if !is_valid_currency(value) {
    push_issue(
      issues,
      "INVALID_CURRENCY",
      tag,
      "field " +
      tag +
      " must carry a 3-letter uppercase currency, got: " +
      value,
    )
  }
}

///|
fn check_amount(value : String, tag : String, issues : Array[Issue]) -> Unit {
  if !is_valid_amount(value) {
    push_issue(
      issues,
      "INVALID_AMOUNT",
      tag,
      "field " + tag + " has an invalid amount: " + value,
    )
  }
}

///|
fn check_field_semantics(f : Field, issues : Array[Issue]) -> Unit {
  let v = f.value
  if f.tag == "32A" {
    if v.length() >= 10 {
      check_date(v[0:6].to_owned(), f.tag, issues)
      check_currency(v[6:9].to_owned(), f.tag, issues)
      check_amount(v[9:].to_owned(), f.tag, issues)
    }
  } else if f.tag == "33B" || f.tag == "71F" {
    if v.length() >= 4 {
      check_currency(v[0:3].to_owned(), f.tag, issues)
      check_amount(v[3:].to_owned(), f.tag, issues)
    }
  } else if f.tag == "71A" {
    if !is_charges_code(v) {
      push_issue(
        issues,
        "INVALID_CHARGES_CODE",
        f.tag,
        "field 71A must be OUR, SHA or BEN, got: " + v,
      )
    }
  } else {
    ()
  }
}

///|
/// Validate an MT103 message against the supported rule set.
///
/// Checks performed: required block 1 (length 25) and block 2 (I/O + 3-digit
/// message type 103), required fields and repeat limits (including one 50a),
/// unknown fields, SWIFT format expressions, field sequence order,
/// 32A/33B/71F date/currency/amount, 71A charge code. Returns an empty array
/// when the message is valid.
pub fn validate_mt103(msg : FinMessage) -> Array[Issue] {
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
        Some(mt) =>
          if mt != "103" {
            push_issue(
              issues,
              "MSG_TYPE_MISMATCH",
              "2",
              "block 2 message type is " + mt + ", expected 103",
            )
          }
        None =>
          push_issue(
            issues, "MSG_TYPE_MISMATCH", "2", "block 2 header is malformed: expected I/O followed by 3 digits",
          )
      }
  }
  let specs = mt103_specs()
  for spec in specs {
    let cnt = count_tag(fields, spec.tag)
    if cnt < spec.min {
      push_issue(
        issues,
        "MISSING_REQUIRED",
        spec.tag,
        "required field " + spec.tag + " is missing",
      )
    }
    if cnt > spec.max {
      push_issue(
        issues,
        "TOO_MANY",
        spec.tag,
        "field " +
        spec.tag +
        " appears " +
        cnt.to_string() +
        " times, at most " +
        spec.max.to_string(),
      )
    }
  }
  let ordering_count = count_tag(fields, "50A") +
    count_tag(fields, "50F") +
    count_tag(fields, "50K")
  if ordering_count == 0 {
    push_issue(
      issues, "MISSING_REQUIRED", "50a", "required ordering customer 50a (50A/50F/50K) is missing; only 50K is modelled",
    )
  } else if ordering_count > 1 {
    push_issue(
      issues,
      "TOO_MANY",
      "50a",
      "ordering customer 50a appears " +
      ordering_count.to_string() +
      " times, at most 1",
    )
  }
  let mut last_order = 0
  for f in fields {
    match find_spec(specs, f.tag) {
      None =>
        push_issue(
          issues,
          "UNKNOWN_FIELD",
          f.tag,
          "field " + f.tag + " is not in the supported MT103 table",
        )
      Some(spec) => {
        if spec.order < last_order {
          push_issue(
            issues,
            "OUT_OF_ORDER",
            f.tag,
            "field " + f.tag + " is out of the MT103 sequence order",
          )
        } else {
          last_order = spec.order
        }
        if spec.format != "" {
          match validate_format(f.value, spec.format) {
            Ok(_) => ()
            Err(_) =>
              push_issue(
                issues,
                "FORMAT",
                f.tag,
                "field " + f.tag + " value does not match format " + spec.format,
              )
          }
        }
        check_field_semantics(f, issues)
      }
    }
  }
  issues
}

///|
/// Parse `input` and validate it as MT103. Parse errors stay in `Err`; rule
/// violations come back as an `Ok` issue list.
pub fn validate_text(input : String) -> Result[Array[Issue], MtError] {
  match parse(input) {
    Err(e) => Err(e)
    Ok(msg) => Ok(validate_mt103(msg))
  }
}
