///|
fn sample_document(format : Format) -> Document {
  {
    format,
    dimensions: [
      { name: "time", length: 3L, unlimited: true, },
      { name: "station", length: 2L, unlimited: false, },
    ],
    attributes: [text_attribute("title", "Weather station sample")],
    variables: [
      {
        name: "height",
        data_type: Float64,
        dimensions: [1],
        attributes: [],
        values: [Real(50.0), Real(100.0)],
      },
      {
        name: "quality",
        data_type: Int8,
        dimensions: [0],
        attributes: [],
        values: [Signed(1L), Signed(2L), Signed(-3L)],
      },
      {
        name: "temperature",
        data_type: Int16,
        dimensions: [0, 1],
        attributes: [],
        values: [
          Signed(10L),
          Signed(20L),
          Signed(30L),
          Signed(40L),
          Signed(50L),
          Signed(60L),
        ],
      },
    ],
  }
}

///|
test "CDF-1 CDF-2 and CDF-5 round-trip fixed and interleaved variables" {
  for format in [Cdf1, Cdf2, Cdf5] {
    let source = sample_document(format)
    let parsed = open_bytes(write_bytes(source))
    assert_eq(parsed.format, format)
    assert_eq(parsed.records, 3L)
    assert_eq(parsed.record_bytes, 8L)
    assert_eq(parsed.values("height"), source.variables[0].values)
    assert_eq(parsed.values("quality"), source.variables[1].values)
    assert_eq(parsed.values("temperature"), source.variables[2].values)
  }
}

///|
test "one narrow record variable has no inter-record padding" {
  for format in [Cdf1, Cdf2, Cdf5] {
    let document = sample_document(format)
    let single = { ..document, variables: [document.variables[1]], }
    let bytes = write_bytes(single)
    let parsed = open_bytes(bytes)
    assert_eq(parsed.record_bytes, 1L)
    assert_eq(bytes.length() - parsed.header_bytes, 3)
    assert_eq(parsed.values("quality"), [Signed(1L), Signed(2L), Signed(-3L)])
  }
}

///|
test "fill initialization and scalar variables preserve storage type" {
  let variable : Variable = {
    name: "scalar",
    data_type: Int16,
    dimensions: [],
    attributes: [],
    values: [],
  }
  let document : Document = {
    format: Cdf1,
    dimensions: [],
    attributes: [],
    variables: [variable],
  }
  let parsed = open_bytes(write_bytes(document))
  assert_eq(parsed.values("scalar"), [Signed(-32767L)])
  let custom = {
    ..variable,
    attributes: [
      { name: "_FillValue", data_type: Int16, values: [Signed(-999L)], },
    ],
  }
  assert_eq(
    open_bytes(write_bytes({ ..document, variables: [custom], })).values(
      "scalar",
    ),
    [Signed(-999L)],
  )
}

///|
test "CDF-5 exact 64 bit values survive a complete file round-trip" {
  let document : Document = {
    format: Cdf5,
    dimensions: [{ name: "n", length: 2L, unlimited: false, }],
    attributes: [],
    variables: [
      {
        name: "signed",
        data_type: Int64,
        dimensions: [0],
        attributes: [],
        values: [Signed(-9223372036854775807L), Signed(9223372036854775807L)],
      },
      {
        name: "unsigned",
        data_type: UInt64,
        dimensions: [0],
        attributes: [],
        values: [Unsigned(0UL), Unsigned(18446744073709551615UL)],
      },
    ],
  }
  let parsed = open_bytes(write_bytes(document))
  assert_eq(parsed.values("signed"), document.variables[0].values)
  assert_eq(parsed.values("unsigned"), document.variables[1].values)
}

///|
test "invalid headers and truncated data are rejected before access" {
  let bytes = write_bytes(sample_document(Cdf2))
  let failed = try {
    let _ = open_bytes(bytes[:bytes.length() - 3].to_owned())
    false
  } catch {
    _ => true
  }
  assert_true(failed)
  let wrong = try {
    let _ = open_bytes(b"HDF5")
    false
  } catch {
    _ => true
  }
  assert_true(wrong)
}

///|
test "metadata returned to callers cannot mutate internal record layout" {
  let dataset = open_bytes(write_bytes(sample_document(Cdf1)))
  let vars = dataset.variables()
  vars[0].shape[0] = 999999L
  vars[0].attributes.push(text_attribute("changed", "yes"))
  assert_eq(dataset.variable("height").shape, [2L])
  assert_eq(dataset.values("height"), [Real(50.0), Real(100.0)])
}
