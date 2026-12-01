///|
test "JSON boundary rejects duplicate keys, extra fields and unsafe integers" {
  for
    request in [
      "{\"op\":\"inspect\",\"op\":\"encode\"}", "{\"op\":\"time\",\"units\":\"days since 2000-01-01\",\"values\":[0],\"typo\":1}",
      "{\"op\":\"encode\",\"document\":{\"format\":\"CDF-5\",\"dimensions\":[],\"variables\":[{\"name\":\"id\",\"dtype\":\"i8\",\"dimensions\":[],\"values\":[9007199254740992]}]}}",
      "{\"op\":\"time\",\"units\":\"days since 2000-01-01\",\"values\":[1e999]}",
    ] {
    let result = @json.parse(run_json(request))
    assert_true(result is { "ok": False, .. })
  }
}

///|
test "API preserves exact unsigned maximum and signed minimum" {
  let document : Json = {
    "format": "CDF-5",
    "dimensions": [],
    "variables": [
      {
        "name": "u",
        "dtype": "u8",
        "dimensions": [],
        "values": ["18446744073709551615"],
      },
      {
        "name": "s",
        "dtype": "i8",
        "dimensions": [],
        "values": ["-9223372036854775808"],
      },
    ],
  }
  let encoded = @json.parse(
    run_json(({ "op": "encode", "document": document } : Json).stringify()),
  )
  guard encoded is { "ok": True, "file": String(file), .. } else {
    fail("encode failed")
  }
  for
    (variable, expected) in [
      ("u", "18446744073709551615"),
      ("s", "-9223372036854775808"),
    ] {
    let read = @json.parse(
      run_json(
        (
          {
            "op": "read",
            "file": Json::string(file),
            "variable": Json::string(variable),
          } : Json).stringify(),
      ),
    )
    assert_true(
      read is { "ok": True, "values": [String(actual)], .. } &&
      actual == expected,
    )
  }
}

///|
test "API writing and physical replacement operate on actual files" {
  let doc : Json = {
    "format": "CDF-2",
    "dimensions": [{ "name": "x", "length": 3 }],
    "variables": [
      {
        "name": "v",
        "dtype": "i2",
        "dimensions": ["x"],
        "attributes": [
          { "name": "scale_factor", "dtype": "f8", "values": [0.5] },
          { "name": "_FillValue", "dtype": "i2", "values": [-999] },
        ],
        "values": [2, 4, 6],
      },
    ],
  }
  guard @json.parse(
      run_json(({ "op": "encode", "document": doc } : Json).stringify()),
    )
    is { "file": String(file), .. } else {
    fail("encode")
  }
  guard @json.parse(
      run_json(
        (
          {
            "op": "replace",
            "file": Json::string(file),
            "variable": "v",
            "start": [1],
            "count": [2],
            "physical": true,
            "values": [2.5, null],
          } : Json).stringify(),
      ),
    )
    is { "file": String(updated), .. } else {
    fail("replace")
  }
  let read = @json.parse(
    run_json(
      (
        {
          "op": "read",
          "file": Json::string(updated),
          "variable": "v",
          "physical": true,
        } : Json).stringify(),
    ),
  )
  assert_true(
    read
    is { "ok": True, "values": [Number(1.0, ..), Number(2.5, ..), Null], .. },
  )
}
