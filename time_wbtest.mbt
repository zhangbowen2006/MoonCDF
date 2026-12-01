///|
test "real climate origins allow year zero and unpadded idealized calendar dates" {
  let units = parse_time_units("days since 0000-1-1", calendar=NoLeap)
  assert_eq(decode_time(730000, units).format(), "2000-01-01T00:00:00.000000")
  let gregorian = parse_time_units(
    "days since 0-1-1 0:0:0",
    calendar=ProlepticGregorian,
  )
  assert_eq(decode_time(60, gregorian).format(), "0000-03-01T00:00:00.000000")
  assert_eq(encode_time(decode_time(60, gregorian), gregorian), 60.0)
  assert_true(
    try {
      ignore(parse_time_units("days since 0-1-1", calendar=Standard))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "Gregorian time coordinates handle leap years and reference offsets" {
  let units = parse_time_units(
    "hours since 2000-02-28 00:00:00 +02:00",
    calendar=ProlepticGregorian,
  )
  assert_eq(decode_time(26.5, units).format(), "2000-02-29T00:30:00.000000")
  assert_eq(encode_time(decode_time(26.5, units), units), 26.5)
}

///|
test "standard calendar crosses the 1582 discontinuity by one day" {
  let units = parse_time_units("days since 1582-10-04")
  assert_eq(decode_time(1.0, units).format(), "1582-10-15T00:00:00.000000")
  assert_eq(decode_time(-1.0, units).format(), "1582-10-03T00:00:00.000000")
}

///|
test "idealized CF calendars preserve their own month lengths" {
  let noleap = parse_time_units("days since 2000-02-28", calendar=NoLeap)
  assert_eq(decode_time(1.0, noleap).format(), "2000-03-01T00:00:00.000000")
  let allleap = parse_time_units("days since 1900-02-28", calendar=AllLeap)
  assert_eq(decode_time(1.0, allleap).format(), "1900-02-29T00:00:00.000000")
  let flat = parse_time_units("months since 2001-01-30", calendar=Days360)
  assert_eq(decode_time(1.0, flat).format(), "2001-02-30T00:00:00.000000")
}

///|
test "invalid reference dates zones and calendar units fail explicitly" {
  let failed = try {
    let _ = parse_time_units("days since 1582-10-10")
    false
  } catch {
    _ => true
  }
  assert_true(failed)
  let unsupported = try {
    let _ = parse_time_units("months since 2000-01-01")
    false
  } catch {
    _ => true
  }
  assert_true(unsupported)
  let zone = try {
    let _ = parse_time_units("days since 2000-01-01 12:00:00 +25:00")
    false
  } catch {
    _ => true
  }
  assert_true(zone)
}
