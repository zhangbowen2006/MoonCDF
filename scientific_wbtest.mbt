///|
test "empty character variables cannot bypass numeric scan type validation" {
  let source = open_bytes(
    write_bytes({
      format: Cdf2,
      attributes: [],
      dimensions: [{ name: "time", length: 0L, unlimited: true, }],
      variables: [
        {
          name: "label",
          data_type: Char8,
          dimensions: [0],
          attributes: [],
          values: [],
        },
      ],
    }),
  )
  assert_true(
    try {
      ignore(source.scan_summary("label"))
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      ignore(source.histogram("label", [0, 1]))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "fixed-width text retains Unicode bytes, embedded NUL and space" {
  let block = encode_text([3L], ["北京", "a\u0000b ", ""], 8)
  assert_eq(block.shape, [3L, 8L])
  assert_eq(decode_text(block).values, ["北京", "a\u0000b ", ""])
  assert_eq(decode_text(block, trim_spaces=true).values, [
    "北京", "a\u0000b", "",
  ])
  let latin = encode_text([1L], ["café"], 4, encoding=Latin1)
  assert_eq(decode_text(latin, encoding=Latin1).values, ["café"])
  assert_true(
    try {
      ignore(decode_text(latin))
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      ignore(encode_text([1L], ["北京"], 2))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "CF mask/value flags preserve high 64-bit bits without float conversion" {
  let attrs = [
    text_attribute("flag_meanings", "high low mode"),
    {
      name: "flag_masks",
      data_type: UInt64,
      values: [Unsigned(9223372036854775808UL), Unsigned(1UL), Unsigned(12UL)],
    },
    {
      name: "flag_values",
      data_type: UInt64,
      values: [Unsigned(9223372036854775808UL), Unsigned(1UL), Unsigned(8UL)],
    },
  ]
  let flags = decode_flags(
    {
      data_type: UInt64,
      shape: [3L],
      values: [
        Unsigned(9223372036854775817UL),
        Unsigned(0UL),
        UInt64.fill_value(),
      ],
    },
    attrs,
  )
  assert_eq(flags.values, [Some(["high", "low", "mode"]), Some([]), None])
}

///|
test "CF independent masks and enumerated values use distinct semantics" {
  let block : DataBlock = {
    data_type: Int8,
    shape: [3L],
    values: [Signed(1L), Signed(3L), Signed(-127L)],
  }
  let meanings = text_attribute("flag_meanings", "a b")
  let bits = decode_flags(block, [
    meanings,
    { name: "_FillValue", data_type: Int8, values: [Signed(-127L)], },
    { name: "flag_masks", data_type: Int8, values: [Signed(1L), Signed(2L)], },
  ])
  assert_eq(bits.values, [Some(["a"]), Some(["a", "b"]), None])
  let enumeration = decode_flags(block, [
    meanings,
    { name: "_FillValue", data_type: Int8, values: [Signed(-127L)], },
    { name: "flag_values", data_type: Int8, values: [Signed(1L), Signed(3L)], },
  ])
  assert_eq(enumeration.values, [Some(["a"]), Some(["b"]), None])
}

///|
test "tile traversal covers edges and supports early cancellation" {
  let dataset = open_bytes(write_bytes(sample_document(Cdf2)))
  let plan = dataset.plan_tiles("temperature", [2L, 1L])
  assert_eq(plan.tiles, 4)
  assert_eq(plan.values, 6L)
  let mut seen = 0
  let origins : Array[Array[Int64]] = []
  dataset.for_each_tile("temperature", [2L, 1L], (origin, block) => {
    seen += block.values.length()
    origins.push(origin)
  })
  assert_eq(seen, 6)
  assert_eq(origins, [[0L, 0L], [0L, 1L], [2L, 0L], [2L, 1L]])
  let mut visits = 0
  let stopped = try {
    dataset.for_each_tile("temperature", [1L, 1L], (_origin, _block) => {
      visits += 1
      if visits == 2 {
        raise Invalid("cancel scan")
      }
    })
    false
  } catch {
    _ => true
  }
  assert_true(stopped)
  assert_eq(visits, 2)
  let full = summarize(
    dataset.physical_section("temperature", [0L, 0L], [3L, 2L]).values,
  )
  let tiled = dataset.scan_summary("temperature", tile_values=2)
  assert_eq(tiled.count, full.count)
  assert_eq(tiled.missing, full.missing)
  assert_true((tiled.mean.unwrap() - full.mean.unwrap()).abs() < 1.0e-10)
  assert_true(
    (tiled.population_stddev.unwrap() - full.population_stddev.unwrap()).abs() <
    1.0e-10,
  )
}
