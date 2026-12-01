///|
test "append preserves original records and fills omitted variables" {
  let original = open_bytes(write_bytes(sample_document(Cdf2)))
  let output = open_bytes(
    original.append(1L, [
      { variable: "temperature", values: [Signed(70L), Signed(80L)], },
    ]),
  )
  assert_eq(output.records, 4L)
  assert_eq(output.values("temperature"), [
    Signed(10L),
    Signed(20L),
    Signed(30L),
    Signed(40L),
    Signed(50L),
    Signed(60L),
    Signed(70L),
    Signed(80L),
  ])
  assert_eq(output.values("quality"), [
    Signed(1L),
    Signed(2L),
    Signed(-3L),
    Signed(-127L),
  ])
  assert_eq(original.records, 3L)
  assert_eq(original.values("temperature").length(), 6)
}

///|
test "failed append cannot modify the source" {
  let original = open_bytes(write_bytes(sample_document(Cdf1)))
  let failed = try {
    let _ = original.append(2L, [
      { variable: "quality", values: [Signed(999L), Signed(1L)], },
    ])
    false
  } catch {
    _ => true
  }
  assert_true(failed)
  assert_eq(original.values("quality"), [Signed(1L), Signed(2L), Signed(-3L)])
}

///|
test "concatenation compares fixed coordinates and preserves record order" {
  let one = open_bytes(write_bytes(sample_document(Cdf1)))
  let two = open_bytes(
    one.replace_section("temperature", [0L, 0L], [1L, 2L], [
      Signed(-5L),
      Signed(-6L),
    ]),
  )
  let joined = open_bytes(concatenate([one, two]))
  assert_eq(joined.records, 6L)
  assert_eq(joined.values("temperature")[6], Signed(-5L))
  let incompatible = open_bytes(
    one.replace_section("height", [0L], [1L], [Real(999.0)]),
  )
  let failed = try {
    let _ = concatenate([one, incompatible])
    false
  } catch {
    _ => true
  }
  assert_true(failed)
}

///|
test "format conversion preserves exact stored values and rejects unsigned downgrade" {
  let original = open_bytes(write_bytes(sample_document(Cdf1)))
  let converted = open_bytes(original.convert(Cdf5))
  assert_eq(converted.format, Cdf5)
  assert_eq(converted.values("temperature"), original.values("temperature"))
  let document : Document = {
    format: Cdf5,
    dimensions: [],
    attributes: [],
    variables: [
      {
        name: "n",
        data_type: UInt64,
        dimensions: [],
        attributes: [],
        values: [Unsigned(42UL)],
      },
    ],
  }
  let dataset = open_bytes(write_bytes(document))
  let rejected = try {
    let _ = dataset.convert(Cdf1)
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
}
