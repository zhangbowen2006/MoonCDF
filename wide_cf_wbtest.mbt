///|
test "CF checks explicit Int64 limits before converting observations" {
  let attrs : Array[Attribute] = [
    {
      name: "valid_range",
      data_type: Int64,
      values: [Signed(-100L), Signed(100L)],
    },
  ]
  let raw = [
    Signed(-9007199254740993L),
    Signed(-100L),
    Signed(100L),
    Signed(9007199254740993L),
  ]
  let source = cf_validity_source(Int64, attrs, raw)
  let decoded = source.physical_section("v", [0L], [4L])
  assert_eq(decoded.values, [None, Some(-100.0), Some(100.0), None])
  assert_eq(decoded.outside_valid_range, 2)
  assert_eq(decoded.marked_missing, 0)
  let scan = source.scan_summary("v", tile_values=1)
  assert_eq(scan.mean, Some(0.0))
  assert_eq(scan.outside_valid_range, 2)
  assert_eq(source.values("v"), raw)
}

///|
test "CF handles a UInt64 maximum without narrowing metadata" {
  let attrs : Array[Attribute] = [
    {
      name: "valid_max",
      data_type: UInt64,
      values: [Unsigned(18446744073709551615UL)],
    },
  ]
  let ordinary = [Unsigned(42UL), Unsigned(99UL)]
  let source = cf_validity_source(UInt64, attrs, ordinary)
  assert_eq(source.physical_section("v", [0L], [2L]).values, [
    Some(42.0),
    Some(99.0),
  ])
  assert_eq(pack_physical([Some(42.0), Some(99.0)], UInt64, attrs), ordinary)
  let wide = cf_validity_source(UInt64, attrs, [Unsigned(9223372036854775809UL)])
  assert_true(
    try {
      ignore(wide.physical_section("v", [0L], [1L]))
      false
    } catch {
      Unsupported(_) => true
      _ => false
    },
  )
  assert_eq(wide.values("v"), [Unsigned(9223372036854775809UL)])
}

///|
test "CF UInt64 explicit narrow bounds mask wide observations and reject writes" {
  let attrs : Array[Attribute] = [
    {
      name: "valid_range",
      data_type: UInt64,
      values: [Unsigned(0UL), Unsigned(100UL)],
    },
  ]
  let raw = [Unsigned(42UL), Unsigned(9223372036854775808UL), Unsigned(99UL)]
  let source = cf_validity_source(UInt64, attrs, raw)
  let read = source.physical_section("v", [0L], [3L])
  assert_eq(read.values, [Some(42.0), None, Some(99.0)])
  assert_eq(read.outside_valid_range, 1)
  let scan = source.scan_summary("v", tile_values=1)
  assert_eq(scan.mean, Some(70.5))
  assert_eq(scan.outside_valid_range, 1)
  assert_true(
    cf_validity_invalid(() => {
      ignore(pack_physical([Some(101.0)], UInt64, attrs))
    }),
  )
  assert_eq(source.values("v"), raw)
}

///|
test "CF explicit ranges compare signed _Unsigned storage as unsigned bits" {
  let attrs : Array[Attribute] = [
    text_attribute("_Unsigned", "true"),
    {
      name: "valid_range",
      data_type: Int64,
      values: [Signed(0L), Signed(100L)],
    },
    { name: "_FillValue", data_type: Int64, values: [Signed(-2L)], },
  ]
  let raw = [Signed(25L), Signed(-1L), Signed(-2L), Signed(100L)]
  let source = cf_validity_source(Int64, attrs, raw)
  let read = source.physical_section("v", [0L], [4L])
  assert_eq(read.values, [Some(25.0), None, None, Some(100.0)])
  assert_eq(read.marked_missing, 1)
  assert_eq(read.outside_valid_range, 1)
  assert_eq(pack_physical([Some(100.0), None], Int64, attrs), [
    Signed(100L),
    Signed(-2L),
  ])
  assert_true(
    cf_validity_invalid(() => ignore(pack_physical([Some(101.0)], Int64, attrs))),
  )
}
