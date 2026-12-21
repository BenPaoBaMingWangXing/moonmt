///|
/// moonmt: SWIFT MT (ISO 15022 FIN) parser, validator and MT->ISO 20022 mapping
/// analysis helper.
///
/// v0.3.0. Entry points: `parse`, `FinMessage::fields`, `validate_format`,
/// `validate_mt103` / `validate_text`, `validate_statement` /
/// `validate_mt940` / `validate_mt950`, `reconcile_statement`,
/// `reconcile_statement_chain` / `reconcile_statement_chain_texts`,
/// `validate_statement_chain`, `parse_statement_line`, and the read-only mapping
/// tables `mt103_to_pacs008_mapping` / `mt940_to_camt053_mapping`.
