///|
// Original SciPy CDF-2 fixture with independent stored values [10, 20, 30].
let index_fixture = "Q0RGAgAAAAAAAAAKAAAAAQAAAAF4AAAAAAAAAwAAAAAAAAAAAAAACwAAAAIAAAABeAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAEAAAADAAAAAAAAACYAAAAAXYAAAAAAAABAAAAAAAAAAwAAAABAAAACXZhbGlkX21heAAAAAAAAAQAAAABAAAAHgAAAAQAAAAMAAAAAAAAAKQAAAAAAAAAAQAAAAIAAAAKAAAAFAAAAB4="

///|
fn index_edit(fields : String) -> Json raise {
  let request = "{\"op\":\"replace\",\"file\":\"" +
    index_fixture + "\",\"variable\":\"v\",\"count\":[1],\"values\":[99]," + fields
  @json.parse(@api.run_json(request))
}

///|
fn index_values(file : String) -> Array[String] raise {
  let request : Json = { "op": "read", "file": Json::string(file), "variable": "v" }
  match @json.parse(@api.run_json(request.stringify())) {
    { "ok": True, "values": [String(a), String(b), String(c)], .. } => [a, b, c]
    _ => fail("the CDF-2 fixture did not return its three integer values")
  }
}

///|
test "published edit rejects rounded and duplicate indices without producing a file" {
  for (fields, expected) in [
    ("\"start\":[0.99999999999999999]}", "INVALID"),
    ("\"start\":[1.00000000000000001]}", "INVALID"),
    ("\"start\":[1e-400]}", "INVALID"),
    ("\"start\":[9],\"start\":[1]}", "INVALID_JSON"),
    ("\"start\":[1]", "INVALID_JSON"),
  ] {
    let response = index_edit(fields)
    assert_true(response is { "ok": False, "error": { "code": String(code), .. }, .. } && code == expected)
    assert_false(response is { "file": _, .. })
    assert_eq(index_values(index_fixture), ["10", "20", "30"])
  }
}

///|
test "published edit accepts exact integer spellings and preserves original data" {
  for literal in ["1", "1.0", "10e-1", "\"1\""] {
    let response = index_edit("\"start\":[" + literal + "]}")
    guard response is { "ok": True, "file": String(edited), .. } else {
      fail("valid edit failed: " + literal)
    }
    assert_eq(index_values(edited), ["10", "99", "30"])
    assert_eq(index_values(index_fixture), ["10", "20", "30"])
  }
}
