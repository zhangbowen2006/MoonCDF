///|
test "strided slices use the correct interleaved record offsets" {
  let dataset = open_bytes(write_bytes(sample_document(Cdf2)))
  let block = dataset.section("temperature", [0L, 1L], [2L, 1L], stride=[2L, 1L])
  assert_eq(block.shape, [2L, 1L])
  assert_eq(block.values, [Signed(20L), Signed(60L)])
  let empty = dataset.section("temperature", [3L, 0L], [0L, 2L])
  assert_eq(empty.values.length(), 0)
}

///|
test "shared dimension subsetting updates all affected variables" {
  let dataset = open_bytes(write_bytes(sample_document(Cdf5)))
  let selected = open_bytes(
    dataset.subset([{ dimension: "time", start: 1L, count: 2L, stride: 1L, }]),
  )
  assert_eq(selected.records, 2L)
  assert_eq(selected.values("quality"), [Signed(2L), Signed(-3L)])
  assert_eq(selected.values("temperature"), [
    Signed(30L),
    Signed(40L),
    Signed(50L),
    Signed(60L),
  ])
  assert_eq(selected.values("height"), dataset.values("height"))
}

///|
test "replacement is transactional and leaves the original input usable" {
  let dataset = open_bytes(write_bytes(sample_document(Cdf1)))
  let updated = open_bytes(
    dataset.replace_section("temperature", [1L, 0L], [1L, 2L], [
      Signed(-1L),
      Signed(-2L),
    ]),
  )
  assert_eq(updated.values("temperature"), [
    Signed(10L),
    Signed(20L),
    Signed(-1L),
    Signed(-2L),
    Signed(50L),
    Signed(60L),
  ])
  assert_eq(dataset.values("temperature")[2], Signed(30L))
  let rejected = try {
    let _ = dataset.replace_section("temperature", [9L, 0L], [1L, 2L], [
      Signed(0L),
      Signed(0L),
    ])
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
  assert_eq(dataset.values("temperature")[2], Signed(30L))
}

///|
test "transpose preserves exact values and validates a full permutation" {
  let dataset = open_bytes(write_bytes(sample_document(Cdf1)))
  let block = dataset.section("temperature", [0L, 0L], [3L, 2L])
  let swapped = transpose(block, [1, 0])
  assert_eq(swapped.shape, [2L, 3L])
  assert_eq(swapped.values, [
    Signed(10L),
    Signed(30L),
    Signed(50L),
    Signed(20L),
    Signed(40L),
    Signed(60L),
  ])
}
