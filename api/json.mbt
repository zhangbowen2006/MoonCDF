///|
fn object(
  value : Json,
  keys : Array[String],
) -> Map[String, Json] raise @cdf.CdfError {
  guard value is Object(fields) else {
    raise @cdf.Invalid("expected an object")
  }
  for key, _ in fields {
    if !keys.contains(key) {
      raise @cdf.Invalid("unknown field: " + key)
    }
  }
  fields
}

///|
fn required(
  fields : Map[String, Json],
  name : String,
) -> Json raise @cdf.CdfError {
  match fields.get(name) {
    Some(value) => value
    None => raise @cdf.Invalid("missing field: " + name)
  }
}

///|
fn string(value : Json) -> String raise @cdf.CdfError {
  guard value is String(text) else { raise @cdf.Invalid("expected a string") }
  text
}

///|
fn boolean(value : Json) -> Bool raise @cdf.CdfError {
  match value {
    True => true
    False => false
    _ => raise @cdf.Invalid("expected a boolean")
  }
}

///|
fn array(
  value : Json,
  limit~ : Int32 = 1000000,
) -> Array[Json] raise @cdf.CdfError {
  guard value is Array(values) else { raise @cdf.Invalid("expected an array") }
  if values.length() > limit {
    raise @cdf.ResourceLimit("JSON array exceeds its item budget")
  }
  values
}

///|
fn optional_array(
  fields : Map[String, Json],
  name : String,
  limit~ : Int32 = 1000000,
) -> Array[Json] raise @cdf.CdfError {
  match fields.get(name) {
    None => []
    Some(value) => array(value, limit~)
  }
}

///|
fn integer_text(text : String, signed : Bool) -> Unit raise @cdf.CdfError {
  let chars = text.to_array()
  if chars.is_empty() || chars.length() > 20 {
    raise @cdf.Invalid("invalid integer decimal string")
  }
  let start = if chars[0] == '-' && signed { 1 } else { 0 }
  if start == chars.length() {
    raise @cdf.Invalid("integer requires digits")
  }
  for i in start..<chars.length() {
    if chars[i] < '0' || chars[i] > '9' {
      raise @cdf.Invalid("integer requires decimal digits")
    }
  }
}

///|
/// A nonzero JSON decimal denotes an integer if its exponent can shift the
/// decimal point past every nonzero fractional digit. Use the original token
/// because the parsed Double may already have rounded to an integer or zero.
fn integer_literal(text : String) -> Bool {
  let chars = text.iter()
  let mut fractional = false
  let mut fractional_digits = 0
  let mut trailing_zeros = 0
  let mut nonzero = false
  for char in chars {
    match char {
      'e' | 'E' => break
      '.' => fractional = true
      '-' => ()
      _ => {
        if fractional {
          fractional_digits += 1
        }
        if char == '0' {
          trailing_zeros += 1
        } else {
          trailing_zeros = 0
          nonzero = true
        }
      }
    }
  }
  if !nonzero {
    return true
  }
  let mut negative_exponent = false
  let mut exponent = 0
  for char in chars {
    match char {
      '-' => negative_exponent = true
      '+' => ()
      _ => {
        exponent = exponent * 10 + char.to_int() - '0'.to_int()
        // A shift beyond the length of the token settles the comparison, and
        // bounding it here avoids overflow from long exponent spellings.
        if exponent > text.length() {
          return !negative_exponent
        }
      }
    }
  }
  let shift = if negative_exponent { -exponent } else { exponent }
  shift >= fractional_digits - trailing_zeros
}

///|
fn signed(
  value : Json,
  strings_only~ : Bool = false,
) -> Int64 raise @cdf.CdfError {
  match value {
    String(text) => {
      integer_text(text, true)
      @string.parse_int64(text) catch {
        _ => raise @cdf.Invalid("signed integer overflow")
      }
    }
    Number(number, repr~) if !strings_only => {
      if number.is_nan() ||
        number.is_inf() ||
        number.abs() > 9007199254740991.0 ||
        number.trunc() != number ||
        (repr is Some(text) && !integer_literal(text)) {
        raise @cdf.Invalid("JSON integer must be exact; use a decimal string")
      }
      number.to_int64()
    }
    _ =>
      raise @cdf.Invalid(
        "expected integer; 64-bit storage values require decimal strings",
      )
  }
}

///|
fn unsigned(value : Json) -> UInt64 raise @cdf.CdfError {
  let text = string(value)
  integer_text(text, false)
  @string.parse_uint64(text) catch {
    _ => raise @cdf.Invalid("unsigned integer overflow")
  }
}

///|
fn real(value : Json, nonfinite~ : Bool = false) -> Double raise @cdf.CdfError {
  match value {
    Number(number, ..) => {
      if number.is_nan() || number.is_inf() {
        raise @cdf.Invalid("JSON number must be finite")
      }
      number
    }
    String("NaN") if nonfinite => @double.not_a_number
    String("Infinity") if nonfinite => @double.infinity
    String("-Infinity") if nonfinite => @double.neg_infinity
    String("-0") => 0x8000000000000000UL.reinterpret_as_double()
    _ => raise @cdf.Invalid("expected numeric JSON value")
  }
}

///|
fn kind(value : Json) -> @cdf.DataType raise @cdf.CdfError {
  match string(value) {
    "i1" => @cdf.Int8
    "char" => @cdf.Char8
    "i2" => @cdf.Int16
    "i4" => @cdf.Int32
    "f4" => @cdf.Float32
    "f8" => @cdf.Float64
    "u1" => @cdf.UInt8
    "u2" => @cdf.UInt16
    "u4" => @cdf.UInt32
    "i8" => @cdf.Int64
    "u8" => @cdf.UInt64
    _ => raise @cdf.Unsupported("unknown storage dtype")
  }
}

///|
fn kind_name(value : @cdf.DataType) -> String {
  match value {
    Int8 => "i1"
    Char8 => "char"
    Int16 => "i2"
    Int32 => "i4"
    Float32 => "f4"
    Float64 => "f8"
    UInt8 => "u1"
    UInt16 => "u2"
    UInt32 => "u4"
    Int64 => "i8"
    UInt64 => "u8"
  }
}

///|
fn format(value : Json) -> @cdf.Format raise @cdf.CdfError {
  match string(value) {
    "CDF-1" => @cdf.Cdf1
    "CDF-2" => @cdf.Cdf2
    "CDF-5" => @cdf.Cdf5
    _ => raise @cdf.Unsupported("format must be CDF-1, CDF-2 or CDF-5")
  }
}

///|
fn format_name(value : @cdf.Format) -> String {
  match value {
    Cdf1 => "CDF-1"
    Cdf2 => "CDF-2"
    Cdf5 => "CDF-5"
  }
}

///|
fn scalar(
  value : Json,
  dtype : @cdf.DataType,
) -> @cdf.Value raise @cdf.CdfError {
  match dtype {
    Float32 | Float64 => @cdf.Real(real(value, nonfinite=true))
    UInt64 => @cdf.Unsigned(unsigned(value))
    UInt8 | UInt16 | UInt32 => {
      let number = signed(value)
      if number < 0L {
        raise @cdf.Invalid("negative unsigned integer")
      }
      @cdf.Unsigned(number.reinterpret_as_uint64())
    }
    Int64 => @cdf.Signed(signed(value, strings_only=true))
    Char8 => {
      let number = signed(value)
      if number < 0L || number > 255L {
        raise @cdf.Invalid("character requires a byte 0 through 255")
      }
      @cdf.Character(number.to_int().to_byte())
    }
    _ => @cdf.Signed(signed(value))
  }
}

///|
fn scalar_json(value : @cdf.Value) -> Json {
  match value {
    Signed(number) => Json::string(number.to_string())
    Unsigned(number) => Json::string(number.to_string())
    Character(byte) => Json::number(byte.to_int().to_double())
    Real(number) =>
      if number.is_nan() {
        Json::string("NaN")
      } else if number == @double.infinity {
        Json::string("Infinity")
      } else if number == @double.neg_infinity {
        Json::string("-Infinity")
      } else {
        real_json(number)
      }
  }
}

///|
// Preserve signed zero across the JSON transport as an actual numeric -0.
fn real_json(number : Double) -> Json {
  if number == 0.0 && number.reinterpret_as_uint64() >> 63 != 0UL {
    Json::number(number, repr="-0")
  } else {
    Json::number(number)
  }
}

///|
fn attributes(
  values : Array[Json],
) -> Array[@cdf.Attribute] raise @cdf.CdfError {
  values.map(value => {
    let fields = object(value, ["name", "dtype", "values", "text"])
    let name = string(required(fields, "name"))
    if fields.contains("text") {
      if fields.contains("dtype") || fields.contains("values") {
        raise @cdf.Invalid(
          "text and typed attribute representations are exclusive",
        )
      }
      @cdf.text_attribute(name, string(required(fields, "text")))
    } else {
      let dtype = kind(required(fields, "dtype"))
      {
        name,
        data_type: dtype,
        values: array(required(fields, "values")).map(v => scalar(v, dtype)),
      }
    }
  })
}

///|
fn attribute_json(attribute : @cdf.Attribute) -> Json {
  {
    "name": Json::string(attribute.name),
    "dtype": Json::string(kind_name(attribute.data_type)),
    "values": Json::array(attribute.values.map(scalar_json)),
  }
}

///|
fn document(value : Json) -> @cdf.Document raise @cdf.CdfError {
  let fields = object(value, ["format", "dimensions", "attributes", "variables"])
  let dimensions : Array[@cdf.Dimension] = array(
    required(fields, "dimensions"),
    limit=4096,
  ).map(value => {
    let fields = object(value, ["name", "length", "unlimited"])
    let unlimited = match fields.get("unlimited") {
      None => false
      Some(value) => boolean(value)
    }
    {
      name: string(required(fields, "name")),
      length: signed(required(fields, "length")),
      unlimited,
    }
  })
  let variables : Array[@cdf.Variable] = array(
    required(fields, "variables"),
    limit=4096,
  ).map(value => {
    let fields = object(value, [
      "name", "dtype", "dimensions", "attributes", "values",
    ])
    let dtype = kind(required(fields, "dtype"))
    let ids = array(required(fields, "dimensions"), limit=16).map(v => {
      let name = string(v)
      match dimensions.search_by(d => d.name == name) {
        Some(id) => id
        None => raise @cdf.Invalid("unknown variable dimension: " + name)
      }
    })
    {
      name: string(required(fields, "name")),
      data_type: dtype,
      dimensions: ids,
      attributes: attributes(optional_array(fields, "attributes", limit=4096)),
      values: optional_array(fields, "values").map(v => scalar(v, dtype)),
    }
  })
  {
    format: format(required(fields, "format")),
    dimensions,
    variables,
    attributes: attributes(optional_array(fields, "attributes", limit=4096)),
  }
}

///|
fn metadata(dataset : @cdf.Dataset) -> Json {
  let dimensions = dataset.dimensions()
  {
    "format": Json::string(format_name(dataset.format)),
    "records": Json::string(dataset.records.to_string()),
    "streaming": Json::boolean(dataset.streaming),
    "header_bytes": Json::number(dataset.header_bytes.to_double()),
    "record_bytes": Json::string(dataset.record_bytes.to_string()),
    "dimensions": Json::array(
      dimensions.map(d => {
        (
          {
            "name": Json::string(d.name),
            "length": Json::string(d.length.to_string()),
            "unlimited": Json::boolean(d.unlimited),
          } : Json)
      }),
    ),
    "attributes": Json::array(dataset.attributes().map(attribute_json)),
    "variables": Json::array(
      dataset
      .variables()
      .map(v => {
        (
          {
            "name": Json::string(v.name),
            "dtype": Json::string(kind_name(v.data_type)),
            "dimensions": Json::array(
              v.dimensions.map(id => Json::string(dimensions[id].name)),
            ),
            "shape": Json::array(v.shape.map(n => Json::string(n.to_string()))),
            "offset": Json::string(v.offset.to_string()),
            "record": Json::boolean(v.record),
            "attributes": Json::array(v.attributes.map(attribute_json)),
          } : Json)
      }),
    ),
  }
}

///|
fn numbers(
  fields : Map[String, Json],
  key : String,
  fallback : Array[Int64],
) -> Array[Int64] raise @cdf.CdfError {
  match fields.get(key) {
    None => fallback
    Some(value) => array(value, limit=16).map(v => signed(v))
  }
}

///|
fn file(value : Json) -> @cdf.Dataset raise @cdf.CdfError {
  let encoded = string(value)
  if encoded.length() > 89478488 {
    raise @cdf.ResourceLimit("file exceeds the 64 MiB byte budget")
  }
  let bytes = @base64.decode(encoded) catch {
    _ => raise @cdf.Invalid("invalid base64 file")
  }
  @cdf.open_bytes(bytes)
}

///|
fn output_file(bytes : Bytes) -> Json {
  {
    "ok": true,
    "file": Json::string(@base64.encode(bytes[:])),
    "byte_length": Json::number(bytes.length().to_double()),
  }
}

///|
fn physical_json(values : Array[Double?]) -> Json {
  Json::array(
    values.map(v => {
      match v {
        None => Json::null()
        Some(n) => real_json(n)
      }
    }),
  )
}

///|
fn summary_json(summary : @cdf.NumericSummary) -> Json {
  fn nullable(number : Double?) -> Json {
    match number {
      None => Json::null()
      Some(n) => real_json(n)
    }
  }
  {
    "count": Json::number(summary.count.to_double()),
    "missing": Json::number(summary.missing.to_double()),
    "marked_missing": Json::number(summary.marked_missing.to_double()),
    "outside_valid_range": Json::number(summary.outside_valid_range.to_double()),
    "nonfinite": Json::number(summary.nonfinite.to_double()),
    "minimum": nullable(summary.minimum),
    "maximum": nullable(summary.maximum),
    "mean": nullable(summary.mean),
    "population_stddev": nullable(summary.population_stddev),
  }
}
