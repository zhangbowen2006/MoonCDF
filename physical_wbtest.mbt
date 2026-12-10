///|
test "packing canonicalizes Float32 metadata before fill collision detection" {
  let attributes = [
    { name: "_FillValue", data_type: Float32, values: [Real(0.1)], },
  ]
  assert_true(
    try {
      ignore(pack_physical([Some(0.1)], Float32, attributes))
      false
    } catch {
      _ => true
    },
  )
  let packed = pack_physical([None], Float32, attributes)
  assert_true(
    packed[0] is Real(value) && value == Float::from_double(0.1).to_double(),
  )
}

///|
test "packing validates literal metadata storage ranges and rounding" {
  assert_true(
    try {
      ignore(
        pack_physical([None], Int8, [
          { name: "_FillValue", data_type: Int8, values: [Signed(200L)], },
        ]),
      )
      false
    } catch {
      _ => true
    },
  )
  let attributes = [
    { name: "scale_factor", data_type: Float32, values: [Real(0.1)], },
  ]
  let packed = pack_physical([Some(1.0)], Float64, attributes)
  assert_true(
    packed[0] is Real(value) &&
    value == 1.0 / Float::from_double(0.1).to_double(),
  )
}

///|
test "legacy NUL-terminated attributes decode without changing their raw bytes" {
  let attribute = text_attribute("bounds", "lat_bnds\u0000")
  assert_eq(attribute_text(attribute), "lat_bnds")
  assert_eq(attribute.values.length(), 9)
  assert_eq(attribute.values[8], Character(0))
}

///|
test "missing and validity checks precede scaling and offset" {
  let attrs : Array[Attribute] = [
    { name: "_FillValue", data_type: Int16, values: [Signed(-999L)], },
    {
      name: "valid_range",
      data_type: Int16,
      values: [Signed(0L), Signed(100L)],
    },
    { name: "scale_factor", data_type: Float64, values: [Real(0.1)], },
    { name: "add_offset", data_type: Float64, values: [Real(273.15)], },
  ]
  let block : DataBlock = {
    data_type: Int16,
    shape: [4L],
    values: [Signed(10L), Signed(-999L), Signed(200L), Signed(20L)],
  }
  let physical = decode_physical(block, attrs)
  assert_eq(physical.values, [Some(274.15), None, None, Some(275.15)])
  assert_eq(physical.marked_missing, 1)
  assert_eq(
    physical.missing,
    physical.marked_missing + physical.outside_valid_range + physical.nonfinite,
  )
  assert_eq(physical.outside_valid_range, 1)
  assert_eq(pack_physical([Some(274.15), None, Some(275.15)], Int16, attrs), [
    Signed(10L),
    Signed(-999L),
    Signed(20L),
  ])
}

///|
test "unsigned convention and ties-to-even packing are explicit" {
  let unsigned = [text_attribute("_Unsigned", "true")]
  let block : DataBlock = {
    data_type: Int8,
    shape: [2L],
    values: [Signed(-1L), Signed(2L)],
  }
  assert_eq(decode_physical(block, unsigned).values, [Some(255.0), Some(2.0)])
  assert_eq(
    pack_physical([Some(255.0), Some(2.0)], Int8, unsigned),
    block.values,
  )
  assert_eq(
    pack_physical([Some(2.5), Some(3.5), Some(-2.5), Some(-3.5)], Int16, []),
    [Signed(2L), Signed(4L), Signed(-2L), Signed(-4L)],
  )
}

///|
test "default fills nonfinite values and exact integer conversion are handled" {
  let block : DataBlock = {
    data_type: Float64,
    shape: [3L],
    values: [Real(9.969209968386869e36), Real(0.0 / 0.0), Real(2.0)],
  }
  let physical = decode_physical(block, [])
  assert_eq(physical.values, [None, None, Some(2.0)])
  assert_eq(physical.nonfinite, 1)
  let refused = try {
    let _ = numeric_value(Unsigned(18446744073709551615UL))
    false
  } catch {
    _ => true
  }
  assert_true(refused)
}

///|
test "statistics use finite observations and preserve the empty case" {
  let stats = summarize([Some(1.0), None, Some(2.0), Some(3.0)])
  assert_eq(stats.count, 3)
  assert_eq(stats.missing, 1)
  assert_eq(stats.mean, Some(2.0))
  assert_true(
    (stats.population_stddev.unwrap() - (2.0 / 3.0).sqrt()).abs() < 1.0e-12,
  )
  assert_eq(summarize([]).mean, None)
}
