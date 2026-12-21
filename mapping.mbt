///|
/// A candidate MT -> ISO 20022 mapping row for migration analysis.
///
/// `quality` is one of:
/// - `"direct"`: same semantics, value copied into an element or attribute
/// - `"transform"`: deterministic conversion (split, reformat, code lookup)
/// - `"needs_review"`: ambiguous, context-dependent, or lossy; a human must decide
///
/// This table is an analysis aid for the MT->MX gap report, **not** a normative
/// CBPR+ / MyStandards transformation. Verify against the official SWIFT CBPR+
/// and ISO 20022 MDR documentation before using it for real traffic.
pub struct MappingEntry {
  message : String
  mt_tag : String
  mx_path : String
  quality : String
  note : String
} derive(Eq, Debug)

///|
pub extend MappingEntry with Eq::{not_equal, equal}

///|
pub extend MappingEntry with @debug.Debug::{to_repr}

///|
fn map_row(
  message : String,
  mt_tag : String,
  mx_path : String,
  quality : String,
  note : String,
) -> MappingEntry {
  { message, mt_tag, mx_path, quality, note, }
}

///|
/// True when `q` is one of the three documented quality labels.
pub fn is_mapping_quality(q : String) -> Bool {
  q == "direct" || q == "transform" || q == "needs_review"
}

///|
/// MT103 (customer credit transfer) -> pacs.008 candidate mapping rows.
pub fn mt103_to_pacs008_mapping() -> Array[MappingEntry] {
  let m = "pacs.008"
  let rows : Array[MappingEntry] = [
    map_row(
      m, "20", "CdtTrfTxInf/PmtId/InstrId", "needs_review", "sender reference; CBPR+ distinguishes InstrId / TxId / EndToEndId; confirm rule book",
    ),
    map_row(
      m, "21", "CdtTrfTxInf/PmtId/TxId", "needs_review", "related reference has no 1:1 MX element; may be dropped or carried in remittance",
    ),
    map_row(
      m, "23B", "CdtTrfTxInf/PmtTpInf (none direct)", "needs_review", "bank operation code is not carried 1:1 in pacs.008",
    ),
    map_row(
      m, "32A", "IntrBkSttlmDt", "transform", "first 6 digits YYMMDD -> ISODate",
    ),
    map_row(
      m, "32A", "IntrBkSttlmAmt", "transform", "amount digits/comma -> decimal with '.'",
    ),
    map_row(
      m, "32A", "IntrBkSttlmAmt/@Ccy", "transform", "3-letter currency -> attribute",
    ),
    map_row(
      m, "33B", "InstdAmt", "transform", "currency+amount -> amount element with @Ccy",
    ),
    map_row(
      m, "50K", "Dbtr + DbtrAcct", "needs_review", "party name/address lines must be structured (PstlAdr); account line -> DbtrAcct",
    ),
    map_row(
      m, "52A", "DbtrAgt/FinInstnId/BICFI", "needs_review", "BIC -> BICFI; which agent role applies depends on the scenario",
    ),
    map_row(
      m, "53A", "InstgAgt / SttlmInf", "needs_review", "sender's correspondent role maps by scenario",
    ),
    map_row(
      m, "54A", "InstdAgt / SttlmInf", "needs_review", "receiver's correspondent role maps by scenario",
    ),
    map_row(
      m, "56A", "IntrmyAgt1/FinInstnId/BICFI", "transform", "BIC -> BICFI; intermediary agent",
    ),
    map_row(
      m, "57A", "CdtrAgt/FinInstnId/BICFI", "transform", "BIC -> BICFI; account-with institution",
    ),
    map_row(
      m, "59", "Cdtr + CdtrAcct", "needs_review", "beneficiary name/address must be structured; account line -> CdtrAcct",
    ),
    map_row(
      m, "70", "RmtInf/Ustrd", "transform", "concatenate narrative lines; MX length/character limits may truncate",
    ),
    map_row(
      m, "71A", "ChrgBr", "needs_review", "OUR/SHA/BEN -> DEBT/SHAR/CRED-style code; confirm rule book",
    ),
    map_row(
      m, "71F", "ChrgsInf/Amt (+ @Ccy)", "transform", "repeats up to 2 -> ChrgsInf entries",
    ),
    map_row(
      m, "72", "InstrForCdtrAgt/InstrForCdtrAgt/InstrInf or InstrForNxtAgt", "needs_review",
      "structured sender-to-receiver codes need parsing per CBPR+",
    ),
    map_row(
      m, "77B", "RmtInf/Ustrd (appended)", "needs_review", "regulatory reporting text has no dedicated MX element",
    ),
  ]
  rows
}

///|
/// MT940 (bank statement) -> camt.053 candidate mapping rows.
pub fn mt940_to_camt053_mapping() -> Array[MappingEntry] {
  let m = "camt.053"
  let rows : Array[MappingEntry] = [
    map_row(
      m, "20", "Stmt/Id", "transform", "statement message reference -> statement identification",
    ),
    map_row(
      m, "21", "(no direct element)", "needs_review", "related reference is not carried 1:1",
    ),
    map_row(
      m, "25", "Stmt/Acct/Id", "needs_review", "account text must map to IBAN or Othr/Id",
    ),
    map_row(
      m, "28C", "Stmt/ElctrncSeqNb + Stmt/LglSeqNb", "transform", "number/sequence split into legal and electronic sequence numbers",
    ),
    map_row(
      m, "60F", "Bal (OPBD): Tp + Amt/@Ccy + CdtDbtInd + Dt", "transform", "opening balance -> OPBD balance with CRDT/DBIT from C/D mark",
    ),
    map_row(
      m, "60M", "Bal (OPBD): intermediate", "transform", "intermediate opening balance; same shape as 60F",
    ),
    map_row(
      m, "61", "Ntry (ValDt/BookgDt/Amt/CdtDbtInd/BkTxCd/Refs)", "needs_review",
      "one statement line -> one Ntry; transaction type code table and references need rules; reversal marks flip CdtDbtInd",
    ),
    map_row(
      m, "62F", "Bal (CLBD)", "transform", "closing balance -> CLBD balance",
    ),
    map_row(
      m, "62M", "Bal (ITBD / intermediate)", "needs_review", "intermediate closing balance has no uniform single MX code; confirm",
    ),
    map_row(
      m, "64", "Bal (CLAV)", "transform", "closing available balance -> CLAV",
    ),
    map_row(
      m, "65", "Bal (FWAV)", "transform", "forward available balance -> FWAV (repeatable)",
    ),
    map_row(
      m, "86", "Ntry/NtryDtls/TxDtls/AddtlTxInf or RmtInf/Ustrd", "needs_review",
      "bank narrative may contain structured subfields and may exceed limits",
    ),
  ]
  rows
}

///|
/// All mapping rows for a given MT tag within `entries`.
pub fn mapping_for(
  entries : Array[MappingEntry],
  mt_tag : String,
) -> Array[MappingEntry] {
  let out : Array[MappingEntry] = []
  for e in entries {
    if e.mt_tag == mt_tag {
      out.push(e)
    }
  }
  out
}

///|
/// Mapping rows for a set of tags (e.g. tags collected from a parsed message),
/// preserving the order of `entries`.
pub fn mapping_for_tags(
  entries : Array[MappingEntry],
  tags : Array[String],
) -> Array[MappingEntry] {
  let out : Array[MappingEntry] = []
  for e in entries {
    if tags.contains(e.mt_tag) {
      out.push(e)
    }
  }
  out
}

///|
/// Tags from `tags` that have no row at all in `entries`.
pub fn unmapped_tags(
  entries : Array[MappingEntry],
  tags : Array[String],
) -> Array[String] {
  let out : Array[String] = []
  for t in tags {
    if mapping_for(entries, t).length() == 0 && !out.contains(t) {
      out.push(t)
    }
  }
  out
}

///|
/// Counts of mapping rows by quality label.
pub struct MappingSummary {
  total : Int32
  direct : Int32
  transform : Int32
  needs_review : Int32
} derive(Eq, Debug)

///|
pub extend MappingSummary with Eq::{not_equal, equal}

///|
pub extend MappingSummary with @debug.Debug::{to_repr}

///|
/// Summarize rows by quality; rows with an unknown label are counted only in `total`.
pub fn summarize_mapping(entries : Array[MappingEntry]) -> MappingSummary {
  let mut direct = 0
  let mut transform = 0
  let mut review = 0
  for e in entries {
    if e.quality == "direct" {
      direct = direct + 1
    } else if e.quality == "transform" {
      transform = transform + 1
    } else if e.quality == "needs_review" {
      review = review + 1
    }
  }
  { total: entries.length(), direct, transform, needs_review: review, }
}
