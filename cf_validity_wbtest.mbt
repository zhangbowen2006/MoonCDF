///|
fn cf_validity_block(kind : DataType, values : Array[Value]) -> DataBlock {
  { data_type: kind, shape: [values.length().to_int64()], values, }
}

///|
fn cf_validity_source(
  kind : DataType,
  attributes : Array[Attribute],
  values : Array[Value],
) -> Dataset raise CdfError {
  open_bytes(
    write_bytes({
      format: Cdf5,
      attributes: [],
      dimensions: [
        { name: "x", length: values.length().to_int64(), unlimited: false, },
      ],
      variables: [
        { name: "v", data_type: kind, dimensions: [0], attributes, values, },
      ],
    }),
  )
}

///|
fn cf_validity_invalid(action : () -> Unit raise CdfError) -> Bool {
  try {
    action()
    false
  } catch {
    Invalid(_) => true
    _ => false
  }
}

///|
test "CF flags reject conflicting validity metadata while raw reads remain usable" {
  for name in ["valid_min", "valid_max"] {
    let attrs = [
      text_attribute("flag_meanings", "odd"),
      { name: "flag_masks", data_type: Int16, values: [Signed(1L)], },
      {
        name: "valid_range",
        data_type: Int16,
        values: [Signed(0L), Signed(100L)],
      },
      { name, data_type: Int16, values: [Signed(50L)], },
    ]
    let source = cf_validity_source(Int16, attrs, [Signed(50L)])
    assert_eq(source.section("v", [0L], [1L]).values, [Signed(50L)])
    assert_true(
      cf_validity_invalid(() => {
        ignore(decode_flags(cf_validity_block(Int16, [Signed(50L)]), attrs))
      }),
    )
    assert_true(
      cf_validity_invalid(() => ignore(source.flag_section("v", [0L], [1L]))),
    )
  }
}

///|
test "CF flags preserve all byte patterns without an explicit fill" {
  let signed : Array[Value] = []
  let unsigned : Array[Value] = []
  for index in 0..<256 {
    signed.push(Signed((index - 128).to_int64()))
    unsigned.push(Unsigned(index.to_uint64()))
  }
  for
    (kind, raw, mask) in [
      (Int8, signed, Signed(-128L)),
      (UInt8, unsigned, Unsigned(128UL)),
    ] {
    let attrs = [
      text_attribute("flag_meanings", "high"),
      { name: "flag_masks", data_type: kind, values: [mask], },
    ]
    let decoded = decode_flags(cf_validity_block(kind, raw), attrs)
    assert_true(!decoded.values.any(value => value is None))
    assert_eq(
      decoded.values[127],
      if kind == Int8 {
        Some(["high"])
      } else {
        Some([])
      },
    )
    assert_eq(
      decoded.values[128],
      if kind == Int8 {
        Some([])
      } else {
        Some(["high"])
      },
    )
    let source = cf_validity_source(kind, attrs, raw)
    assert_eq(source.flag_section("v", [0L], [256L]).values, decoded.values)
    if kind == Int8 {
      attrs.push(text_attribute("_Unsigned", "true"))
      assert_true(
        !decode_flags(cf_validity_block(kind, raw), attrs).values.any(value => {
          value is None
        }),
      )
    }
    let fill = if kind == Int8 { Signed(-127L) } else { Unsigned(255UL) }
    attrs.push({ name: "_FillValue", data_type: kind, values: [fill], })
    let explicit = decode_flags(cf_validity_block(kind, raw), attrs)
    assert_eq(explicit.values[if kind == Int8 { 1 } else { 255 }], None)
  }
}

///|
test "CF flags infer integer fill bounds with exact 64 bit comparisons" {
  for
    (kind, raw, expected) in [
      (
        Int16,
        [Signed(-32768L), Signed(-32767L), Signed(-32766L), Signed(-1L)],
        [None, None, Some([]), Some(["odd"])],
      ),
      (
        Int64,
        [
          Signed(-9223372036854775808L),
          Signed(-9223372036854775807L),
          Signed(-9223372036854775806L),
          Signed(-1L),
        ],
        [None, None, None, Some(["odd"])],
      ),
      (
        UInt64,
        [
          Unsigned(18446744073709551613UL),
          Unsigned(18446744073709551614UL),
          Unsigned(18446744073709551615UL),
          Unsigned(0UL),
        ],
        [Some(["odd"]), None, None, Some([])],
      ),
    ] {
    let mask = if kind == UInt64 { Unsigned(1UL) } else { Signed(1L) }
    let attrs = [
      text_attribute("flag_meanings", "odd"),
      { name: "flag_masks", data_type: kind, values: [mask], },
    ]
    assert_eq(
      decode_flags(cf_validity_block(kind, raw), attrs).values,
      expected,
    )
    assert_eq(
      cf_validity_source(kind, attrs, raw).flag_section("v", [0L], [4L]).values,
      expected,
    )
  }
  let unsigned_attrs = [
    text_attribute("flag_meanings", "odd"),
    text_attribute("_Unsigned", "true"),
    { name: "flag_masks", data_type: Int64, values: [Signed(1L)], },
  ]
  assert_eq(
    decode_flags(
      cf_validity_block(Int64, [
        Signed(-9223372036854775807L),
        Signed(-9223372036854775806L),
        Signed(-1L),
        Signed(0L),
      ]),
      unsigned_attrs,
    ).values,
    [Some(["odd"]), None, None, Some([])],
  )
  let custom_attrs = [
    text_attribute("flag_meanings", "odd"),
    { name: "flag_masks", data_type: Int16, values: [Signed(1L)], },
    { name: "_FillValue", data_type: Int16, values: [Signed(-999L)], },
  ]
  let custom_values = [
    Signed(-1000L),
    Signed(-999L),
    Signed(-998L),
    Signed(-997L),
  ]
  assert_eq(
    decode_flags(cf_validity_block(Int16, custom_values), custom_attrs).values,
    [None, None, Some([]), Some(["odd"])],
  )
  custom_attrs.push({
    name: "valid_max",
    data_type: Int16,
    values: [Signed(1000L)],
  })
  assert_eq(
    decode_flags(cf_validity_block(Int16, custom_values), custom_attrs).values,
    [Some([]), None, Some([]), Some(["odd"])],
  )
}

///|
test "CF implicit negative integer fill bounds reject values below fill" {
  let attrs = [
    { name: "_FillValue", data_type: Int16, values: [Signed(-999L)], },
  ]
  let decoded = decode_physical(
    cf_validity_block(Int16, [Signed(-1000L), Signed(-999L), Signed(-998L)]),
    attrs,
  )
  assert_eq(decoded.values, [None, None, Some(-998.0)])
  assert_eq(decoded.marked_missing, 1)
  assert_eq(
    decoded.missing,
    decoded.marked_missing + decoded.outside_valid_range + decoded.nonfinite,
  )
  assert_eq(decoded.outside_valid_range, 1)
  assert_eq(decoded.nonfinite, 0)
  assert_eq(pack_physical([Some(-998.0), None], Int16, attrs), [
    Signed(-998L),
    Signed(-999L),
  ])
  assert_true(
    cf_validity_invalid(() => {
      ignore(pack_physical([Some(-1000.0)], Int16, attrs))
    }),
  )
}

///|
test "CF implicit positive and zero integer fill bounds use the correct side" {
  let positive = [
    { name: "_FillValue", data_type: Int16, values: [Signed(999L)], },
  ]
  assert_eq(
    decode_physical(
      cf_validity_block(Int16, [Signed(998L), Signed(999L), Signed(1000L)]),
      positive,
    ).values,
    [Some(998.0), None, None],
  )
  assert_eq(pack_physical([Some(998.0)], Int16, positive), [Signed(998L)])
  assert_true(
    cf_validity_invalid(() => {
      ignore(pack_physical([Some(1000.0)], Int16, positive))
    }),
  )
  let zero = [{ name: "_FillValue", data_type: Int16, values: [Signed(0L)], }]
  assert_eq(
    decode_physical(
      cf_validity_block(Int16, [Signed(-1L), Signed(0L), Signed(1L)]),
      zero,
    ).values,
    [None, None, Some(1.0)],
  )
  assert_true(
    cf_validity_invalid(() => ignore(pack_physical([Some(-1.0)], Int16, zero))),
  )
}

///|
test "CF default signed integer fills exclude the lower storage extreme" {
  for
    (kind, values, expected) in [
      (
        Int16,
        [Signed(-32768L), Signed(-32767L), Signed(-32766L)],
        [None, None, Some(-32766.0)],
      ),
      (
        Int32,
        [Signed(-2147483648L), Signed(-2147483647L), Signed(-2147483646L)],
        [None, None, Some(-2147483646.0)],
      ),
    ] {
    let decoded = decode_physical(cf_validity_block(kind, values), [])
    assert_eq(decoded.values, expected)
    assert_eq(decoded.marked_missing, 1)
    assert_eq(
      decoded.missing,
      decoded.marked_missing + decoded.outside_valid_range + decoded.nonfinite,
    )
    assert_eq(decoded.outside_valid_range, 1)
  }
}

///|
test "CF explicit byte fills do infer a bound" {
  let attrs = [
    { name: "_FillValue", data_type: Int8, values: [Signed(-127L)], },
  ]
  assert_eq(
    decode_physical(
      cf_validity_block(Int8, [Signed(-128L), Signed(-127L), Signed(-126L)]),
      attrs,
    ).values,
    [None, None, Some(-126.0)],
  )
  assert_true(
    cf_validity_invalid(() => ignore(pack_physical([Some(-128.0)], Int8, attrs))),
  )
}

///|
test "CF byte variables without an explicit fill preserve every bit pattern" {
  let signed : Array[Value] = []
  let unsigned : Array[Value] = []
  for index in 0..<256 {
    signed.push(Signed((index - 128).to_int64()))
    unsigned.push(Unsigned(index.to_uint64()))
  }
  let reinterpreted = [text_attribute("_Unsigned", "true")]
  for
    (kind, attrs, raw) in [
      (Int8, [], signed),
      (Int8, reinterpreted, signed),
      (UInt8, [], unsigned),
    ] {
    let source = cf_validity_source(kind, attrs, raw)
    assert_eq(source.section("v", [0L], [256L]).values, raw)
    let decoded = source.physical_section("v", [0L], [256L])
    assert_true(!decoded.values.any(value => value is None))
    assert_eq(decoded.marked_missing, 0)
    assert_eq(
      decoded.missing,
      decoded.marked_missing + decoded.outside_valid_range + decoded.nonfinite,
    )
    assert_eq(decoded.outside_valid_range, 0)
    assert_eq(pack_physical(decoded.values, kind, attrs), raw)
    let scanned = source.scan_summary("v", tile_values=7)
    assert_eq(scanned.count, 256)
    assert_eq(scanned.missing, 0)
    assert_true(
      cf_validity_invalid(() => ignore(pack_physical([None], kind, attrs))),
    )
  }
}

///|
test "CF byte missing markers require explicit metadata even with validity bounds" {
  let minimum = [
    { name: "valid_min", data_type: Int8, values: [Signed(-128L)], },
  ]
  assert_eq(
    decode_physical(
      cf_validity_block(Int8, [Signed(-128L), Signed(-127L), Signed(127L)]),
      minimum,
    ).values,
    [Some(-128.0), Some(-127.0), Some(127.0)],
  )
  let missing = [
    { name: "missing_value", data_type: Int8, values: [Signed(-128L)], },
  ]
  assert_eq(
    decode_physical(
      cf_validity_block(Int8, [Signed(-128L), Signed(-127L), Signed(127L)]),
      missing,
    ).values,
    [None, Some(-127.0), Some(127.0)],
  )
  assert_eq(pack_physical([Some(-127.0)], Int8, missing), [Signed(-127L)])
  assert_true(
    cf_validity_invalid(() => ignore(pack_physical([None], Int8, missing))),
  )
  assert_true(
    cf_validity_invalid(() => ignore(pack_physical([None], Int8, minimum))),
  )
  for (kind, fill) in [(Int8, Signed(-127L)), (UInt8, Unsigned(255UL))] {
    let attrs = [{ name: "_FillValue", data_type: kind, values: [fill], }]
    assert_eq(pack_physical([None], kind, attrs), [fill])
    assert_eq(decode_physical(cf_validity_block(kind, [fill]), attrs).values, [
      None,
    ])
  }
}

///|
test "CF explicit validity disables all implicit bounds including the other side" {
  let fill : Attribute = {
    name: "_FillValue",
    data_type: Int16,
    values: [Signed(-999L)],
  }
  let minimum : Attribute = {
    name: "valid_min",
    data_type: Int16,
    values: [Signed(-2000L)],
  }
  let maximum : Attribute = {
    name: "valid_max",
    data_type: Int16,
    values: [Signed(1000L)],
  }
  let range : Attribute = {
    name: "valid_range",
    data_type: Int16,
    values: [Signed(-2000L), Signed(1000L)],
  }
  for attrs in [[fill, minimum], [fill, maximum], [fill, range]] {
    assert_eq(
      decode_physical(
        cf_validity_block(Int16, [Signed(-1000L), Signed(-999L), Signed(0L)]),
        attrs,
      ).values,
      [Some(-1000.0), None, Some(0.0)],
    )
    assert_eq(pack_physical([Some(-1000.0)], Int16, attrs), [Signed(-1000L)])
  }
  let positive = [
    { name: "_FillValue", data_type: Int16, values: [Signed(999L)], },
    minimum,
  ]
  assert_eq(
    decode_physical(cf_validity_block(Int16, [Signed(1000L)]), positive).values,
    [Some(1000.0)],
  )
}

///|
test "CF missing_value markers do not supply an implicit validity boundary" {
  let attrs = [
    {
      name: "missing_value",
      data_type: Int16,
      values: [Signed(-999L), Signed(999L)],
    },
  ]
  let decoded = decode_physical(
    cf_validity_block(Int16, [
      Signed(-1000L),
      Signed(-999L),
      Signed(999L),
      Signed(1000L),
    ]),
    attrs,
  )
  assert_eq(decoded.values, [Some(-1000.0), None, None, Some(1000.0)])
  assert_eq(decoded.marked_missing, 2)
  assert_eq(
    decoded.missing,
    decoded.marked_missing + decoded.outside_valid_range + decoded.nonfinite,
  )
  assert_eq(decoded.outside_valid_range, 0)
}

///|
test "CF conflicting validity metadata is Invalid in every physical entry point" {
  let range : Attribute = {
    name: "valid_range",
    data_type: Int16,
    values: [Signed(0L), Signed(100L)],
  }
  for
    conflicting in [
      [{ name: "valid_min", data_type: Int16, values: [Signed(0L)], }],
      [{ name: "valid_max", data_type: Int16, values: [Signed(100L)], }],
      [
        { name: "valid_min", data_type: Int16, values: [Signed(0L)], },
        { name: "valid_max", data_type: Int16, values: [Signed(100L)], },
      ],
    ] {
    let attrs = [range]
    for attribute in conflicting {
      attrs.push(attribute)
    }
    let values = [Signed(50L)]
    let source = cf_validity_source(Int16, attrs, values)
    assert_eq(source.section("v", [0L], [1L]).values, values)
    assert_true(
      cf_validity_invalid(() => {
        ignore(decode_physical(cf_validity_block(Int16, values), attrs))
      }),
    )
    assert_true(
      cf_validity_invalid(() => ignore(source.physical_section("v", [0L], [1L]))),
    )
    assert_true(
      cf_validity_invalid(() => ignore(source.scan_summary("v", tile_values=1))),
    )
    assert_true(
      cf_validity_invalid(() => ignore(source.histogram("v", [0.0, 100.0]))),
    )
    assert_true(
      cf_validity_invalid(() => {
        ignore(pack_physical([Some(50.0)], Int16, attrs))
      }),
    )
    assert_true(
      cf_validity_invalid(() => ignore(pack_physical([], Int16, attrs))),
    )
  }
}

///|
test "CF unsigned reinterpretation selects fill bounds in the unsigned storage domain" {
  let unsigned = text_attribute("_Unsigned", "true")
  let positive_fill = [
    unsigned,
    { name: "_FillValue", data_type: Int16, values: [Signed(-2L)], },
  ]
  assert_eq(
    decode_physical(
      cf_validity_block(Int16, [
        Signed(0L),
        Signed(-3L),
        Signed(-2L),
        Signed(-1L),
      ]),
      positive_fill,
    ).values,
    [Some(0.0), Some(65533.0), None, None],
  )
  assert_eq(pack_physical([Some(65533.0)], Int16, positive_fill), [Signed(-3L)])
  assert_true(
    cf_validity_invalid(() => {
      ignore(pack_physical([Some(65535.0)], Int16, positive_fill))
    }),
  )
  let zero_fill = [
    unsigned,
    { name: "_FillValue", data_type: Int16, values: [Signed(0L)], },
  ]
  assert_eq(
    decode_physical(
      cf_validity_block(Int16, [Signed(0L), Signed(1L), Signed(-1L)]),
      zero_fill,
    ).values,
    [None, Some(1.0), Some(65535.0)],
  )
  assert_eq(
    decode_physical(
      cf_validity_block(Int16, [
        Signed(-32768L),
        Signed(-32767L),
        Signed(-32766L),
        Signed(0L),
      ]),
      [unsigned],
    ).values,
    [Some(32768.0), None, None, Some(0.0)],
  )
}

///|
test "CF native unsigned integer fills use the same inferred storage bounds" {
  let attrs = [
    { name: "_FillValue", data_type: UInt16, values: [Unsigned(100UL)], },
  ]
  assert_eq(
    decode_physical(
      cf_validity_block(UInt16, [
        Unsigned(99UL),
        Unsigned(100UL),
        Unsigned(101UL),
      ]),
      attrs,
    ).values,
    [Some(99.0), None, None],
  )
  assert_true(
    cf_validity_invalid(() => {
      ignore(pack_physical([Some(101.0)], UInt16, attrs))
    }),
  )
  for
    (kind, values, expected) in [
      (UInt8, [Unsigned(254UL), Unsigned(255UL)], [Some(254.0), Some(255.0)]),
      (UInt16, [Unsigned(65534UL), Unsigned(65535UL)], [Some(65534.0), None]),
      (
        UInt32,
        [Unsigned(4294967294UL), Unsigned(4294967295UL)],
        [Some(4294967294.0), None],
      ),
    ] {
    assert_eq(
      decode_physical(cf_validity_block(kind, values), []).values,
      expected,
    )
  }
}

///|
test "CF inferred 64 bit bounds do not require inexact fill conversion to Float64" {
  let signed_values = [
    Signed(-9223372036854775808L),
    Signed(-9223372036854775807L),
    Signed(-9223372036854775806L),
    Signed(0L),
    Signed(42L),
  ]
  let signed = decode_physical(cf_validity_block(Int64, signed_values), [])
  assert_eq(signed.values, [None, None, None, Some(0.0), Some(42.0)])
  assert_eq(signed.marked_missing, 1)
  assert_eq(
    signed.missing,
    signed.marked_missing + signed.outside_valid_range + signed.nonfinite,
  )
  assert_eq(signed.outside_valid_range, 2)
  let unsigned_values = [
    Unsigned(0UL),
    Unsigned(42UL),
    Unsigned(18446744073709551614UL),
    Unsigned(18446744073709551615UL),
  ]
  let unsigned = decode_physical(cf_validity_block(UInt64, unsigned_values), [])
  assert_eq(unsigned.values, [Some(0.0), Some(42.0), None, None])
  assert_eq(unsigned.marked_missing, 1)
  assert_eq(
    unsigned.missing,
    unsigned.marked_missing + unsigned.outside_valid_range + unsigned.nonfinite,
  )
  assert_eq(unsigned.outside_valid_range, 1)
  for (kind, raw) in [(Int64, signed_values), (UInt64, unsigned_values)] {
    let source = cf_validity_source(kind, [], raw)
    assert_eq(source.section("v", [0L], [raw.length().to_int64()]).values, raw)
    let scanned = source.scan_summary("v", tile_values=1)
    assert_eq(scanned.count, 2)
    assert_eq(scanned.mean, Some(21.0))
    assert_eq(scanned.missing, raw.length() - 2)
  }
  assert_eq(pack_physical([Some(42.0), None], Int64, []), [
    Signed(42L),
    Signed(-9223372036854775806L),
  ])
  assert_eq(pack_physical([Some(42.0), None], UInt64, []), [
    Unsigned(42UL),
    Unsigned(18446744073709551614UL),
  ])
  let reinterpreted = decode_physical(
    cf_validity_block(Int64, [
      Signed(0L),
      Signed(42L),
      Signed(-9223372036854775806L),
      Signed(-1L),
    ]),
    [text_attribute("_Unsigned", "true")],
  )
  assert_eq(reinterpreted.values, [Some(0.0), Some(42.0), None, None])
}

///|
test "CF Float32 implicit fill gap excludes the neighbor and includes the bound" {
  // Independent IEEE-754 fixtures straddle a binary exponent boundary at 1.
  let cases = [
    (1.0, [0x3f7ffffd, 0x3f7ffffe, 0x3f7fffff, 0x3f800000, 0x3f800001]),
    (-1.0, [0xbf7ffffd, 0xbf7ffffe, 0xbf7fffff, 0xbf800000, 0xbf800001]),
  ]
  for (fill, bits) in cases {
    let raw = bits.map(bit => Real(Float::reinterpret_from_int(bit).to_double()))
    let attrs = [
      { name: "_FillValue", data_type: Float32, values: [Real(fill)], },
    ]
    let decoded = decode_physical(cf_validity_block(Float32, raw), attrs)
    assert_eq(decoded.values, [
      Some(Float::reinterpret_from_int(bits[0]).to_double()),
      Some(Float::reinterpret_from_int(bits[1]).to_double()),
      None,
      None,
      None,
    ])
    assert_eq(decoded.marked_missing, 1)
    assert_eq(
      decoded.missing,
      decoded.marked_missing + decoded.outside_valid_range + decoded.nonfinite,
    )
    assert_eq(decoded.outside_valid_range, 2)
    assert_eq(pack_physical([decoded.values[1]], Float32, attrs), [raw[1]])
    assert_true(
      cf_validity_invalid(() => {
        ignore(
          pack_physical(
            [Some(Float::reinterpret_from_int(bits[2]).to_double())],
            Float32,
            attrs,
          ),
        )
      }),
    )
  }
}

///|
test "CF Float64 implicit fill gap excludes the neighbor and includes the bound" {
  let cases = [
    (
      1.0,
      [
        0x3feffffffffffffdUL, 0x3feffffffffffffeUL, 0x3fefffffffffffffUL, 0x3ff0000000000000UL,
        0x3ff0000000000001UL,
      ],
    ),
    (
      -1.0,
      [
        0xbfeffffffffffffdUL, 0xbfeffffffffffffeUL, 0xbfefffffffffffffUL, 0xbff0000000000000UL,
        0xbff0000000000001UL,
      ],
    ),
  ]
  for (fill, bits) in cases {
    let raw = bits.map(bit => Real(bit.reinterpret_as_double()))
    let attrs = [
      { name: "_FillValue", data_type: Float64, values: [Real(fill)], },
    ]
    let decoded = decode_physical(cf_validity_block(Float64, raw), attrs)
    assert_eq(decoded.values, [
      Some(bits[0].reinterpret_as_double()),
      Some(bits[1].reinterpret_as_double()),
      None,
      None,
      None,
    ])
    assert_eq(decoded.marked_missing, 1)
    assert_eq(
      decoded.missing,
      decoded.marked_missing + decoded.outside_valid_range + decoded.nonfinite,
    )
    assert_eq(decoded.outside_valid_range, 2)
    assert_eq(pack_physical([decoded.values[1]], Float64, attrs), [raw[1]])
    assert_true(
      cf_validity_invalid(() => {
        ignore(
          pack_physical([Some(bits[2].reinterpret_as_double())], Float64, attrs),
        )
      }),
    )
  }
}

///|
test "CF floating gap doubles the adjacent distance across an exponent boundary" {
  // Fill is the first value above 1. Its adjacent distance is 2^-23 for
  // Float32 and 2^-52 for Float64; the bound is 1 minus that distance.
  for
    (fill_bits, bound_bits, closer_bits) in [
      (0x3f800001, 0x3f7ffffe, 0x3f7fffff),
      (0xbf800001, 0xbf7ffffe, 0xbf7fffff),
    ] {
    let fill = Float::reinterpret_from_int(fill_bits).to_double()
    let bound = Float::reinterpret_from_int(bound_bits).to_double()
    let closer = Float::reinterpret_from_int(closer_bits).to_double()
    let attrs = [
      { name: "_FillValue", data_type: Float32, values: [Real(fill)], },
    ]
    assert_eq(
      decode_physical(
        cf_validity_block(Float32, [Real(bound), Real(closer), Real(fill)]),
        attrs,
      ).values,
      [Some(bound), None, None],
    )
    assert_eq(pack_physical([Some(bound)], Float32, attrs), [Real(bound)])
    assert_true(
      cf_validity_invalid(() => {
        ignore(pack_physical([Some(closer)], Float32, attrs))
      }),
    )
  }
  for
    (fill_bits, bound_bits, closer_bits) in [
      (0x3ff0000000000001UL, 0x3feffffffffffffeUL, 0x3fefffffffffffffUL),
      (0xbff0000000000001UL, 0xbfeffffffffffffeUL, 0xbfefffffffffffffUL),
    ] {
    let fill = fill_bits.reinterpret_as_double()
    let bound = bound_bits.reinterpret_as_double()
    let closer = closer_bits.reinterpret_as_double()
    let attrs = [
      { name: "_FillValue", data_type: Float64, values: [Real(fill)], },
    ]
    assert_eq(
      decode_physical(
        cf_validity_block(Float64, [Real(bound), Real(closer), Real(fill)]),
        attrs,
      ).values,
      [Some(bound), None, None],
    )
    assert_eq(pack_physical([Some(bound)], Float64, attrs), [Real(bound)])
    assert_true(
      cf_validity_invalid(() => {
        ignore(pack_physical([Some(closer)], Float64, attrs))
      }),
    )
  }
}

///|
test "CF default floating fills infer the storage gap without explicit metadata" {
  // Published NetCDF default fill, represented directly as IEEE-754 fixtures.
  let f32_bits = [0x7ceffffe, 0x7cefffff, 0x7cf00000, 0x7cf00001]
  let f32_raw = f32_bits.map(bit => {
    Real(Float::reinterpret_from_int(bit).to_double())
  })
  let f32 = decode_physical(cf_validity_block(Float32, f32_raw), [])
  assert_eq(f32.values, [
    Some(Float::reinterpret_from_int(0x7ceffffe).to_double()),
    None,
    None,
    None,
  ])
  assert_eq(f32.marked_missing, 1)
  assert_eq(
    f32.missing,
    f32.marked_missing + f32.outside_valid_range + f32.nonfinite,
  )
  assert_eq(f32.outside_valid_range, 2)
  let f64_bits = [
    0x479dfffffffffffeUL, 0x479dffffffffffffUL, 0x479e000000000000UL, 0x479e000000000001UL,
  ]
  let f64_raw = f64_bits.map(bit => Real(bit.reinterpret_as_double()))
  let f64 = decode_physical(cf_validity_block(Float64, f64_raw), [])
  assert_eq(f64.values, [
    Some(0x479dfffffffffffeUL.reinterpret_as_double()),
    None,
    None,
    None,
  ])
  assert_eq(f64.marked_missing, 1)
  assert_eq(
    f64.missing,
    f64.marked_missing + f64.outside_valid_range + f64.nonfinite,
  )
  assert_eq(f64.outside_valid_range, 2)
}

///|
test "CF inferred ranges keep nonfinite classification separate from finite outliers" {
  for kind in [Float32, Float64] {
    for fill in [1.0, -1.0] {
      let attrs = [
        { name: "_FillValue", data_type: kind, values: [Real(fill)], },
      ]
      let decoded = decode_physical(
        cf_validity_block(kind, [
          Real(1.0 / 0.0),
          Real(-1.0 / 0.0),
          Real(0.0 / 0.0),
          Real(fill),
        ]),
        attrs,
      )
      assert_eq(decoded.values, [None, None, None, None])
      assert_eq(decoded.marked_missing, 1)
      assert_eq(
        decoded.missing,
        decoded.marked_missing + decoded.outside_valid_range + decoded.nonfinite,
      )
      assert_eq(decoded.nonfinite, 3)
      assert_eq(decoded.outside_valid_range, 0)
    }
  }
}

///|
test "CF zero floating fills infer a lower bound across signed zero and subnormals" {
  for fill in [0.0, -0.0] {
    let f32_values = [
      0x80000001, 0x80000000, 0x00000000, 0x00000001, 0x00000002,
    ]
    let f32_attrs = [
      { name: "_FillValue", data_type: Float32, values: [Real(fill)], },
    ]
    let f32 = decode_physical(
      cf_validity_block(
        Float32,
        f32_values.map(bit => Real(Float::reinterpret_from_int(bit).to_double())),
      ),
      f32_attrs,
    )
    assert_eq(f32.values, [
      None,
      None,
      None,
      None,
      Some(Float::reinterpret_from_int(2).to_double()),
    ])
    assert_eq(f32.marked_missing, 2)
    assert_eq(
      f32.missing,
      f32.marked_missing + f32.outside_valid_range + f32.nonfinite,
    )
    assert_eq(f32.outside_valid_range, 2)
    let f64_values = [0x8000000000000001UL, 0x8000000000000000UL, 0UL, 1UL, 2UL]
    let f64_attrs = [
      { name: "_FillValue", data_type: Float64, values: [Real(fill)], },
    ]
    let f64 = decode_physical(
      cf_validity_block(
        Float64,
        f64_values.map(bit => Real(bit.reinterpret_as_double())),
      ),
      f64_attrs,
    )
    assert_eq(f64.values, [
      None,
      None,
      None,
      None,
      Some(2UL.reinterpret_as_double()),
    ])
    assert_eq(f64.marked_missing, 2)
    assert_eq(
      f64.missing,
      f64.marked_missing + f64.outside_valid_range + f64.nonfinite,
    )
    assert_eq(f64.outside_valid_range, 2)
  }
}

///|
test "CF inferred masks precede scaling and agree across raw reads scans and statistics" {
  let attrs = [
    { name: "_FillValue", data_type: Int16, values: [Signed(-999L)], },
    { name: "scale_factor", data_type: Float64, values: [Real(0.5)], },
    { name: "add_offset", data_type: Float64, values: [Real(500.0)], },
  ]
  let raw = [Signed(-1000L), Signed(-999L), Signed(-998L), Signed(-996L)]
  let source = cf_validity_source(Int16, attrs, raw)
  assert_eq(source.section("v", [0L], [4L]).values, raw)
  let physical = source.physical_section("v", [0L], [4L])
  assert_eq(physical.values, [None, None, Some(1.0), Some(2.0)])
  assert_eq(physical.marked_missing, 1)
  assert_eq(
    physical.missing,
    physical.marked_missing + physical.outside_valid_range + physical.nonfinite,
  )
  assert_eq(physical.outside_valid_range, 1)
  let summary = summarize(physical.values)
  assert_eq(summary.count, 2)
  assert_eq(summary.missing, 2)
  assert_eq(summary.minimum, Some(1.0))
  assert_eq(summary.maximum, Some(2.0))
  assert_eq(summary.mean, Some(1.5))
  assert_eq(summary.population_stddev, Some(0.5))
  for tile_values in [1, 2, 3, 4] {
    let tiled = source.scan_summary("v", tile_values~)
    assert_eq(tiled.count, 2)
    assert_eq(tiled.missing, 2)
    assert_eq(tiled.mean, Some(1.5))
    assert_eq(tiled.population_stddev, Some(0.5))
  }
  let histogram = source.histogram("v", [0.0, 1.5, 3.0], tile_values=1)
  assert_eq(histogram.counts, [1L, 1L])
  assert_eq(histogram.missing, 2L)
  let reduced = reduce_physical(physical.shape, physical.values, [0], Mean)
  assert_eq(reduced.values, [Some(1.5)])
  assert_eq(reduced.counts, [2])
  assert_eq(pack_physical([Some(1.0), Some(2.0), None], Int16, attrs), [
    Signed(-998L),
    Signed(-996L),
    Signed(-999L),
  ])
  assert_true(
    cf_validity_invalid(() => ignore(pack_physical([Some(0.0)], Int16, attrs))),
  )
}
