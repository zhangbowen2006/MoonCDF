///|
test "each truncated interleaved file prefix is rejected safely" {
  let bytes = write_bytes(sample_document(Cdf2))
  for length in 0..<bytes.length() {
    let rejected = try {
      ignore(open_bytes(bytes[:length].to_owned()))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}

///|
test "all attributes share one aggregate value budget on both read and write" {
  let doc : Document = {
    format: Cdf1,
    dimensions: [],
    variables: [],
    attributes: [text_attribute("a", "ab"), text_attribute("b", "cde")],
  }
  let limits = { ..default_limits(), result_values: 4, }
  assert_true(
    try {
      ignore(write_bytes(doc, limits~))
      false
    } catch {
      _ => true
    },
  )
  let encoded = write_bytes(doc)
  assert_true(
    try {
      ignore(open_bytes(encoded, limits~))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "explicit flag fill replaces default and 64-bit validity stays exact" {
  let marker = 18446744073709551614UL
  let attrs = [
    text_attribute("flag_meanings", "marked"),
    { name: "_FillValue", data_type: UInt64, values: [Unsigned(0UL)], },
    { name: "flag_values", data_type: UInt64, values: [Unsigned(marker)], },
    {
      name: "valid_range",
      data_type: UInt64,
      values: [Unsigned(9007199254740993UL), Unsigned(marker)],
    },
  ]
  let block : DataBlock = {
    data_type: UInt64,
    shape: [4L],
    values: [
      Unsigned(marker),
      Unsigned(0UL),
      Unsigned(1UL),
      Unsigned(9007199254740993UL),
    ],
  }
  assert_eq(decode_flags(block, attrs).values, [
    Some(["marked"]),
    None,
    None,
    Some([]),
  ])
}
