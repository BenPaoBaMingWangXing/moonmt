///|
/// Scale used for exact statement arithmetic: every amount is stored as Int64
/// in units of 1/10000 (four decimal places).
pub const AMOUNT_SCALE : Int64 = 10000L

///|
/// Parse a SWIFT amount (digits with at most one comma, 1..=15 characters, up
/// to four fractional digits, at most 14 integer digits) into an Int64 scaled
/// by `AMOUNT_SCALE`.
pub fn parse_amount_scaled(s : String) -> Result[Int64, MtError] {
  if !is_valid_amount(s) {
    return Err(InvalidAmount(s))
  }
  let cs = s.to_array()
  let mut int_digits = 0
  let mut frac_len = 0
  let mut seen_comma = false
  let mut int_val : Int64 = 0L
  let mut frac_val : Int64 = 0L
  for c in cs {
    if c == ',' {
      seen_comma = true
    } else if !seen_comma {
      int_digits = int_digits + 1
      int_val = int_val * 10L + Int64::from_int(c.to_int() - 48)
    } else {
      frac_len = frac_len + 1
      frac_val = frac_val * 10L + Int64::from_int(c.to_int() - 48)
    }
  }
  if int_digits > 14 || frac_len > 4 {
    return Err(InvalidAmount(s))
  }
  let mut pad = frac_len
  while pad < 4 {
    frac_val = frac_val * 10L
    pad = pad + 1
  }
  Ok(int_val * AMOUNT_SCALE + frac_val)
}

///|
fn pad4(v : Int64) -> String {
  let s = v.to_string()
  let mut out = ""
  let mut k = s.length()
  while k < 4 {
    out = out + "0"
    k = k + 1
  }
  out + s
}

///|
/// Format a scaled amount as a plain decimal string with four fractional digits
/// (e.g. `-250.5000`).
pub fn format_scaled(v : Int64) -> String {
  let neg = v < 0L
  let av = if neg { -v } else { v }
  let body = (av / AMOUNT_SCALE).to_string() + "." + pad4(av % AMOUNT_SCALE)
  if neg {
    "-" + body
  } else {
    body
  }
}

///|
/// A statement balance: D/C mark, YYMMDD date, 3-letter currency, amount text.
pub struct Balance {
  dc : String
  date : String
  currency : String
  amount : String
} derive(Eq, Debug)

///|
pub extend Balance with Eq::{not_equal, equal}

///|
pub extend Balance with @debug.Debug::{to_repr}

///|
/// Parse a balance field value in `1!a6!n3!a15d` form, e.g. `C261220USD10000,00`.
pub fn parse_balance_value(value : String) -> Result[Balance, MtError] {
  match validate_format(value, "1!a6!n3!a15d") {
    Err(e) => Err(e)
    Ok(_) => {
      let dc = value[0:1].to_owned()
      let date = value[1:7].to_owned()
      let ccy = value[7:10].to_owned()
      let amt = value[10:].to_owned()
      if dc != "C" && dc != "D" {
        return Err(FormatMismatch(value, "balance D/C mark C or D"))
      }
      if !is_valid_yymmdd(date) {
        return Err(FormatMismatch(value, "balance date YYMMDD"))
      }
      if !is_valid_currency(ccy) {
        return Err(FormatMismatch(value, "balance currency"))
      }
      match parse_amount_scaled(amt) {
        Err(e) => Err(e)
        Ok(_) => Ok({ dc, date, currency: ccy, amount: amt, })
      }
    }
  }
}

///|
/// Signed value of the balance: credit (`C`) positive, debit (`D`) negative.
pub fn Balance::signed_scaled(self : Balance) -> Result[Int64, MtError] {
  match parse_amount_scaled(self.amount) {
    Err(e) => Err(e)
    Ok(v) => if self.dc == "D" { Ok(-v) } else { Ok(v) }
  }
}

///|
fn is_valid_mmdd(s : String) -> Bool {
  if s.length() != 4 {
    return false
  }
  let cs = s.to_array()
  for c in cs {
    if !c.is_ascii_digit() {
      return false
    }
  }
  let mm = digits_at(cs, 0, 2)
  let dd = digits_at(cs, 2, 2)
  mm >= 1 && mm <= 12 && dd >= 1 && dd <= 31
}

///|
/// Fields of a parsed MT940/MT950 statement line (`:61:`).
pub struct StatementLine {
  value_date : String
  entry_date : String?
  dc_mark : String
  funds_code : String?
  amount : String
  tx_type : String
  customer_ref : String
  bank_ref : String?
} derive(Eq, Debug)

///|
pub extend StatementLine with Eq::{not_equal, equal}

///|
pub extend StatementLine with Debug::{to_repr}

///|
fn stmt_err(value : String) -> Result[StatementLine, MtError] {
  Err(InvalidStatementLine(value))
}

///|
/// Parse a `:61:` statement line with the layout used in this project:
/// `6!n [4!n] (C|D|RC|RD) [1!a funds code] 15d 1!a3!c 16x [34x]`.
///
/// Heuristic that callers should know about: the remaining reference text is
/// split after 16 characters (customer reference, bank reference). This accepts
/// the common `REF//BANKREF` style and fits the 16x/34x limits; it is not a
/// full SWIFT validation of the reference sub-fields.
pub fn parse_statement_line(value : String) -> Result[StatementLine, MtError] {
  let cs = value.to_array()
  let n = cs.length()
  if n < 6 {
    return stmt_err(value)
  }
  let mut k = 0
  while k < 6 {
    if !cs[k].is_ascii_digit() {
      return stmt_err(value)
    }
    k = k + 1
  }
  let value_date = value[0:6].to_owned()
  if !is_valid_yymmdd(value_date) {
    return stmt_err(value)
  }
  let mut i = 6
  let mut entry_date : String? = None
  if i + 4 <= n &&
    cs[i].is_ascii_digit() &&
    cs[i + 1].is_ascii_digit() &&
    cs[i + 2].is_ascii_digit() &&
    cs[i + 3].is_ascii_digit() {
    let ed = value[i:i + 4].to_owned()
    if !is_valid_mmdd(ed) {
      return stmt_err(value)
    }
    entry_date = Some(ed)
    i = i + 4
  }
  let mut dc_mark = ""
  if i < n && cs[i] == 'R' {
    if i + 1 < n && (cs[i + 1] == 'C' || cs[i + 1] == 'D') {
      dc_mark = value[i:i + 2].to_owned()
      i = i + 2
    } else {
      return stmt_err(value)
    }
  } else if i < n && (cs[i] == 'C' || cs[i] == 'D') {
    dc_mark = value[i:i + 1].to_owned()
    i = i + 1
  } else {
    return stmt_err(value)
  }
  let mut funds_code : String? = None
  if i < n && cs[i].is_ascii_alphabetic() {
    funds_code = Some(value[i:i + 1].to_owned())
    i = i + 1
  }
  let amt_start = i
  while i < n && (cs[i].is_ascii_digit() || cs[i] == ',') {
    i = i + 1
  }
  if i == amt_start {
    return stmt_err(value)
  }
  let amount = value[amt_start:i].to_owned()
  match parse_amount_scaled(amount) {
    Err(_) => return stmt_err(value)
    Ok(_) => ()
  }
  if i + 4 > n || !cs[i].is_ascii_alphabetic() {
    return stmt_err(value)
  }
  let mut t = 1
  while t < 4 {
    if !(cs[i + t].is_ascii_alphabetic() || cs[i + t].is_ascii_digit()) {
      return stmt_err(value)
    }
    t = t + 1
  }
  let tx_type = value[i:i + 4].to_owned()
  i = i + 4
  if i >= n {
    return stmt_err(value)
  }
  let refs = value[i:].to_owned()
  let rn = refs.length()
  let cust_len = if rn <= 16 { rn } else { 16 }
  let customer_ref = refs[0:cust_len].to_owned()
  let bank_ref = if rn > 16 { Some(refs[16:].to_owned()) } else { None }
  match validate_format(customer_ref, "16x") {
    Err(_) => return stmt_err(value)
    Ok(_) => ()
  }
  match bank_ref {
    Some(b) =>
      match validate_format(b, "34x") {
        Err(_) => return stmt_err(value)
        Ok(_) => ()
      }
    None => ()
  }
  Ok({
    value_date,
    entry_date,
    dc_mark,
    funds_code,
    amount,
    tx_type,
    customer_ref,
    bank_ref,
  })
}

///|
/// Signed movement of a statement line: `C`/`RD` add, `D`/`RC` subtract.
pub fn StatementLine::signed_scaled(
  self : StatementLine,
) -> Result[Int64, MtError] {
  match parse_amount_scaled(self.amount) {
    Err(e) => Err(e)
    Ok(v) =>
      if self.dc_mark == "C" || self.dc_mark == "RD" {
        Ok(v)
      } else if self.dc_mark == "D" || self.dc_mark == "RC" {
        Ok(-v)
      } else {
        Err(InvalidStatementLine(self.amount))
      }
  }
}

///|
/// Result of reconciling an MT940/MT950 statement.
pub struct StatementReport {
  currency : String
  opening_scaled : Int64
  closing_scaled : Int64
  movements_scaled : Int64
  entry_count : Int32
  difference_scaled : Int64
  balanced : Bool
} derive(Eq, Debug)

///|
pub extend StatementReport with Eq::{not_equal, equal}

///|
pub extend StatementReport with Debug::{to_repr}

///|
fn first_field(fields : Array[Field], tags : Array[String]) -> Field? {
  for f in fields {
    if tags.contains(f.tag) {
      return Some(f)
    }
  }
  None
}

///|
fn last_field(fields : Array[Field], tags : Array[String]) -> Field? {
  let mut found : Field? = None
  for f in fields {
    if tags.contains(f.tag) {
      found = Some(f)
    }
  }
  found
}

///|
/// Reconcile a statement message: `opening + sum(:61: movements) == closing`.
///
/// Opening balance is the first `60F`/`60M`; closing balance is the last
/// `62F`/`62M`. Returns the report even when `balanced` is false, so callers can
/// show the difference. Structural errors (no opening/closing, unparsable
/// balance or line) come back as `Err`.
pub fn reconcile_statement(
  msg : FinMessage,
) -> Result[StatementReport, MtError] {
  let fields = match msg.fields() {
    Ok(fs) => fs
    Err(e) => return Err(e)
  }
  let opening_f = match first_field(fields, ["60F", "60M"]) {
    Some(f) => f
    None => return Err(MissingStatementBalance("opening 60F/60M"))
  }
  let closing_f = match last_field(fields, ["62F", "62M"]) {
    Some(f) => f
    None => return Err(MissingStatementBalance("closing 62F/62M"))
  }
  let opening = match parse_balance_value(opening_f.value) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let closing = match parse_balance_value(closing_f.value) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let opening_signed = match opening.signed_scaled() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let closing_signed = match closing.signed_scaled() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut movements : Int64 = 0L
  let mut entries = 0
  for f in fields {
    if f.tag == "61" {
      let line = match parse_statement_line(f.value) {
        Ok(l) => l
        Err(e) => return Err(e)
      }
      let signed = match line.signed_scaled() {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      movements = movements + signed
      entries = entries + 1
    }
  }
  let expected = opening_signed + movements
  let diff = closing_signed - expected
  Ok({
    currency: closing.currency,
    opening_scaled: opening_signed,
    closing_scaled: closing_signed,
    movements_scaled: movements,
    entry_count: entries,
    difference_scaled: diff,
    balanced: diff == 0L,
  })
}
