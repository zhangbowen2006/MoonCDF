///|
test "CSV export respects the same total cell budget as its importer" {
  let shape = Array::make(10, 1L)
  shape[9] = 100000L
  let block : DataBlock = {
    data_type: Int8,
    shape,
    values: Array::make(100000, Signed(1L)),
  }
  let refused = try {
    ignore(block_csv(block))
    false
  } catch {
    ResourceLimit(_) => true
    _ => false
  }
  assert_true(refused)
  shape[9] = 2L
  let small = { ..block, shape, values: [Signed(1L), Signed(2L)], }
  assert_eq(parse_block_csv(block_csv(small), Int8, shape).values, small.values)
}

///|
test "CSV input byte budget accounts for multibyte UTF-8" {
  let text = String::repeat(String::make(1000, '中') + ",", 6000)
  assert_true(text.length() < 16777216)
  let refused = try {
    ignore(parse_csv_rows(text))
    false
  } catch {
    ResourceLimit(_) => true
    _ => false
  }
  assert_true(refused)
}

///|
test "CSV quotes, embedded lines, CRLF, trailing empty fields and malformed endings" {
  assert_eq(
    parse_csv_rows("a,\"b,b\",\"line\nnext\"\r\n\"quote\"\"here\",,\r\n"),
    [["a", "b,b", "line\nnext"], ["quote\"here", "", ""]],
  )
  assert_eq(parse_csv_rows(""), [])
  assert_eq(parse_csv_rows("a,"), [["a", ""]])
  for input in ["\"open", "a\"b", "\"closed\"x", "a\rb"] {
    assert_true(
      try {
        ignore(parse_csv_rows(input))
        false
      } catch {
        _ => true
      },
    )
  }
}

///|
test "raw CSV preserves 64-bit values, coordinates, empty blocks and NaNs" {
  let block : DataBlock = {
    data_type: UInt64,
    shape: [2L],
    values: [Unsigned(18446744073709551615UL), Unsigned(9007199254740993UL)],
  }
  let csv = block_csv(block, start=[10L], stride=[3L])
  assert_eq(
    csv, "axis_0,value\r\n10,18446744073709551615\r\n13,9007199254740993\r\n",
  )
  assert_eq(
    parse_block_csv(csv, UInt64, [2L], start=[10L], stride=[3L]).values,
    block.values,
  )
  assert_eq(parse_block_csv("axis_0,value\r\n", Int8, [0L]).values, [])
  let nan = parse_block_csv("value\r\nNaN\r\n", Float64, [])
  assert_true(nan.values[0] is Real(value) && value.is_nan())
  assert_true(
    try {
      ignore(parse_block_csv(csv, UInt64, [2L]))
      false
    } catch {
      _ => true
    },
  )
}
