///|
priv struct Cursor {
  source : Bytes
  mut position : Int32
}

///|
fn Cursor::need(self : Cursor, size : Int32) -> Unit raise CdfError {
  if size < 0 || size > self.source.length() - self.position {
    raise Truncated("unexpected end at byte \{self.position}")
  }
}

///|
fn Cursor::uint(self : Cursor, width : Int32) -> UInt64 raise CdfError {
  self.need(width)
  let mut value = 0UL
  for _ in 0..<width {
    value = (value << 8) | self.source[self.position].to_int().to_uint64()
    self.position += 1
  }
  value
}

///|
fn Cursor::count(self : Cursor, format : Format) -> Int64 raise CdfError {
  let value = self.uint(if format == Cdf5 { 8 } else { 4 })
  if value > 9223372036854775807UL {
    raise ResourceLimit("unsigned count exceeds addressable range")
  }
  value.reinterpret_as_int64()
}

///|
fn Cursor::small_count(
  self : Cursor,
  format : Format,
  limit : Int32,
) -> Int32 raise CdfError {
  let size = self.count(format)
  if size > limit.to_int64() {
    raise ResourceLimit("header count exceeds budget")
  }
  size.to_int()
}

///|
fn Cursor::take(self : Cursor, length : Int32) -> Bytes raise CdfError {
  self.need(length)
  let result = self.source[self.position:self.position + length].to_owned()
  self.position += length
  result
}

///|
fn Cursor::padding(self : Cursor, count : Int32) -> Unit raise CdfError {
  let pad = (4 - count % 4) % 4
  self.need(pad)
  for _ in 0..<pad {
    if self.source[self.position] != 0 {
      raise Invalid("header padding must contain zero bytes")
    }
    self.position += 1
  }
}

///|
fn Cursor::name(
  self : Cursor,
  format : Format,
  limits : Limits,
) -> String raise CdfError {
  let size = self.small_count(format, limits.name_bytes)
  let bytes = self.take(size)
  let text = @utf8.decode(bytes[:]) catch {
    _ => raise Invalid("name is not valid UTF-8")
  }
  let normalized = checked_name(text, limits)
  if text != normalized {
    raise Invalid("stored name is not NFC normalized")
  }
  self.padding(size)
  text
}

///|
fn Cursor::value(self : Cursor, data_type : DataType) -> Value raise CdfError {
  let value = self.uint(data_type.width())
  match data_type {
    Char8 => Character(value.to_int().to_byte())
    Int8 =>
      Signed(
        if value >= 128UL {
          value.reinterpret_as_int64() - 256L
        } else {
          value.reinterpret_as_int64()
        },
      )
    Int16 =>
      Signed(
        if value >= 32768UL {
          value.reinterpret_as_int64() - 65536L
        } else {
          value.reinterpret_as_int64()
        },
      )
    Int32 =>
      Signed(
        if value >= 2147483648UL {
          value.reinterpret_as_int64() - 4294967296L
        } else {
          value.reinterpret_as_int64()
        },
      )
    Int64 => Signed(value.reinterpret_as_int64())
    UInt8 | UInt16 | UInt32 | UInt64 => Unsigned(value)
    Float32 => Real(Float::reinterpret_from_int(value.to_int()).to_double())
    Float64 => Real(value.reinterpret_as_double())
  }
}

///|
/// Canonicalize to the precision actually stored on disk, after validating
/// storage range. Float32 metadata and data must use the same rounded values.
fn storage_value(value : Value, kind : DataType) -> Value raise CdfError {
  checked_value(value, kind)
  match (value, kind) {
    (Real(number), Float32) => Real(Float::from_double(number).to_double())
    _ => value
  }
}

///|
priv struct Encoder {
  data : Array[Byte]
  limit : Int32
}

///|
fn Encoder::need(self : Encoder, size : Int32) -> Unit raise CdfError {
  if size < 0 || size > self.limit - self.data.length() {
    raise ResourceLimit("encoded output exceeds file budget")
  }
}

///|
fn Encoder::uint(
  self : Encoder,
  value : UInt64,
  width : Int32,
) -> Unit raise CdfError {
  self.need(width)
  if width < 8 && value >= 1UL << (width * 8) {
    raise Invalid("integer exceeds the selected output width")
  }
  for index in 0..<width {
    let shift = (width - index - 1) * 8
    self.data.push(((value >> shift) & 255UL).to_int().to_byte())
  }
}

///|
fn Encoder::count(
  self : Encoder,
  value : Int64,
  format : Format,
) -> Unit raise CdfError {
  if value < 0L {
    raise Invalid("counts cannot be negative")
  }
  self.uint(value.reinterpret_as_uint64(), if format == Cdf5 { 8 } else { 4 })
}

///|
fn Encoder::raw(self : Encoder, value : Bytes) -> Unit raise CdfError {
  self.need(value.length())
  for byte in value {
    self.data.push(byte)
  }
}

///|
fn Encoder::padding(self : Encoder) -> Unit raise CdfError {
  let count = (4 - self.data.length() % 4) % 4
  self.need(count)
  for _ in 0..<count {
    self.data.push(0)
  }
}

///|
fn Encoder::name(
  self : Encoder,
  name : String,
  format : Format,
  limits : Limits,
) -> Unit raise CdfError {
  let bytes = @utf8.encode(checked_name(name, limits))
  self.count(bytes.length().to_int64(), format)
  self.raw(bytes)
  self.padding()
}

///|
fn checked_value(value : Value, data_type : DataType) -> Unit raise CdfError {
  let valid = match (data_type, value) {
    (Int8, Signed(number)) => number >= -128L && number <= 127L
    (Int16, Signed(number)) => number >= -32768L && number <= 32767L
    (Int32, Signed(number)) => number >= -2147483648L && number <= 2147483647L
    (Int64, Signed(_)) => true
    (UInt8, Unsigned(number)) => number <= 255UL
    (UInt16, Unsigned(number)) => number <= 65535UL
    (UInt32, Unsigned(number)) => number <= 4294967295UL
    (UInt64, Unsigned(_)) => true
    (Float32, Real(number)) =>
      number.is_nan() ||
      number.is_inf() ||
      (number >= -3.4028234663852886e38 && number <= 3.4028234663852886e38)
    (Float64, Real(_)) | (Char8, Character(_)) => true
    _ => false
  }
  if !valid {
    raise Invalid("value does not fit its declared NetCDF type")
  }
}

///|
fn Encoder::value(
  self : Encoder,
  value : Value,
  data_type : DataType,
) -> Unit raise CdfError {
  checked_value(value, data_type)
  let bits = match value {
    Signed(number) =>
      number.reinterpret_as_uint64() &
      (if data_type.width() == 8 {
        18446744073709551615UL
      } else {
        (1UL << (8 * data_type.width())) - 1UL
      })
    Unsigned(number) => number
    Character(number) => number.to_int().to_uint64()
    Real(number) =>
      if data_type == Float32 {
        Float::from_double(number)
        .reinterpret_as_int()
        .reinterpret_as_uint()
        .to_uint64()
      } else {
        number.reinterpret_as_uint64()
      }
  }
  self.uint(bits, data_type.width())
}
