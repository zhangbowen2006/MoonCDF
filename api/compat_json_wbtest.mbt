///|
test "JSON compatibility preserves exact number representations" {
  for
    text in [
      "9007199254740993", "9223372036854775807", "-9223372036854775808", "12345678901234567890123456789",
      "1.00e+0", "-0", "1e999999999",
    ] {
    let value = parse_request_json(text)
    assert_eq(value.stringify(), text)
    guard value is Number(_, repr=Some(original)) else {
      fail("request number lost its original representation")
    }
    assert_eq(original, text)
  }
}

///|
test "JSON compatibility allows exactly 32 container levels" {
  let mut text = "0"
  for _ in 0..<32 {
    text = "[" + text + "]"
  }
  assert_eq(parse_request_json(text).stringify(), text)
  let rejected = try {
    ignore(parse_request_json("[" + text + "]"))
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
  let response = @json.parse(run_json("[" + text + "]"))
  assert_true(
    response is { "error": { "code": String("INVALID_JSON"), .. }, .. },
  )
}

///|
test "JSON compatibility ignores quoted brackets and escaped quotes" {
  let brackets = "[{}]".repeat(40)
  for value in [brackets, "\"" + brackets, "\\" + brackets, "\\\"" + brackets] {
    let request = ({ "text": Json::string(value) } : Json).stringify()
    assert_eq(parse_request_json(request).stringify(), request)
  }
}

///|
test "JSON compatibility rejects duplicate and escaped-equivalent keys" {
  for
    text in [
      "{\"a\":1,\"a\":2}", "{\"a\":1,\"\\u0061\":2}", "{\"nested\":{\"a\":1,\"a\":2}}",
    ] {
    let rejected = try {
      ignore(parse_request_json(text))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
    let response = @json.parse(run_json(text))
    assert_true(
      response is { "error": { "code": String("INVALID_JSON"), .. }, .. },
    )
  }
}

///|
test "integer fields validate decimal tokens before rounding or underflow" {
  for
    (text, expected) in [
      ("1", 1L),
      ("1.0", 1L),
      ("10e-1", 1L),
      ("0.01E+2", 1L),
      ("-120.000e-1", -12L),
      ("-0.00e-999999999999999", 0L),
      ("9007199254740991", 9007199254740991L),
    ] {
    assert_eq(signed(parse_request_json(text)), expected)
  }
  for
    text in [
      "0.99999999999999999", "1.00000000000000001", "-1.00000000000000001", "1e-400",
      "1e-99999999999999999999", "9007199254740990.99", "9007199254740992", "12.00e-1",
    ] {
    let parsed = parse_request_json(text)
    let rejected = try {
      ignore(signed(parsed))
      false
    } catch {
      @cdf.Invalid(_) => true
      _ => false
    }
    assert_true(rejected, msg=text)
  }
}
