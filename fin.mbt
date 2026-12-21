///|
/// One FIN block: `id` is `"1"`..`"5"`, `text` is the raw content between
/// `{id:` and the closing `}` (kept verbatim for lossless round-trip).
#derive(Eq, Debug)
pub struct Block {
  id : String
  text : String
}

///|
pub extend Block with Eq::{not_equal, equal}

///|
pub extend Block with @debug.Debug::{to_repr}

///|
/// A parsed SWIFT FIN message: an ordered list of blocks.
#derive(Eq, Debug)
pub struct FinMessage {
  blocks : Array[Block]
}

///|
pub extend FinMessage with Eq::{not_equal, equal}

///|
pub extend FinMessage with @debug.Debug::{to_repr}

///|
/// A block-4 field: a 2-digit tag with optional option letter, plus its raw value.
#derive(Eq, Debug)
pub struct Field {
  tag : String
  value : String
}

///|
pub extend Field with Eq::{not_equal, equal}

///|
pub extend Field with @debug.Debug::{to_repr}

///|
fn is_block_id(id : String) -> Bool {
  if id == "1" || id == "2" || id == "3" || id == "4" || id == "5" {
    return true
  }
  // non-standard single-letter user blocks (e.g. {S:...}) are preserved verbatim
  let cs = id.to_array()
  cs.length() == 1 && cs[0].is_ascii_uppercase()
}

///|
fn is_space_char(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r' || c == '\n'
}

///|
fn is_valid_tag(tag : String) -> Bool {
  let cs = tag.to_array()
  if cs.length() < 2 || cs.length() > 3 {
    return false
  }
  if !(cs[0].is_ascii_digit() && cs[1].is_ascii_digit()) {
    return false
  }
  if cs.length() == 3 && !cs[2].is_ascii_uppercase() {
    return false
  }
  true
}

///|
/// Parse a FIN message text such as `{1:...}{2:...}{4:\n:20:...\n-}`.
///
/// Whitespace between blocks is tolerated; blocks must have numeric ids 1..5,
/// must not repeat, and `{`/`}` may not appear inside block text.
pub fn parse(input : String) -> Result[FinMessage, MtError] {
  let chars = input.to_array()
  let n = chars.length()
  let blocks : Array[Block] = []
  let mut i = 0
  while i < n {
    while i < n && is_space_char(chars[i]) {
      i = i + 1
    }
    if i >= n {
      break
    }
    let start = i
    if chars[i] != '{' {
      return Err(UnexpectedChar(i))
    }
    i = i + 1
    let id_chars : Array[Char] = []
    while i < n && chars[i] != ':' && chars[i] != '}' && chars[i] != '{' {
      id_chars.push(chars[i])
      i = i + 1
    }
    let id = String::from_array(id_chars)
    if i >= n || chars[i] != ':' {
      return Err(InvalidBlockHeader(id))
    }
    if !is_block_id(id) {
      return Err(InvalidBlockHeader(id))
    }
    i = i + 1
    let mut j = i
    let mut depth = 1
    while j < n && depth > 0 {
      if chars[j] == '{' {
        depth = depth + 1
      } else if chars[j] == '}' {
        depth = depth - 1
      }
      if depth > 0 {
        j = j + 1
      }
    }
    if depth != 0 {
      return Err(UnterminatedBlock(start))
    }
    for b in blocks {
      if b.id == id {
        return Err(DuplicateBlock(id))
      }
    }
    blocks.push({ id, text: String::from_array(chars[i:j]), })
    i = j + 1
  }
  if blocks.length() == 0 {
    return Err(EmptyInput)
  }
  Ok({ blocks, })
}

///|
/// Serialize back to `{id:text}` concatenation, preserving block order and
/// block text byte-for-byte. `parse(msg.serialize()) == msg`.
pub fn FinMessage::serialize(self : FinMessage) -> String {
  let parts : Array[String] = []
  for b in self.blocks {
    parts.push("{" + b.id + ":" + b.text + "}")
  }
  parts.join("")
}

///|
/// Raw text of a block (`"1"`..`"5"`), if present.
pub fn FinMessage::block(self : FinMessage, id : String) -> String? {
  for b in self.blocks {
    if b.id == id {
      return Some(b.text)
    }
  }
  None
}

///|
/// Message type (the 3 digits after `I`/`O` in block 2), e.g. `"103"`.
pub fn FinMessage::message_type(self : FinMessage) -> String? {
  match self.block("2") {
    None => None
    Some(t) => {
      let cs = t.to_array()
      if cs.length() >= 4 {
        let d = cs[0]
        if (d == 'I' || d == 'O') &&
          cs[1].is_ascii_digit() &&
          cs[2].is_ascii_digit() &&
          cs[3].is_ascii_digit() {
          Some(String::from_array(cs[1:4]))
        } else {
          None
        }
      } else {
        None
      }
    }
  }
}

///|
/// Parse block 4 of a message into ordered fields.
pub fn FinMessage::fields(self : FinMessage) -> Result[Array[Field], MtError] {
  match self.block("4") {
    None => Err(MissingBlock4)
    Some(text) => parse_fields(text)
  }
}

///|
fn split_lines(chars : Array[Char]) -> Array[String] {
  let lines : Array[String] = []
  let cur : Array[Char] = []
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    if c == '\n' {
      lines.push(String::from_array(cur))
      cur.clear()
    } else if c != '\r' {
      cur.push(c)
    }
    i = i + 1
  }
  lines.push(String::from_array(cur))
  lines
}

///|
/// Parse the text of block 4: a leading newline, `:TAG:value` fields with
/// optional continuation lines, and a final `-` line. CR is stripped; line
/// breaks inside values become `\n`. Blank lines after the first field are kept
/// as empty continuation lines (bank narratives in field 86 use them).
pub fn parse_fields(text : String) -> Result[Array[Field], MtError] {
  let lines = split_lines(text.to_array())
  let fields : Array[Field] = []
  let mut terminated = false
  let mut i = 0
  while i < lines.length() {
    let line = lines[i]
    if terminated {
      if line != "" {
        return Err(TrailingAfterTerminator(i))
      }
      i = i + 1
      continue
    }
    if line == "" {
      if fields.length() == 0 {
        i = i + 1
        continue
      }
      // blank narrative line: keep it as an empty continuation line of the previous field
      let last = fields.length() - 1
      let prev = fields[last]
      fields[last] = { tag: prev.tag, value: prev.value + "\n", }
      i = i + 1
      continue
    }
    if line == "-" {
      terminated = true
      i = i + 1
      continue
    }
    let lc = line.to_array()
    if lc.length() > 0 && lc[0] == ':' {
      let mut j = 1
      while j < lc.length() && lc[j] != ':' {
        j = j + 1
      }
      if j >= lc.length() {
        return Err(InvalidFieldTag(i, line))
      }
      let tag = String::from_array(lc[1:j])
      if !is_valid_tag(tag) {
        return Err(InvalidFieldTag(i, line))
      }
      let value = String::from_array(lc[j + 1:lc.length()])
      fields.push({ tag, value, })
    } else {
      if fields.length() == 0 {
        return Err(ContinuationWithoutField(i))
      }
      let last = fields.length() - 1
      let prev = fields[last]
      fields[last] = { tag: prev.tag, value: prev.value + "\n" + line, }
    }
    i = i + 1
  }
  if !terminated {
    return Err(MissingFieldTerminator)
  }
  Ok(fields)
}

///|
/// Count how many fields carry `tag`.
pub fn count_tag(fields : Array[Field], tag : String) -> Int32 {
  let mut c = 0
  for f in fields {
    if f.tag == tag {
      c = c + 1
    }
  }
  c
}

///|
/// All fields carrying `tag`, in order.
pub fn find_fields(fields : Array[Field], tag : String) -> Array[Field] {
  let out : Array[Field] = []
  for f in fields {
    if f.tag == tag {
      out.push(f)
    }
  }
  out
}
