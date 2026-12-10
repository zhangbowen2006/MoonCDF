///|
test "summary and reduction avoid representable standard deviation underflow and overflow" {
  for scale in [1.0e-200, 1.0e200, 1.7976931348623157e308] {
    let values = [Some(scale), Some(-scale)]
    let summary = summarize(values)
    assert_true(
      summary.population_stddev is Some(sd) &&
      (sd / scale - 1.0).abs() < 1.0e-14,
    )
    assert_eq(summary.mean, Some(0.0))
    let reduced = reduce_physical([2L], values, [0], PopulationStddev)
    assert_true(
      reduced.values[0] is Some(sd) && (sd / scale - 1.0).abs() < 1.0e-14,
    )
  }
}

///|
test "exact reductions isolate groups and retain singleton and empty groups" {
  let values = [
    Some(1.0e16),
    None,
    Some(3.0),
    None,
    Some(1.0),
    Some(2.0),
    Some(4.0),
    None,
    Some(-1.0e16),
    None,
    Some(5.0),
    None,
  ]
  let sum = reduce_physical([3L, 4L], values, [0], Sum)
  assert_eq(sum.values, [Some(1.0), Some(2.0), Some(12.0), None])
  assert_eq(sum.counts, [3, 1, 3, 0])
  assert_eq(reduce_physical([3L, 4L], values, [0], Mean).values, [
    Some(1.0 / 3.0),
    Some(2.0),
    Some(4.0),
    None,
  ])
}

///|
test "small spread around a large offset retains its standard deviation" {
  let summary = summarize([Some(10000000000000000.0), Some(10000000000000002.0)])
  assert_eq(summary.population_stddev, Some(1.0))
  let values = [
    Some(10000000000000000.0),
    Some(10000000000000002.0),
    Some(10000000000000004.0),
    Some(10000000000000006.0),
  ]
  assert_true(
    summarize(values).population_stddev is Some(sd) &&
    (sd / 5.0.sqrt() - 1.0).abs() < 1.0e-14,
  )
  assert_true(
    reduce_physical([4L], values, [0], PopulationStddev).values[0] is Some(sd) &&
    (sd / 5.0.sqrt() - 1.0).abs() < 1.0e-14,
  )
}

///|
test "tiled moments match stable whole-array moments across tiny and huge inputs" {
  for scale in [1.0e-200, 1.0e200, 1.7976931348623157e308] {
    let source = open_bytes(
      write_bytes({
        format: Cdf2,
        attributes: [],
        dimensions: [{ name: "x", length: 2L, unlimited: false, }],
        variables: [
          {
            name: "v",
            data_type: Float64,
            dimensions: [0],
            // These fixtures deliberately exercise the entire finite Float64
            // domain, rather than the smaller CF default-fill validity range.
            attributes: [
              {
                name: "valid_range",
                data_type: Float64,
                values: [
                  Real(-1.7976931348623157e308),
                  Real(1.7976931348623157e308),
                ],
              },
            ],
            values: [Real(scale), Real(-scale)],
          },
        ],
      }),
    )
    for size in [1, 2] {
      let summary = source.scan_summary("v", tile_values=size)
      assert_true(
        summary.population_stddev is Some(sd) &&
        (sd / scale - 1.0).abs() < 1.0e-14,
      )
    }
  }
}

///|
test "zero-sized array products validate all axes without intermediate overflow" {
  assert_eq(shape_count([2000000L, 0L], 1000000L), 0L)
  assert_eq(
    shape_count([0L, 9223372036854775807L, 9223372036854775807L], 0L),
    0L,
  )
  assert_true(
    try {
      ignore(shape_count([0L, -1L], 1000000L))
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      ignore(shape_count([], 0L))
      false
    } catch {
      _ => true
    },
  )
  let block : DataBlock = {
    data_type: Float64,
    shape: [0L, 2000000L],
    values: [],
  }
  let transposed = transpose(block, [1, 0])
  let reduced = reduce_physical(transposed.shape, [], [0], Mean)
  assert_eq(reduced.shape, [0L])
  assert_eq(reduced.values, [])
}

///|
test "zero-sized transpose does not require unreachable address strides" {
  let block : DataBlock = {
    data_type: Int8,
    shape: [0L, 9223372036854775807L, 9223372036854775807L],
    values: [],
  }
  let result = transpose(block, [2, 1, 0])
  assert_eq(result.values, [])
  assert_eq(result.shape, [9223372036854775807L, 9223372036854775807L, 0L])
}

///|
test "empty identity reductions do not calculate unreachable group weights" {
  for
    shape in [
      [0L, 2000000L],
      [2000000L, 0L],
      [0L, 9223372036854775807L, 9223372036854775807L],
    ] {
    for operation in [Mean, Minimum, Maximum, Sum, Count, PopulationStddev] {
      for keep in [false, true] {
        let result = reduce_physical(
          shape,
          [],
          [],
          operation,
          keep_dimensions=keep,
        )
        assert_eq(result.shape, shape)
        assert_eq(result.values, [])
        assert_eq(result.counts, [])
      }
    }
  }
}
