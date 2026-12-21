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
  supplementary : String?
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
/// Drop trailing empty lines produced by split_lines on a multi-line value.
fn split_field_lines(value : String) -> Array[String] {
  let lines = split_lines(value.to_array())
  let mut n = lines.length()
  while n > 1 && lines[n - 1] == "" {
    n = n - 1
  }
  let out : Array[String] = []
  let mut i = 0
  while i < n {
    out.push(lines[i])
    i = i + 1
  }
  out
}

///|
/// Parse a `:61:` statement line following the component layout documented in
/// Prowide Core `Field61` (Apache-2.0, SRU2025):
/// `6!n [4!n] (C|D|RC|RD|EC|ED) [1!a funds code] 15d 1!a3!c [16x][//34x] [CRLF 34x]`.
///
/// - value date (6 digits) and optional entry date (4 digits MMDD) are the
///   leading numeric prefix;
/// - the D/C mark is the run of non-digit/non-comma characters before the
///   amount: `RC`/`RD`/`EC`/`ED` are two characters, `C`/`D` one character,
///   the rest (if any) is the optional funds code;
/// - the reference is split on the first `//`: left is the customer reference
///   (`16x`), right is the account-servicing-institution reference (`34x`);
/// - a second physical line (joined by `\n`) is the optional `34x`
///   supplementary details.
pub fn parse_statement_line(value : String) -> Result[StatementLine, MtError] {
  let lines = split_field_lines(value)
  if lines.length() == 0 || lines.length() > 2 {
    return stmt_err(value)
  }
  let main = lines[0]
  let cs = main.to_array()
  let n = cs.length()
  let mut i = 0
  while i < n && cs[i].is_ascii_digit() {
    i = i + 1
  }
  if i != 6 && i != 10 {
    return stmt_err(value)
  }
  let value_date = main[0:6].to_owned()
  if !is_valid_yymmdd(value_date) {
    return stmt_err(value)
  }
  let mut entry_date : String? = None
  if i == 10 {
    let ed = main[6:10].to_owned()
    if !is_valid_mmdd(ed) {
      return stmt_err(value)
    }
    entry_date = Some(ed)
  }
  let c34_start = i
  while i < n && !(cs[i].is_ascii_digit() || cs[i] == ',') {
    i = i + 1
  }
  if i == c34_start {
    return stmt_err(value)
  }
  let c34 = main[c34_start:i].to_owned()
  let c34cs = c34.to_array()
  let mut dc_mark = ""
  let mut funds_start = 1
  let first = c34cs[0]
  if first == 'R' || first == 'E' {
    if c34cs.length() < 2 || (c34cs[1] != 'C' && c34cs[1] != 'D') {
      return stmt_err(value)
    }
    dc_mark = c34[0:2].to_owned()
    funds_start = 2
  } else if first == 'C' || first == 'D' {
    dc_mark = c34[0:1].to_owned()
  } else {
    return stmt_err(value)
  }
  let mut funds_code : String? = None
  if c34cs.length() > funds_start {
    let funds = c34[funds_start:].to_owned()
    match validate_format(funds, "1!a") {
      Err(_) => return stmt_err(value)
      Ok(_) => funds_code = Some(funds)
    }
  }
  let amt_start = i
  while i < n && (cs[i].is_ascii_digit() || cs[i] == ',') {
    i = i + 1
  }
  if i == amt_start {
    return stmt_err(value)
  }
  let amount = main[amt_start:i].to_owned()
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
  let tx_type = main[i:i + 4].to_owned()
  i = i + 4
  let refs = main[i:].to_owned()
  if refs.length() == 0 {
    return stmt_err(value)
  }
  let mut customer_ref = ""
  let mut bank_ref : String? = None
  match refs.find("//") {
    Some(pos) => {
      customer_ref = refs[0:pos].to_owned()
      let right = refs[pos + 2:].to_owned()
      if right.length() > 0 {
        match validate_format(right, "34x") {
          Err(_) => return stmt_err(value)
          Ok(_) => bank_ref = Some(right)
        }
      }
    }
    None => customer_ref = refs
  }
  if customer_ref.length() == 0 {
    return stmt_err(value)
  }
  match validate_format(customer_ref, "16x") {
    Err(_) => return stmt_err(value)
    Ok(_) => ()
  }
  let mut supplementary : String? = None
  if lines.length() == 2 {
    let sup = lines[1]
    match validate_format(sup, "34x") {
      Err(_) => return stmt_err(value)
      Ok(_) => supplementary = Some(sup)
    }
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
    supplementary,
  })
}

///|
/// Signed movement of a statement line: `C`/`RD`/`EC` add, `D`/`RC`/`ED` subtract.
pub fn StatementLine::signed_scaled(
  self : StatementLine,
) -> Result[Int64, MtError] {
  match parse_amount_scaled(self.amount) {
    Err(e) => Err(e)
    Ok(v) =>
      if self.dc_mark == "C" || self.dc_mark == "RD" || self.dc_mark == "EC" {
        Ok(v)
      } else if self.dc_mark == "D" ||
        self.dc_mark == "RC" ||
        self.dc_mark == "ED" {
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

///|
/// Result of reconciling a multi-page statement chain (60F/62M -> 60M/62M ->
/// ... -> 60M/62F).
pub struct ChainReport {
  pages : Int32
  currency : String
  opening_scaled : Int64
  closing_scaled : Int64
  movements_scaled : Int64
  entry_count : Int32
  difference_scaled : Int64
  links_ok : Bool
  balanced : Bool
} derive(Eq, Debug)

///|
pub extend ChainReport with Eq::{not_equal, equal}

///|
pub extend ChainReport with @debug.Debug::{to_repr}

///|
/// Reconcile a multi-page statement sent as several messages.
///
/// Shape: page 1 opens with `60F`; every page except the last closes with
/// `62M`; every page after the first opens with `60M`; the last page closes
/// with `62F`. Each `60M` opening must equal the previous `62M` closing
/// (`links_ok`), and `first opening + all movements == last closing`
/// (`balanced`). Structural violations return `Err(InvalidStatementChain(..))`.
pub fn reconcile_statement_chain(
  msgs : Array[FinMessage],
) -> Result[ChainReport, MtError] {
  let pages = msgs.length()
  if pages == 0 {
    return Err(InvalidStatementChain("empty statement chain"))
  }
  let mut links_ok = true
  let mut movements : Int64 = 0L
  let mut entries = 0
  let mut first_opening : Int64 = 0L
  let mut last_closing : Int64 = 0L
  let mut currency = ""
  let mut prev_closing : Int64? = None
  let mut prev_currency = ""
  let mut idx = 0
  while idx < pages {
    let msg = msgs[idx]
    let fields = match msg.fields() {
      Ok(fs) => fs
      Err(e) => return Err(e)
    }
    let expected_open = if idx == 0 { "60F" } else { "60M" }
    let expected_close = if idx == pages - 1 { "62F" } else { "62M" }
    let open_tag = match first_field(fields, ["60F", "60M"]) {
      Some(f) => f.tag
      None => return Err(MissingStatementBalance("opening 60F/60M"))
    }
    let close_tag = match last_field(fields, ["62F", "62M"]) {
      Some(f) => f.tag
      None => return Err(MissingStatementBalance("closing 62F/62M"))
    }
    if open_tag != expected_open {
      return Err(
        InvalidStatementChain(
          "page " +
          (idx + 1).to_string() +
          " must open with " +
          expected_open +
          ", got " +
          open_tag,
        ),
      )
    }
    if close_tag != expected_close {
      return Err(
        InvalidStatementChain(
          "page " +
          (idx + 1).to_string() +
          " must close with " +
          expected_close +
          ", got " +
          close_tag,
        ),
      )
    }
    let rep = match reconcile_statement(msg) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    if idx == 0 {
      first_opening = rep.opening_scaled
    } else {
      match prev_closing {
        Some(pc) =>
          if pc != rep.opening_scaled || prev_currency != rep.currency {
            links_ok = false
          }
        None => links_ok = false
      }
    }
    prev_closing = Some(rep.closing_scaled)
    prev_currency = rep.currency
    last_closing = rep.closing_scaled
    currency = rep.currency
    movements = movements + rep.movements_scaled
    entries = entries + rep.entry_count
    idx = idx + 1
  }
  let expected = first_opening + movements
  let diff = last_closing - expected
  Ok({
    pages,
    currency,
    opening_scaled: first_opening,
    closing_scaled: last_closing,
    movements_scaled: movements,
    entry_count: entries,
    difference_scaled: diff,
    links_ok,
    balanced: links_ok && diff == 0L,
  })
}

///|
/// Parse every text in `texts` and reconcile them as one statement chain.
pub fn reconcile_statement_chain_texts(
  texts : Array[String],
) -> Result[ChainReport, MtError] {
  let msgs : Array[FinMessage] = []
  for t in texts {
    match parse(t) {
      Ok(m) => msgs.push(m)
      Err(e) => return Err(e)
    }
  }
  reconcile_statement_chain(msgs)
}
