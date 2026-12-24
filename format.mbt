///|
/// A node of a SWIFT field-format expression such as `6!n3!a15d`,
/// `4!c[/30x]`, or `4*35x`.
///
/// Notation supported:
/// - `n` digits, `a` ASCII letters, `c` ASCII letters/digits,
///   `x` SWIFT X character set (plus `\n` for narrative fields), `d` digits or `,`
/// - `N!k` = exactly N characters of kind k; `Nk` = 1..=N characters of kind k
/// - `[ ... ]` = optional group (omit or match the enclosed elements)
/// - `N*<spec>` = 1..=N lines separated by `\n`, each matching `<spec>` (must be last)
#derive(Eq, Debug)
pub enum FmtNode {
  Lit(Char)
  Rep(Char, Int32, Int32)
  Opt(Array[FmtNode])
  Seq(Array[FmtNode])
  Lines(Int32, Array[FmtNode])
}

///|
pub extend FmtNode with Eq::{not_equal, equal}

///|
pub extend FmtNode with @debug.Debug::{to_repr}

///|
fn is_fmt_kind(c : Char) -> Bool {
  c == 'n' || c == 'a' || c == 'c' || c == 'x' || c == 'd'
}

///|
/// SWIFT X character set: alphanumerics plus `/-?:().,'+ `. Line feeds
/// are not part of `x`; multi-line fields are matched line-by-line via `N*35x`.
pub fn is_x_char(c : Char) -> Bool {
  if c.is_ascii_digit() || c.is_ascii_alphabetic() {
    return true
  }
  "/-?:().,'+ ".contains_char(c)
}

///|
fn char_allowed(kind : Char, c : Char) -> Bool {
  match kind {
    'n' => c.is_ascii_digit()
    'a' => c.is_ascii_uppercase()
    'c' => c.is_ascii_uppercase() || c.is_ascii_digit()
    'd' => c.is_ascii_digit() || c == ','
    'x' => is_x_char(c)
    _ => false
  }
}

///|
fn parse_fmt_seq(
  chars : Array[Char],
  start : Int32,
  inside_group : Bool,
  depth : Int32,
) -> Result[(Array[FmtNode], Int32), MtError] {
  let nodes : Array[FmtNode] = []
  let n = chars.length()
  let mut i = start
  while i < n {
    let c = chars[i]
    if c == ']' {
      if inside_group {
        return Ok((nodes, i + 1))
      }
      return Err(UnclosedGroup)
    }
    if c == '[' {
      if depth >= 16 {
        return Err(NestingTooDeep)
      }
      match parse_fmt_seq(chars, i + 1, true, depth + 1) {
        Ok(pair) => {
          nodes.push(Opt(pair.0))
          i = pair.1
        }
        Err(e) => return Err(e)
      }
      continue
    }
    if c.is_ascii_digit() {
      let mut count = 0
      while i < n && chars[i].is_ascii_digit() {
        count = count * 10 + (chars[i].to_int() - 48)
        i = i + 1
      }
      if i < n && chars[i] == '*' {
        i = i + 1
        let mut max_chars = 0
        let mut has_digits = false
        while i < n && chars[i].is_ascii_digit() {
          has_digits = true
          max_chars = max_chars * 10 + (chars[i].to_int() - 48)
          i = i + 1
        }
        if has_digits && i < n && chars[i] == '!' {
          i = i + 1
        }
        let mut bad = ' '
        if i < n {
          bad = chars[i]
        }
        if !has_digits || i >= n || !is_fmt_kind(chars[i]) {
          return Err(UnknownFormat(bad))
        }
        let kind = chars[i]
        i = i + 1
        nodes.push(Lines(count, [Rep(kind, 1, max_chars)]))
        continue
      }
      let mut exact = false
      if i < n && chars[i] == '!' {
        exact = true
        i = i + 1
      }
      let mut bad = ' '
      if i < n {
        bad = chars[i]
      }
      if i >= n || !is_fmt_kind(chars[i]) {
        return Err(UnknownFormat(bad))
      }
      let kind = chars[i]
      i = i + 1
      if exact {
        nodes.push(Rep(kind, count, count))
      } else {
        nodes.push(Rep(kind, 1, count))
      }
      continue
    }
    if c == '/' || c == '\n' {
      nodes.push(Lit(c))
      i = i + 1
      continue
    }
    return Err(UnknownFormat(c))
  }
  if inside_group {
    return Err(UnclosedGroup)
  }
  Ok((nodes, i))
}

///|
/// Compile a SWIFT field-format expression into a matcher tree.
pub fn parse_format(spec : String) -> Result[FmtNode, MtError] {
  let chars = spec.to_array()
  match parse_fmt_seq(chars, 0, false, 0) {
    Ok(pair) => Ok(Seq(pair.0))
    Err(e) => Err(e)
  }
}

///|
fn push_unique(arr : Array[Int32], v : Int32) -> Unit {
  if !arr.contains(v) {
    arr.push(v)
  }
}

///|
fn run_node(node : FmtNode, chars : Array[Char], pos : Int32) -> Array[Int32] {
  match node {
    Lit(c) =>
      if pos < chars.length() && chars[pos] == c {
        [pos + 1]
      } else {
        []
      }
    Seq(nodes) => run_seq(nodes, chars, pos)
    Opt(nodes) => {
      let res = run_seq(nodes, chars, pos)
      push_unique(res, pos)
      res
    }
    Rep(kind, min, max) => {
      let res : Array[Int32] = []
      let n = chars.length()
      let mut k = min
      while k <= max && pos + k <= n {
        let mut ok = true
        let mut j = 0
        while j < k {
          if !char_allowed(kind, chars[pos + j]) {
            ok = false
            break
          }
          j = j + 1
        }
        if ok {
          res.push(pos + k)
        }
        k = k + 1
      }
      res
    }
    Lines(_, _) => []
  }
}

///|
fn run_seq(
  nodes : Array[FmtNode],
  chars : Array[Char],
  pos : Int32,
) -> Array[Int32] {
  let mut positions : Array[Int32] = [pos]
  for node in nodes {
    let next : Array[Int32] = []
    for p in positions {
      for q in run_node(node, chars, p) {
        push_unique(next, q)
      }
    }
    positions = next
    if positions.length() == 0 {
      break
    }
  }
  positions
}

///|
fn lines_tail_matches(
  prefix : Array[FmtNode],
  chars : Array[Char],
  max_lines : Int32,
  inner : Array[FmtNode],
) -> Bool {
  let n = chars.length()
  for p in run_seq(prefix, chars, 0) {
    let lines : Array[Array[Char]] = []
    let mut cur : Array[Char] = []
    let mut i = p
    while i < n {
      if chars[i] == '\n' {
        lines.push(cur)
        cur = []
      } else {
        cur.push(chars[i])
      }
      i = i + 1
    }
    lines.push(cur)
    if lines.length() >= 1 && lines.length() <= max_lines {
      let mut all_ok = true
      for line in lines {
        if line.length() == 0 {
          all_ok = false
        } else {
          let ends = run_seq(inner, line, 0)
          if !ends.contains(line.length()) {
            all_ok = false
          }
        }
      }
      if all_ok {
        return true
      }
    }
  }
  false
}

///|
/// Check whether `value` conforms to the SWIFT format expression `spec`.
///
/// `value` uses `\n` as line separator (no `\r`). On mismatch the error carries
/// both the offending value and the format string.
pub fn validate_format(value : String, spec : String) -> Result[Unit, MtError] {
  match parse_format(spec) {
    Err(e) => Err(e)
    Ok(Seq(nodes)) => {
      let chars = value.to_array()
      let len = chars.length()
      if nodes.length() > 0 {
        match nodes[nodes.length() - 1] {
          Lines(max_lines, inner) => {
            let prefix : Array[FmtNode] = []
            let mut i = 0
            while i < nodes.length() - 1 {
              match nodes[i] {
                Lines(_, _) => return Err(UnsupportedFormat(spec))
                other => prefix.push(other)
              }
              i = i + 1
            }
            if lines_tail_matches(prefix, chars, max_lines, inner) {
              return Ok(())
            }
            return Err(FormatMismatch(value, spec))
          }
          _ => ()
        }
      }
      let ends = run_seq(nodes, chars, 0)
      if ends.contains(len) {
        Ok(())
      } else {
        Err(FormatMismatch(value, spec))
      }
    }
    Ok(node) => {
      let chars = value.to_array()
      let ends = run_node(node, chars, 0)
      if ends.contains(chars.length()) {
        Ok(())
      } else {
        Err(FormatMismatch(value, spec))
      }
    }
  }
}
