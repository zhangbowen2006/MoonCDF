///|
test "big endian primitives retain exact signed and unsigned values" {
  let output = Encoder::{ data: [], limit: 128, }
  output.value(Signed(-9223372036854775807L), Int64)
  output.value(Unsigned(18446744073709551615UL), UInt64)
  output.value(Real(-1.5), Float32)
  output.value(Real(1.25), Float64)
  let input = Cursor::{
    source: Bytes::from_array(output.data[:]),
    position: 0,
  }
  assert_eq(input.value(Int64), Signed(-9223372036854775807L))
  assert_eq(input.value(UInt64), Unsigned(18446744073709551615UL))
  assert_eq(input.value(Float32), Real(-1.5))
  assert_eq(input.value(Float64), Real(1.25))
}

///|
test "names are NFC normalized and unsafe names are rejected" {
  assert_eq(checked_name("e\u0301", default_limits()), "é")
  let invalid = checked_name("bad/name", default_limits()) catch {
    _ => "rejected"
  }
  assert_eq(invalid, "rejected")
}
