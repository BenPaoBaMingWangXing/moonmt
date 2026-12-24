///|
/// A candidate MT -> ISO 20022 mapping row for migration analysis.
///
/// `quality` is one of:
/// - `"direct"`: same semantics, value copied into an element or attribute
/// - `"transform"`: deterministic conversion (split, reformat, code lookup)
/// - `"needs_review"`: ambiguous, context-dependent, or lossy; a human must decide
///
/// `mx_path` is a normalized element path relative to the message root:
/// - pacs.008 rows start at `FIToFICstmrCdtTrf/CdtTrfTxInf/...`
/// - camt.053 rows start at `BkToCstmrStmt/Stmt/...`
/// - segments are element names in UpperCamelCase; a trailing `@Attr` names an
///   attribute of the preceding element; an empty path means "no direct element"
///   (used only for `needs_review` rows).
///
/// This table is an analysis aid for the MT->MX gap report, **not** a normative
/// CBPR+ / MyStandards transformation.
///
/// Cross-checked on 2026-12-21 against public references: Bank of America
/// camt.053 reference guide, paymentbrief.com MT103->pacs.008 mapping table,
/// Radarbg public mt940->camt053 mapping CSV and finray.tech MT103->pacs.008
/// note. SWIFT MyStandards / CBPR+ rules are authoritative but paywalled and
/// were not consulted directly; rows marked `needs_review` require confirmation
/// against the rule book in use.
#derive(Eq, Debug)
pub struct MappingEntry {
  message : String
  mt_tag : String
  mx_path : String
  quality : String
  note : String
}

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
  let p = "FIToFICstmrCdtTrf/CdtTrfTxInf"
  let rows : Array[MappingEntry] = [
    map_row(
      m,
      "20",
      p + "/PmtId/InstrId",
      "direct",
      "sender reference -> instruction ID; public CBPR+ examples use the 16x limit",
    ),
    map_row(
      m,
      "21",
      p + "/PmtId/TxId",
      "needs_review",
      "related reference has no 1:1 MX element; may be dropped or carried in remittance",
    ),
    map_row(
      m,
      "23B",
      p + "/PmtTpInf/LclInstrm/Prtry",
      "needs_review",
      "no direct CBPR+ element; some banks map CRED to LclInstrm/Prtry (implementation choice)",
    ),
    map_row(
      m,
      "32A",
      p + "/IntrBkSttlmDt",
      "transform",
      "first 6 digits YYMMDD -> ISODate",
    ),
    map_row(
      m,
      "32A",
      p + "/IntrBkSttlmAmt",
      "transform",
      "amount digits/comma -> decimal with '.'",
    ),
    map_row(
      m,
      "32A",
      p + "/IntrBkSttlmAmt/@Ccy",
      "transform",
      "3-letter currency -> attribute",
    ),
    map_row(
      m,
      "33B",
      p + "/InstdAmt",
      "transform",
      "instructed amount; currency+amount -> amount element with @Ccy on InstdAmt",
    ),
    map_row(
      m,
      "50K",
      p + "/Dbtr/Pty",
      "needs_review",
      "party name/address lines must be structured (PstlAdr); account line -> DbtrAcct/Id",
    ),
    map_row(
      m,
      "52A",
      p + "/DbtrAgt/FinInstnId/BICFI",
      "needs_review",
      "BIC -> BICFI; which agent role applies depends on the scenario",
    ),
    map_row(
      m,
      "53A",
      p + "/SttlmInf/InstgRmbrsmntAgt/FinInstnId/BICFI",
      "needs_review",
      "sender's correspondent role maps by scenario",
    ),
    map_row(
      m,
      "54A",
      p + "/SttlmInf/InstdRmbrsmntAgt/FinInstnId/BICFI",
      "needs_review",
      "receiver's correspondent role maps by scenario",
    ),
    map_row(
      m,
      "56A",
      p + "/IntrmyAgt1/FinInstnId/BICFI",
      "transform",
      "BIC -> BICFI; intermediary agent",
    ),
    map_row(
      m,
      "57A",
      p + "/CdtrAgt/FinInstnId/BICFI",
      "transform",
      "BIC -> BICFI; account-with institution",
    ),
    map_row(
      m,
      "59",
      p + "/Cdtr/Pty",
      "needs_review",
      "beneficiary name/address must be structured; account line -> CdtrAcct/Id",
    ),
    map_row(
      m,
      "70",
      p + "/RmtInf/Ustrd",
      "transform",
      "concatenate narrative lines; MX length/character limits may truncate",
    ),
    map_row(
      m,
      "71A",
      p + "/ChrgBr",
      "transform",
      "OUR->DEBT, SHA->SHAR, BEN->CRED (common CBPR+ practice); confirm rule book",
    ),
    map_row(
      m,
      "71F",
      p + "/ChrgsInf/Amt",
      "transform",
      "currency -> ChrgsInf/Amt/@Ccy; repeats up to 2 -> ChrgsInf entries",
    ),
    map_row(
      m,
      "72",
      p + "/InstrForCdtrAgt/InstrInf",
      "needs_review",
      "or InstrForNxtAgt/InstrInf; structured sender-to-receiver codes need parsing per CBPR+",
    ),
    map_row(
      m,
      "77B",
      p + "/RmtInf/Ustrd",
      "needs_review",
      "regulatory reporting text has no dedicated MX element; appended to remittance information",
    ),
  ]
  rows
}

///|
/// MT940 (bank statement) -> camt.053 candidate mapping rows.
pub fn mt940_to_camt053_mapping() -> Array[MappingEntry] {
  let m = "camt.053"
  let c = "BkToCstmrStmt/Stmt"
  let rows : Array[MappingEntry] = [
    map_row(
      m,
      "20",
      c + "/Id",
      "transform",
      "statement message reference -> statement identification (35-char limit)",
    ),
    map_row(
      m, "21", "", "needs_review", "no direct camt.053 element; related reference is not carried 1:1",
    ),
    map_row(
      m,
      "25",
      c + "/Acct/Id",
      "needs_review",
      "account text must map to IBAN or Othr/Id",
    ),
    map_row(
      m,
      "28C",
      c + "/ElctrncSeqNb",
      "transform",
      "number/sequence split at '/'; Stmt/LglSeqNb may take the other side depending on the implementation",
    ),
    map_row(
      m,
      "60F",
      c + "/Bal",
      "transform",
      "opening balance -> Bal with Tp=OPBD, Amt/@Ccy, CdtDbtInd and Dt",
    ),
    map_row(
      m,
      "60M",
      c + "/Bal",
      "transform",
      "Bal with Tp=PRCD; some guides use OPBD",
    ),
    map_row(
      m,
      "61",
      c + "/Ntry",
      "needs_review",
      "one Ntry per 61: ValDt/Dt, BookgDt/Dt, Amt, CdtDbtInd CRDT/DBIT, RC/RD -> RvslInd=true with flipped CdtDbtInd, BkTxCd/Prtry/Cd, Refs/EndToEndId only when :86: has no EREF, AcctSvcrRef, second line -> AddtlNtryInf",
    ),
    map_row(m, "62F", c + "/Bal", "transform", "Bal with Tp=CLBD"),
    map_row(
      m,
      "62M",
      c + "/Bal",
      "needs_review",
      "Bal with Tp=ITBD, or CLBD with SubTp=INTM; guides differ",
    ),
    map_row(m, "64", c + "/Bal", "transform", "Bal with Tp=CLAV"),
    map_row(
      m,
      "65",
      c + "/Bal",
      "transform",
      "Bal with Tp=FWAV (repeatable; some public converters omit it)",
    ),
    map_row(
      m,
      "86",
      c + "/Ntry/NtryDtls/TxDtls/RmtInf",
      "needs_review",
      "structured subfields (EREF, MREF, NAME/ORDP, etc.) must be parsed into TxDtls references/parties; general narrative -> AddtlNtryInf",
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
#derive(Eq, Debug)
pub struct MappingSummary {
  total : Int32
  direct : Int32
  transform : Int32
  needs_review : Int32
}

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
