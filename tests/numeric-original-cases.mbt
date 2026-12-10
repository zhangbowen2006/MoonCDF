test "cancellation mean retains small observation" {
  let stats = @cdf.summarize([Some(1.0e16), Some(1.0), Some(-1.0e16)])
  assert_eq(stats.mean, Some(1.0 / 3.0))
}

test "cancellation sum retains small observation" {
  let result = @cdf.reduce_physical([3L], [Some(1.0e16), Some(1.0), Some(-1.0e16)], [0], @cdf.Sum)
  assert_eq(result.values, [Some(1.0)])
}

test "nonfinite summary counts and excludes observation" {
  let stats = @cdf.summarize([Some(1.0), Some(0.0 / 0.0)])
  assert_eq(stats.mean, Some(1.0))
  assert_eq(stats.count, 1)
  assert_eq(stats.missing, 1)
}

test "physical and tiled missing counts describe same observations" {
  let source = @cdf.open_bytes(@cdf.write_bytes({
    format: @cdf.Cdf2,
    dimensions: [{ name: "x", length: 2L, unlimited: false }],
    attributes: [],
    variables: [{ name: "v", data_type: @cdf.Float64, dimensions: [0], attributes: [], values: [@cdf.Real(1.0), @cdf.Real(0.0 / 0.0)] }],
  }))
  let physical = source.physical_section("v", [0L], [2L])
  let scanned = source.scan_summary("v", tile_values=1)
  assert_eq(physical.missing, scanned.missing)
}
