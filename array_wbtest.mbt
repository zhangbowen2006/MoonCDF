///|
test "multi-axis reduction excludes missing values and preserves remaining order" {
  let values = [Some(1.0), None, Some(3.0), Some(4.0), Some(5.0), Some(6.0)]
  let by_column = reduce_physical([2L, 3L], values, [0], Mean)
  assert_eq(by_column.shape, [3L])
  assert_eq(by_column.values, [Some(2.5), Some(5.0), Some(4.5)])
  assert_eq(by_column.counts, [2, 1, 2])
  let total = reduce_physical(
    [2L, 3L],
    values,
    [0, 1],
    Sum,
    keep_dimensions=true,
  )
  assert_eq(total.shape, [1L, 1L])
  assert_eq(total.values, [Some(19.0)])
  assert_eq(reduce_physical([0L, 3L], [], [0], Mean).values, [None, None, None])
  assert_eq(reduce_physical([0L, 3L], [], [0], Count).values, [
    Some(0.0),
    Some(0.0),
    Some(0.0),
  ])
}

///|
test "reductions reject duplicate axes, nonfinite input and overflowing sum" {
  for mode in 0..<3 {
    let refused = try {
      if mode == 0 {
        ignore(reduce_physical([1L], [Some(1.0)], [0, 0], Mean))
      } else if mode == 1 {
        ignore(reduce_physical([1L], [Some(0.0 / 0.0)], [0], Mean))
      } else {
        ignore(reduce_physical([2L], [Some(1.0e308), Some(1.0e308)], [0], Sum))
      }
      false
    } catch {
      _ => true
    }
    assert_true(refused)
  }
}

///|
test "coordinate windows preserve descending coordinates and inclusive bounds" {
  let doc : Document = {
    format: Cdf2,
    dimensions: [{ name: "lat", length: 5L, unlimited: false, }],
    attributes: [],
    variables: [
      {
        name: "lat",
        data_type: Float64,
        dimensions: [0],
        attributes: [],
        values: [Real(80), Real(40), Real(0), Real(-40), Real(-80)],
      },
    ],
  }
  let data = open_bytes(write_bytes(doc))
  let selected = data.coordinate_window("lat", -40, 40)
  assert_eq(selected.start, 1L)
  assert_eq(selected.count, 3L)
  assert_eq(data.section("lat", [selected.start], [selected.count]).values, [
    Real(40),
    Real(0),
    Real(-40),
  ])
  assert_eq(data.coordinate_window("lat", 81, 90).count, 0L)
  assert_eq(data.coordinate_window("lat", -80, 80, stride=2L).count, 3L)
}
