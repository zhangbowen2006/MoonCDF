///|
test "histogram includes final edge and counts missing and outside separately" {
  let values = [
    Some(-1.0),
    Some(0.0),
    Some(1.0),
    Some(2.0),
    Some(3.0),
    Some(4.0),
    None,
  ]
  let result = histogram_values(values, [0, 1, 3])
  assert_eq(result.counts, [1L, 3L])
  assert_eq(result.underflow, 1L)
  assert_eq(result.overflow, 1L)
  assert_eq(result.missing, 1L)
  assert_eq(result.samples, 7L)
  assert_true(
    try {
      ignore(histogram_values(values, [1, 1]))
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      ignore(histogram_values(values, [2, 1]))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "tiled histogram equals the in-memory physical histogram" {
  let dataset = open_bytes(write_bytes(sample_document(Cdf2)))
  let edges : Array[Double] = [0, 20, 40, 80]
  let expected = histogram_values(
    dataset.physical_section("temperature", [0L, 0L], [3L, 2L]).values,
    edges,
  )
  let actual = dataset.histogram("temperature", edges, tile_values=2)
  assert_eq(actual.counts, expected.counts)
  assert_eq(actual.missing, expected.missing)
  assert_eq(actual.underflow, expected.underflow)
  assert_eq(actual.overflow, expected.overflow)
}
