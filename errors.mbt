///|
/// Errors produced while parsing FIN blocks/fields or checking field formats.
#derive(Eq, Debug)
pub enum MtError {
  EmptyInput
  UnexpectedChar(Int32)
  InvalidBlockHeader(String)
  DuplicateBlock(String)
  UnterminatedBlock(Int32)
  TrailingAfterTerminator(Int32)
  MissingBlock4
  MissingFieldTerminator
  InvalidFieldTag(Int32, String)
  ContinuationWithoutField(Int32)
  UnknownFormat(Char)
  UnclosedGroup
  NestingTooDeep
  FormatMismatch(String, String)
  UnsupportedFormat(String)
  InvalidAmount(String)
  InvalidStatementLine(String)
  InvalidStatementChain(String)
  MissingStatementBalance(String)
}

///|
pub extend MtError with Eq::{not_equal, equal}

///|
pub extend MtError with @debug.Debug::{to_repr}

///|
/// Stable, human-readable message for each error (English, ASCII only).
pub fn MtError::message(self : MtError) -> String {
  match self {
    EmptyInput => "input is empty"
    UnexpectedChar(i) => "unexpected character at offset " + i.to_string()
    InvalidBlockHeader(h) => "invalid block header: " + h
    DuplicateBlock(id) => "duplicate block " + id
    UnterminatedBlock(i) =>
      "unterminated block starting at offset " + i.to_string()
    TrailingAfterTerminator(i) =>
      "unexpected content after block 4 terminator at offset " + i.to_string()
    MissingBlock4 => "block 4 is missing"
    MissingFieldTerminator => "block 4 is missing its '-' terminator line"
    InvalidFieldTag(at, t) =>
      "invalid field tag at line " + at.to_string() + ": " + t
    ContinuationWithoutField(at) =>
      "continuation line without a preceding field at line " + at.to_string()
    UnknownFormat(c) => "unknown format kind or character: " + c.to_string()
    UnclosedGroup => "unclosed '[' group in format"
    NestingTooDeep => "format expression nesting exceeds 16 levels"
    FormatMismatch(value, fmt) =>
      "value '" + value + "' does not match format '" + fmt + "'"
    UnsupportedFormat(s) => "unsupported format: " + s
    InvalidAmount(s) => "invalid amount: " + s
    InvalidStatementLine(s) => "invalid statement line: " + s
    InvalidStatementChain(s) => "invalid statement chain: " + s
    MissingStatementBalance(which) => "missing statement balance: " + which
  }
}
