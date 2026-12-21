///|
fn tags_of(fields : Array[Field]) -> Array[String] {
  let tags : Array[String] = []
  for f in fields {
    if !tags.contains(f.tag) {
      tags.push(f.tag)
    }
  }
  tags
}

///|
test "mapping: every MT103 table tag appears in the pacs.008 matrix" {
  let entries = mt103_to_pacs008_mapping()
  let tags : Array[String] = []
  for s in mt103_specs() {
    tags.push(s.tag)
  }
  assert_eq(unmapped_tags(entries, tags), [])
  for e in entries {
    assert_true(is_mapping_quality(e.quality))
    assert_true(e.mx_path.length() > 0)
    assert_eq(e.message, "pacs.008")
  }
}

///|
test "mapping: every MT940 field appears in the camt.053 matrix" {
  let entries = mt940_to_camt053_mapping()
  let tags = [
    "20", "21", "25", "28C", "60F", "60M", "61", "62F", "62M", "64", "65", "86",
  ]
  assert_eq(unmapped_tags(entries, tags), [])
  for e in entries {
    assert_true(is_mapping_quality(e.quality))
    assert_eq(e.message, "camt.053")
  }
}

///|
test "mapping: summary counts add up" {
  let a = mt103_to_pacs008_mapping()
  let sa = summarize_mapping(a)
  assert_eq(sa.total, 19)
  assert_eq(sa.direct + sa.transform + sa.needs_review, sa.total)
  assert_eq(sa.direct, 1)
  assert_eq(sa.transform, 9)
  assert_eq(sa.needs_review, 9)
  assert_eq(sa.direct + sa.transform + sa.needs_review, sa.total)
  let b = mt940_to_camt053_mapping()
  let sb = summarize_mapping(b)
  assert_eq(sb.total, 12)
  assert_eq(sb.direct + sb.transform + sb.needs_review, sb.total)
  assert_eq(sb.transform, 7)
  assert_false(is_mapping_quality("lossless"))
}

///|
test "mapping: lookups, tag filtering and unmapped detection" {
  let a = mt103_to_pacs008_mapping()
  assert_eq(mapping_for(a, "32A").length(), 3)
  assert_eq(mapping_for(a, "99A").length(), 0)
  let sample = sample_mt103()
  match parse(sample) {
    Err(e) => fail("unexpected parse error: " + e.message())
    Ok(msg) =>
      match msg.fields() {
        Err(e) => fail("unexpected field error: " + e.message())
        Ok(fs) => {
          let tags = tags_of(fs)
          let rows = mapping_for_tags(a, tags)
          assert_true(rows.length() > 0)
          for r in rows {
            assert_true(tags.contains(r.mt_tag))
          }
          // 33B is in the table but not in the sample
          let mut seen_33b = false
          for r in rows {
            if r.mt_tag == "33B" {
              seen_33b = true
            }
          }
          assert_false(seen_33b)
          assert_eq(unmapped_tags(a, tags), [])
        }
      }
  }
  assert_eq(unmapped_tags(a, ["99A", "32A"]), ["99A"])
  let b = mt940_to_camt053_mapping()
  let rows = mapping_for_tags(b, ["60F", "61", "86", "62F"])
  assert_eq(rows.length(), 4)
  let mut reviews = 0
  for r in rows {
    if r.quality == "needs_review" {
      reviews = reviews + 1
    }
  }
  assert_eq(reviews, 2)
}
