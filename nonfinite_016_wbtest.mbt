///|
test "direct summary excludes nonfinite values with disjoint reason counts" {
  let values = [
    Some(1.0),
    None,
    Some(0.0 / 0.0),
    Some(1.0 / 0.0),
    Some(-1.0 / 0.0),
  ]
  let result = summarize(values)
  assert_eq(result.count, 1)
  assert_eq(result.missing, 4)
  assert_eq(result.marked_missing, 1)
  assert_eq(result.nonfinite, 3)
  assert_eq(result.outside_valid_range, 0)
  assert_eq(result.mean, Some(1.0))
  assert_true(values[2] is Some(value) && value.is_nan())
  assert_eq(summarize([Some(0.0 / 0.0), None]).mean, None)
}

///|
test "physical and every tile size preserve all exclusion reasons without mutation" {
  let bytes = write_bytes({
    format: Cdf2,
    dimensions: [{ name: "x", length: 6L, unlimited: false, }],
    attributes: [],
    variables: [
      {
        name: "v",
        data_type: Float64,
        dimensions: [0],
        attributes: [
          { name: "_FillValue", data_type: Float64, values: [Real(-999.0)], },
          {
            name: "valid_range",
            data_type: Float64,
            values: [Real(0.0), Real(10.0)],
          },
        ],
        values: [
          Real(1),
          Real(0.0 / 0.0),
          Real(1.0 / 0.0),
          Real(-1.0 / 0.0),
          Real(-999),
          Real(20),
        ],
      },
    ],
  })
  let before = Array::makei(bytes.length(), index => bytes[index])
  let source = open_bytes(bytes)
  let physical = source.physical_section("v", [0L], [6L])
  assert_eq(physical.missing, 5)
  assert_eq(physical.marked_missing, 1)
  assert_eq(physical.nonfinite, 3)
  assert_eq(physical.outside_valid_range, 1)
  for size in [1, 2, 3, 4, 6, 100] {
    let result = source.scan_summary("v", tile_values=size)
    let whole = physical.summarize()
    assert_eq(result.count, whole.count)
    assert_eq(result.missing, physical.missing)
    assert_eq(result.marked_missing, physical.marked_missing)
    assert_eq(result.nonfinite, physical.nonfinite)
    assert_eq(result.outside_valid_range, physical.outside_valid_range)
    assert_eq(result.mean, Some(1.0))
  }
  assert_eq(Array::makei(bytes.length(), index => bytes[index]), before)
  assert_true(source.values("v")[1] is Real(n) && n.is_nan())
}

///|
test "nonfinite missing marker wins over unmarked nonfinite reason" {
  let physical = decode_physical(
    {
      data_type: Float64,
      shape: [3L],
      values: [Real(0.0 / 0.0), Real(1.0 / 0.0), Real(1.0)],
    },
    [{ name: "_FillValue", data_type: Float64, values: [Real(0.0 / 0.0)], }],
  )
  let result = physical.summarize()
  assert_eq(result.count, 1)
  assert_eq(result.missing, 2)
  assert_eq(result.marked_missing, 1)
  assert_eq(result.nonfinite, 1)
  assert_eq(result.outside_valid_range, 0)
}

///|
test "physical summary rejects mutated values with stale reason counters" {
  let physical = decode_physical(
    { data_type: Float64, shape: [1L], values: [Real(1.0)], },
    [],
  )
  physical.values[0] = None
  assert_true(
    try {
      ignore(physical.summarize())
      false
    } catch {
      _ => true
    },
  )
  physical.values[0] = Some(0.0 / 0.0)
  assert_true(
    try {
      ignore(physical.summarize())
      false
    } catch {
      _ => true
    },
  )
}
