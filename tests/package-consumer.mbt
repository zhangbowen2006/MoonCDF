///|
fn climate(format : @cdf.Format) -> @cdf.Document {
  let values : Array[@cdf.Value] = Array::makei(24, i => {
    if i == 5 {
      @cdf.Signed(-999L)
    } else {
      @cdf.Signed((400 + i * 10).to_int64())
    }
  })
  {
    format,
    dimensions: [
      { name: "time", length: 2L, unlimited: true, },
      { name: "latitude", length: 3L, unlimited: false, },
      { name: "longitude", length: 4L, unlimited: false, },
    ],
    attributes: [
      @cdf.text_attribute("title", "Independent downstream synthetic grid"),
    ],
    variables: [
      {
        name: "time",
        data_type: @cdf.Float64,
        dimensions: [0],
        attributes: [
          @cdf.text_attribute("units", "hours since 2026-12-01 00:00:00"),
          @cdf.text_attribute("calendar", "standard"),
        ],
        values: [@cdf.Real(0), @cdf.Real(6)],
      },
      {
        name: "latitude",
        data_type: @cdf.Float64,
        dimensions: [1],
        attributes: [],
        values: [@cdf.Real(50), @cdf.Real(40), @cdf.Real(30)],
      },
      {
        name: "longitude",
        data_type: @cdf.Float64,
        dimensions: [2],
        attributes: [],
        values: [@cdf.Real(100), @cdf.Real(110), @cdf.Real(120), @cdf.Real(130)],
      },
      {
        name: "temperature",
        data_type: @cdf.Int16,
        dimensions: [0, 1, 2],
        attributes: [
          {
            name: "_FillValue",
            data_type: @cdf.Int16,
            values: [@cdf.Signed(-999L)],
          },
          {
            name: "scale_factor",
            data_type: @cdf.Float64,
            values: [@cdf.Real(0.1)],
          },
          {
            name: "add_offset",
            data_type: @cdf.Float64,
            values: [@cdf.Real(0)],
          },
          {
            name: "valid_range",
            data_type: @cdf.Int16,
            values: [@cdf.Signed(-1000L), @cdf.Signed(1000L)],
          },
        ],
        values,
      },
    ],
  }
}

///|
fn stations() -> @cdf.Document {
  {
    format: @cdf.Cdf5,
    dimensions: [
      { name: "time", length: 2L, unlimited: true, },
      { name: "station", length: 2L, unlimited: false, },
    ],
    attributes: [],
    variables: [
      {
        name: "station_id",
        data_type: @cdf.UInt64,
        dimensions: [1],
        attributes: [],
        values: [
          @cdf.Unsigned(9007199254740993UL),
          @cdf.Unsigned(18446744073709551615UL),
        ],
      },
      {
        name: "time",
        data_type: @cdf.Float64,
        dimensions: [0],
        attributes: [@cdf.text_attribute("units", "hours since 2026-12-01")],
        values: [@cdf.Real(0), @cdf.Real(1)],
      },
      {
        name: "quality",
        data_type: @cdf.Int8,
        dimensions: [0],
        attributes: [],
        values: [@cdf.Signed(1L), @cdf.Signed(2L)],
      },
      {
        name: "temperature",
        data_type: @cdf.Int16,
        dimensions: [0, 1],
        attributes: [
          {
            name: "_FillValue",
            data_type: @cdf.Int16,
            values: [@cdf.Signed(-999L)],
          },
        ],
        values: [
          @cdf.Signed(100L),
          @cdf.Signed(110L),
          @cdf.Signed(120L),
          @cdf.Signed(130L),
        ],
      },
    ],
  }
}

///|
test "installed public CDF1 CDF2 CDF5 preserve file data and record layout" {
  for format in [@cdf.Cdf1, @cdf.Cdf2, @cdf.Cdf5] {
    let source = @cdf.open_bytes(@cdf.write_bytes(climate(format)))
    assert_eq(source.format, format)
    assert_eq(source.records, 2L)
    assert_eq(source.values("temperature").length(), 24)
    assert_true(source.variable("temperature").record)
    assert_eq(source.values("temperature")[5], @cdf.Signed(-999L))
  }
}

///|
test "installed regional climate task yields the published physical slice and dates" {
  let source = @cdf.open_bytes(@cdf.write_bytes(climate(@cdf.Cdf2)))
  let selected = source.coordinate_window("latitude", 30, 40)
  assert_eq(selected.start, 1L)
  assert_eq(selected.count, 2L)
  let physical = source.physical_section("temperature", [0L, 1L, 1L], [
    1L, 2L, 2L,
  ])
  assert_eq(physical.shape, [1L, 2L, 2L])
  assert_eq(physical.values, [None, Some(46.0), Some(49.0), Some(50.0)])
  assert_eq(physical.missing, 1)
  assert_eq(
    source.times("time")[1].unwrap().format(),
    "2026-12-01T06:00:00.000000",
  )
}

///|
test "installed strided access uses all three axes including record offsets" {
  let source = @cdf.open_bytes(@cdf.write_bytes(climate(@cdf.Cdf2)))
  let result = source.section("temperature", [0L, 0L, 0L], [2L, 2L, 2L], stride=[
    1L, 2L, 2L,
  ])
  assert_eq(result.shape, [2L, 2L, 2L])
  assert_eq(result.values, [
    @cdf.Signed(400L),
    @cdf.Signed(420L),
    @cdf.Signed(480L),
    @cdf.Signed(500L),
    @cdf.Signed(520L),
    @cdf.Signed(540L),
    @cdf.Signed(600L),
    @cdf.Signed(620L),
  ])
  assert_true(
    try {
      ignore(source.section("temperature", [0L, 0L, 0L], [1L, 1L, 5L]))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "installed subset and dependency projection preserve related dimensions" {
  let source = @cdf.open_bytes(@cdf.write_bytes(climate(@cdf.Cdf2)))
  let selected = @cdf.open_bytes(
    source.subset([
      { dimension: "latitude", start: 1L, count: 2L, stride: 1L, },
      { dimension: "longitude", start: 1L, count: 2L, stride: 1L, },
      { dimension: "time", start: 0L, count: 1L, stride: 1L, },
    ]),
  )
  assert_eq(selected.records, 1L)
  assert_eq(selected.values("latitude"), [@cdf.Real(40), @cdf.Real(30)])
  assert_eq(
    selected.physical_section("temperature", [0L, 0L, 0L], [1L, 2L, 2L]).values,
    [None, Some(46.0), Some(49.0), Some(50.0)],
  )
  let projected = @cdf.open_bytes(selected.project(["temperature"]))
  assert_eq(projected.variables().length(), 4)
  assert_eq(projected.values("temperature"), selected.values("temperature"))
}

///|
test "installed station append fills omissions and preserves exact UInt64 identifiers" {
  let source = @cdf.open_bytes(@cdf.write_bytes(stations()))
  let output = @cdf.open_bytes(
    source.append(1L, [
      { variable: "time", values: [@cdf.Real(2)], },
      { variable: "quality", values: [@cdf.Signed(3L)], },
    ]),
  )
  assert_eq(output.records, 3L)
  assert_eq(output.values("temperature"), [
    @cdf.Signed(100L),
    @cdf.Signed(110L),
    @cdf.Signed(120L),
    @cdf.Signed(130L),
    @cdf.Signed(-999L),
    @cdf.Signed(-999L),
  ])
  assert_eq(output.values("station_id"), [
    @cdf.Unsigned(9007199254740993UL),
    @cdf.Unsigned(18446744073709551615UL),
  ])
  assert_eq(source.records, 2L)
  assert_eq(source.values("temperature").length(), 4)
}

///|
test "installed editing conversion and axis reduction complete the scientific workflow" {
  let source = @cdf.open_bytes(@cdf.write_bytes(climate(@cdf.Cdf2)))
  let region = @cdf.open_bytes(
    source.subset([
      { dimension: "time", start: 0L, count: 1L, stride: 1L, },
      { dimension: "latitude", start: 1L, count: 2L, stride: 1L, },
      { dimension: "longitude", start: 1L, count: 2L, stride: 1L, },
    ]),
  )
  let attrs = region.variable("temperature").attributes
  let raw = @cdf.pack_physical(
    [Some(42.5), None, Some(44.0), Some(45.0)],
    @cdf.Int16,
    attrs,
  )
  let edited = @cdf.open_bytes(
    region.replace_section("temperature", [0L, 0L, 0L], [1L, 2L, 2L], raw),
  )
  let converted = @cdf.open_bytes(edited.convert(@cdf.Cdf5))
  let physical = converted.physical_section("temperature", [0L, 0L, 0L], [
    1L, 2L, 2L,
  ])
  assert_eq(converted.format, @cdf.Cdf5)
  assert_eq(physical.values, [Some(42.5), None, Some(44.0), Some(45.0)])
  let reduced = @cdf.reduce_physical(
    physical.shape,
    physical.values,
    [0, 1],
    @cdf.Mean,
  )
  assert_eq(reduced.shape, [2L])
  assert_eq(reduced.values, [Some(43.25), Some(45.0)])
  assert_eq(reduced.counts, [2, 1])
  assert_eq(
    region.physical_section("temperature", [0L, 0L, 0L], [1L, 2L, 2L]).values,
    [None, Some(46.0), Some(49.0), Some(50.0)],
  )
}

///|
test "installed concatenation checks fixed coordinates and rejects lossy format downgrade" {
  let source = @cdf.open_bytes(@cdf.write_bytes(stations()))
  let combined = @cdf.open_bytes(@cdf.concatenate([source, source]))
  assert_eq(combined.records, 4L)
  assert_eq(combined.values("station_id"), source.values("station_id"))
  assert_true(
    try {
      ignore(source.convert(@cdf.Cdf1))
      false
    } catch {
      _ => true
    },
  )
  let changed = @cdf.open_bytes(
    source.replace_section("station_id", [0L], [1L], [@cdf.Unsigned(123UL)]),
  )
  assert_true(
    try {
      ignore(@cdf.concatenate([source, changed]))
      false
    } catch {
      _ => true
    },
  )
  assert_eq(source.values("station_id")[0], @cdf.Unsigned(9007199254740993UL))
}

///|
test "installed file text flags and CSV preserve Unicode and high bits" {
  let text = @cdf.encode_text([2L], ["北京", "café"], 8)
  let attrs : Array[@cdf.Attribute] = [
    @cdf.text_attribute("flag_meanings", "high low mode"),
    {
      name: "flag_masks",
      data_type: @cdf.UInt64,
      values: [
        @cdf.Unsigned(9223372036854775808UL),
        @cdf.Unsigned(1UL),
        @cdf.Unsigned(12UL),
      ],
    },
    {
      name: "flag_values",
      data_type: @cdf.UInt64,
      values: [
        @cdf.Unsigned(9223372036854775808UL),
        @cdf.Unsigned(1UL),
        @cdf.Unsigned(8UL),
      ],
    },
  ]
  let source = @cdf.open_bytes(
    @cdf.write_bytes({
      format: @cdf.Cdf5,
      dimensions: [
        { name: "station", length: 2L, unlimited: false, },
        { name: "width", length: 8L, unlimited: false, },
      ],
      attributes: [],
      variables: [
        {
          name: "name",
          data_type: @cdf.Char8,
          dimensions: [0, 1],
          attributes: [],
          values: text.values,
        },
        {
          name: "quality",
          data_type: @cdf.UInt64,
          dimensions: [0],
          attributes: attrs,
          values: [@cdf.Unsigned(9223372036854775817UL), @cdf.Unsigned(0UL)],
        },
      ],
    }),
  )
  assert_eq(source.text_section("name", [0L, 0L], [2L, 8L]).values, [
    "北京", "café",
  ])
  assert_eq(source.flag_section("quality", [0L], [2L]).values, [
    Some(["high", "low", "mode"]),
    Some([]),
  ])
  let csv = @cdf.block_csv(source.section("quality", [1L], [1L]), start=[1L])
  let imported = @cdf.open_bytes(source.import_csv("quality", csv, [1L], [1L]))
  assert_eq(imported.values("quality"), source.values("quality"))
  assert_true(
    try {
      ignore(source.import_csv("quality", csv, [0L], [1L]))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "installed tile traversal summary histogram and cancellation preserve all samples" {
  let source = @cdf.open_bytes(@cdf.write_bytes(climate(@cdf.Cdf2)))
  let plan = source.plan_tiles("temperature", [1L, 2L, 3L])
  assert_eq(plan.tiles, 8)
  assert_eq(plan.values, 24L)
  let mut visited = 0
  source.for_each_tile("temperature", [1L, 2L, 3L], (_origin, block) => {
    visited += block.values.length()
  })
  assert_eq(visited, 24)
  let whole = @cdf.summarize(
    source.physical_section("temperature", [0L, 0L, 0L], [2L, 3L, 4L]).values,
  )
  let tiled = source.scan_summary("temperature", tile_values=5)
  assert_eq(tiled.count, 23)
  assert_eq(tiled.missing, 1)
  assert_true((tiled.mean.unwrap() - whole.mean.unwrap()).abs() < 1.0e-12)
  let bins = source.histogram("temperature", [0, 50, 100], tile_values=5)
  assert_eq(bins.counts, [9L, 14L])
  assert_eq(bins.missing, 1L)
  assert_eq(bins.samples, 24L)
  let mut calls = 0
  assert_true(
    try {
      source.for_each_tile("temperature", [1L, 1L, 1L], (_origin, _block) => {
        calls += 1
        if calls == 2 {
          raise @cdf.Invalid("cancel")
        }
      })
      false
    } catch {
      _ => true
    },
  )
  assert_eq(calls, 2)
}

///|
test "installed final CF constraint participates and incomplete CSV suffix is rejected" {
  let source = @cdf.open_bytes(
    @cdf.write_bytes({
      format: @cdf.Cdf2,
      dimensions: [],
      attributes: [],
      variables: [
        {
          name: "v",
          data_type: @cdf.Float64,
          dimensions: [],
          attributes: [
            {
              name: "valid_min",
              data_type: @cdf.Float64,
              values: [@cdf.Real(0)],
            },
          ],
          values: [@cdf.Real(1)],
        },
      ],
    }),
  )
  assert_eq(source.physical_section("v", [], []).values, [Some(1.0)])
  let attrs = source.variable("v").attributes
  attrs.push({
    name: "valid_max",
    data_type: @cdf.Float64,
    values: [@cdf.Real(0)],
  })
  let constrained = @cdf.open_bytes(source.with_variable_attributes("v", attrs))
  assert_eq(constrained.physical_section("v", [], []).values, [None])
  let valid = "axis_0,value\n0,1\n"
  assert_eq(@cdf.parse_block_csv(valid, @cdf.Int16, [1L]).values, [
    @cdf.Signed(1L),
  ])
  assert_true(
    try {
      ignore(@cdf.parse_block_csv(valid + "1,\"unfinished", @cdf.Int16, [1L]))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "public raw CDF-5 interface preserves the exact unsigned maximum" {
  let doc : @cdf.Document = {
    format: @cdf.Cdf5,
    dimensions: [],
    attributes: [],
    variables: [
      {
        name: "id",
        data_type: @cdf.UInt64,
        dimensions: [],
        attributes: [],
        values: [@cdf.Unsigned(18446744073709551615UL)],
      },
    ],
  }
  let dataset = @cdf.open_bytes(@cdf.write_bytes(doc))
  assert_eq(dataset.values("id"), [@cdf.Unsigned(18446744073709551615UL)])
}

///|
test "public text, CSV and numeric operations work without repository helpers" {
  let text = @cdf.encode_text([1L], ["北京"], 8)
  assert_eq(@cdf.decode_text(text).values, ["北京"])
  let csv = @cdf.block_csv(text)
  assert_eq(@cdf.parse_block_csv(csv, @cdf.Char8, [1L, 8L]).values, text.values)
  let histogram = @cdf.histogram_values([Some(1.0), Some(2.0), None], [0, 1, 2])
  assert_eq(histogram.counts, [0L, 2L])
}

///|
test "public CF calendar accepts real year-zero origins" {
  let units = @cdf.parse_time_units("days since 0000-1-1", calendar=@cdf.NoLeap)
  assert_eq(
    @cdf.decode_time(730000, units).format(),
    "2000-01-01T00:00:00.000000",
  )
}

///|
test "public packing rejects fill collisions at Float32 storage precision" {
  let attrs : Array[@cdf.Attribute] = [
    { name: "_FillValue", data_type: @cdf.Float32, values: [@cdf.Real(0.1)], },
  ]
  assert_true(
    try {
      ignore(@cdf.pack_physical([Some(0.1)], @cdf.Float32, attrs))
      false
    } catch {
      _ => true
    },
  )
  assert_eq(@cdf.pack_physical([None], @cdf.Float32, attrs).length(), 1)
}

///|
test "public moments retain extreme magnitudes and empty array reductions" {
  let summary = @cdf.summarize([Some(1.0e-200), Some(-1.0e-200)])
  assert_true(
    summary.population_stddev is Some(sd) &&
    (sd / 1.0e-200 - 1.0).abs() < 1.0e-14,
  )
  let reduced = @cdf.reduce_physical([2000000L, 0L], [], [0], @cdf.Mean)
  assert_eq(reduced.shape, [0L])
  assert_eq(reduced.values, [])
}

// 0.1.4 CF validity regressions
///|
test "published physical readers reject conflicting CF bounds with a legal control" {
  let good : Array[@cdf.Attribute] = [{ name: "valid_range", data_type: @cdf.Int16, values: [@cdf.Signed(0L), @cdf.Signed(100L)] }]
  let doc : @cdf.Document = { format: @cdf.Cdf2, dimensions: [{name: "x", length: 1L, unlimited: false}], attributes: [], variables: [{name: "v", data_type: @cdf.Int16, dimensions: [0], attributes: good, values: [@cdf.Signed(50L)]}] }
  let legal = @cdf.open_bytes(@cdf.write_bytes(doc))
  assert_eq(legal.physical_section("v", [0L], [1L]).values, [Some(50.0)])
  good.push({name: "valid_max", data_type: @cdf.Int16, values: [@cdf.Signed(10L)]})
  let invalid = @cdf.open_bytes(@cdf.write_bytes(doc))
  assert_true(try { ignore(invalid.physical_section("v", [0L], [1L])); false } catch { _ => true })
  assert_eq(invalid.values("v"), [@cdf.Signed(50L)])
}

///|
test "published default fill bounds agree across physical read scan and packing" {
  let attrs : Array[@cdf.Attribute] = [{name: "_FillValue", data_type: @cdf.Int16, values: [@cdf.Signed(-999L)]}]
  let doc : @cdf.Document = {format: @cdf.Cdf2, dimensions: [{name: "x", length: 3L, unlimited: false}], attributes: [], variables: [{name: "v", data_type: @cdf.Int16, dimensions: [0], attributes: attrs, values: [@cdf.Signed(-1000L), @cdf.Signed(-999L), @cdf.Signed(-998L)]}]}
  let source = @cdf.open_bytes(@cdf.write_bytes(doc))
  assert_eq(source.physical_section("v", [0L], [3L]).values, [None,None,Some(-998.0)])
  assert_eq(source.scan_summary("v", tile_values=1).mean, Some(-998.0))
  assert_true(try { ignore(@cdf.pack_physical([Some(-1000.0)], @cdf.Int16, attrs)); false } catch { _ => true })
  assert_eq(@cdf.pack_physical([Some(-997.0),None], @cdf.Int16, attrs), [@cdf.Signed(-997L),@cdf.Signed(-999L)])
}

// 0.1.5 floating storage and CF validity controls
///|
test "published floating raw values survive CF filtering and explicit valid ranges" {
  let attrs : Array[@cdf.Attribute] = []
  let doc : @cdf.Document = {format: @cdf.Cdf2, dimensions: [{name: "x", length: 2L, unlimited: false}], attributes: [], variables: [{name: "v", data_type: @cdf.Float32, dimensions: [0], attributes: attrs, values: [@cdf.Real(1.0), @cdf.Real(3.0e38)]}]}
  let source = @cdf.open_bytes(@cdf.write_bytes(doc))
  let raw = [@cdf.Real(1.0), @cdf.Real(3.0000000054977558e38)]
  assert_eq(source.values("v"), raw)
  let filtered = source.physical_section("v", [0L], [2L])
  assert_eq(filtered.values, [Some(1.0), None])
  assert_eq(filtered.missing, 1) // total-missing-since-0.1.6
  assert_eq(filtered.outside_valid_range, 1)
  attrs.push({name: "valid_range", data_type: @cdf.Float32, values: [@cdf.Real(-3.4028234663852886e38), @cdf.Real(3.4028234663852886e38)]})
  let explicit = @cdf.open_bytes(@cdf.write_bytes(doc))
  assert_eq(explicit.physical_section("v", [0L], [2L]).values, [Some(1.0), Some(3.0000000054977558e38)])
  assert_eq(source.values("v"), raw)
}

// 0.1.6 precise reductions and exclusion provenance
///|
test "published mean keeps finite extrema and subnormal results" {
  let tiny = 1UL.reinterpret_as_double()
  let maximum = 1.7976931348623157e308
  assert_eq(@cdf.summarize([Some(maximum),Some(maximum)]).mean, Some(maximum))
  assert_eq(@cdf.summarize([Some(tiny),Some(tiny),Some(0.0)]).mean, Some(tiny))
  assert_eq(@cdf.summarize([Some(tiny),Some(0.0)]).mean, Some(0.0))
  let values = [Some(1.0e308),Some(1.0e100),Some(1.0),Some(-1.0e308),Some(-1.0e100)]
  assert_eq(@cdf.reduce_physical([5L], values, [0], @cdf.Sum).values,[Some(1.0)])
}

///|
test "published physical summary preserves three disjoint exclusion reasons" {
  let source = @cdf.open_bytes(@cdf.write_bytes({format:@cdf.Cdf2,
    dimensions:[{name:"x",length:6L,unlimited:false}],attributes:[],
    variables:[{name:"v",data_type:@cdf.Float64,dimensions:[0],
      attributes:[{name:"_FillValue",data_type:@cdf.Float64,values:[@cdf.Real(-999.0)]},
        {name:"valid_range",data_type:@cdf.Float64,values:[@cdf.Real(0.0),@cdf.Real(10.0)]}],
      values:[@cdf.Real(1),@cdf.Real(0.0/0.0),@cdf.Real(1.0/0.0),@cdf.Real(-1.0/0.0),@cdf.Real(-999),@cdf.Real(20)]}]}))
  let physical=source.physical_section("v",[0L],[6L])
  for result in [physical.summarize(),source.scan_summary("v",tile_values=1)] {
    assert_eq(result.count,1)
    assert_eq(result.missing,5)
    assert_eq(result.marked_missing,1)
    assert_eq(result.nonfinite,3)
    assert_eq(result.outside_valid_range,1)
    assert_eq(result.mean,Some(1.0))
  }
  assert_eq(physical.missing,5)
  assert_eq(physical.marked_missing,1)
}
