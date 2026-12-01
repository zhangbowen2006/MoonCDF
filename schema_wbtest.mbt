///|
test "projection retains CF dependencies and remaps dimensions transitively" {
  let doc = sample_document(Cdf2)
  let variables = doc.variables.copy()
  variables.push({
    name: "station",
    data_type: Float64,
    dimensions: [1],
    attributes: [],
    values: [Real(10), Real(20)],
  })
  let selected = variables[2]
  variables[2] = {
    ..selected,
    attributes: [
      text_attribute("ancillary_variables", "quality"),
      text_attribute("cell_measures", "area: height"),
    ],
  }
  let source = open_bytes(write_bytes({ ..doc, variables, }))
  let projected = open_bytes(source.project(["temperature"]))
  assert_eq(projected.variables().map(v => v.name), [
    "height", "quality", "temperature", "station",
  ])
  assert_eq(projected.values("height"), source.values("height"))
  let raw = open_bytes(
    source.project(["temperature"], include_dependencies=false),
  )
  assert_eq(raw.variables().length(), 1)
  assert_eq(raw.values("temperature"), source.values("temperature"))
  assert_true(
    try {
      ignore(source.project(["temperature", "temperature"]))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "variable and attribute edits validate metadata and preserve the input" {
  let source = open_bytes(write_bytes(sample_document(Cdf2)))
  let variable : Variable = {
    name: "new",
    data_type: Int16,
    dimensions: [1],
    attributes: [],
    values: [Signed(12L), Signed(13L)],
  }
  let updated = open_bytes(source.with_variable(variable))
  assert_eq(updated.values("new"), variable.values)
  assert_eq(source.variables().length(), 3)
  assert_true(
    try {
      ignore(updated.with_variable(variable))
      false
    } catch {
      _ => true
    },
  )
  let attrs = [text_attribute("units", "K")]
  let changed = open_bytes(updated.with_variable_attributes("new", attrs))
  assert_eq(attribute_text(changed.variable("new").attributes[0]), "K")
  assert_eq(changed.values("new"), variable.values)
  assert_true(
    try {
      ignore(source.with_variable({ ..variable, dimensions: [8], }))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "CSV edit roundtrip changes only selected original coordinates" {
  let source = open_bytes(write_bytes(sample_document(Cdf2)))
  let block = source.section("temperature", [1L, 0L], [2L, 1L])
  let csv = block_csv(block, start=[1L, 0L])
  let updated = open_bytes(
    source.import_csv("temperature", csv, [1L, 0L], [2L, 1L]),
  )
  assert_eq(updated.values("temperature"), source.values("temperature"))
  assert_true(
    try {
      ignore(source.import_csv("temperature", csv, [0L, 0L], [2L, 1L]))
      false
    } catch {
      _ => true
    },
  )
}
