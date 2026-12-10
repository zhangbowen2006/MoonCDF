///|
/// Explicit implementations keep the public traits portable across the pinned
/// MoonBit compiler and newer compilers with a different derive syntax.

///|
pub impl Eq for Format with fn equal(self, other) {
  match (self, other) {
    (Cdf1, Cdf1) => true
    (Cdf2, Cdf2) => true
    (Cdf5, Cdf5) => true
    _ => false
  }
}

///|
pub impl Eq for DataType with fn equal(self, other) {
  match (self, other) {
    (Int8, Int8) => true
    (Char8, Char8) => true
    (Int16, Int16) => true
    (Int32, Int32) => true
    (Float32, Float32) => true
    (Float64, Float64) => true
    (UInt8, UInt8) => true
    (UInt16, UInt16) => true
    (UInt32, UInt32) => true
    (Int64, Int64) => true
    (UInt64, UInt64) => true
    _ => false
  }
}

///|
pub impl Eq for TextEncoding with fn equal(self, other) {
  match (self, other) {
    (Utf8, Utf8) => true
    (Latin1, Latin1) => true
    _ => false
  }
}

///|
pub impl Eq for Calendar with fn equal(self, other) {
  match (self, other) {
    (Standard, Standard) => true
    (ProlepticGregorian, ProlepticGregorian) => true
    (Julian, Julian) => true
    (NoLeap, NoLeap) => true
    (AllLeap, AllLeap) => true
    (Days360, Days360) => true
    _ => false
  }
}

///|
pub impl Eq for Reduction with fn equal(self, other) {
  match (self, other) {
    (Mean, Mean) => true
    (Minimum, Minimum) => true
    (Maximum, Maximum) => true
    (Sum, Sum) => true
    (Count, Count) => true
    (PopulationStddev, PopulationStddev) => true
    _ => false
  }
}

///|
pub impl Eq for Value with fn equal(self, other) {
  match (self, other) {
    (Signed(a), Signed(b)) => a == b
    (Unsigned(a), Unsigned(b)) => a == b
    (Real(a), Real(b)) => a == b
    (Character(a), Character(b)) => a == b
    _ => false
  }
}

///|
pub impl Eq for Dimension with fn equal(self, other) {
  self.name == other.name &&
  self.length == other.length &&
  self.unlimited == other.unlimited
}

///|
pub impl Eq for CivilTime with fn equal(self, other) {
  self.year == other.year &&
  self.month == other.month &&
  self.day == other.day &&
  self.hour == other.hour &&
  self.minute == other.minute &&
  self.second == other.second &&
  self.microsecond == other.microsecond
}

///|
pub impl @debug.Debug for CdfError with fn to_repr(self) {
  match self {
    Invalid(value) => @debug.Repr::ctor("Invalid", [(None, @debug.Repr(value))])
    Truncated(value) =>
      @debug.Repr::ctor("Truncated", [(None, @debug.Repr(value))])
    Unsupported(value) =>
      @debug.Repr::ctor("Unsupported", [(None, @debug.Repr(value))])
    ResourceLimit(value) =>
      @debug.Repr::ctor("ResourceLimit", [(None, @debug.Repr(value))])
  }
}

///|
pub impl @debug.Debug for Value with fn to_repr(self) {
  match self {
    Signed(value) => @debug.Repr::ctor("Signed", [(None, @debug.Repr(value))])
    Unsigned(value) =>
      @debug.Repr::ctor("Unsigned", [(None, @debug.Repr(value))])
    Real(value) => @debug.Repr::ctor("Real", [(None, @debug.Repr(value))])
    Character(value) =>
      @debug.Repr::ctor("Character", [(None, @debug.Repr(value))])
  }
}

///|
pub impl @debug.Debug for Format with fn to_repr(self) {
  match self {
    Cdf1 => @debug.Repr::ctor("Cdf1", [])
    Cdf2 => @debug.Repr::ctor("Cdf2", [])
    Cdf5 => @debug.Repr::ctor("Cdf5", [])
  }
}

///|
pub impl @debug.Debug for DataType with fn to_repr(self) {
  match self {
    Int8 => @debug.Repr::ctor("Int8", [])
    Char8 => @debug.Repr::ctor("Char8", [])
    Int16 => @debug.Repr::ctor("Int16", [])
    Int32 => @debug.Repr::ctor("Int32", [])
    Float32 => @debug.Repr::ctor("Float32", [])
    Float64 => @debug.Repr::ctor("Float64", [])
    UInt8 => @debug.Repr::ctor("UInt8", [])
    UInt16 => @debug.Repr::ctor("UInt16", [])
    UInt32 => @debug.Repr::ctor("UInt32", [])
    Int64 => @debug.Repr::ctor("Int64", [])
    UInt64 => @debug.Repr::ctor("UInt64", [])
  }
}

///|
pub impl @debug.Debug for Attribute with fn to_repr(self) {
  @debug.Repr::record({
    "name": @debug.Repr(self.name),
    "data_type": @debug.Repr(self.data_type),
    "values": @debug.Repr(self.values),
  })
}

///|
pub impl @debug.Debug for Dimension with fn to_repr(self) {
  @debug.Repr::record({
    "name": @debug.Repr(self.name),
    "length": @debug.Repr(self.length),
    "unlimited": @debug.Repr(self.unlimited),
  })
}

///|
pub impl @debug.Debug for Variable with fn to_repr(self) {
  @debug.Repr::record({
    "name": @debug.Repr(self.name),
    "data_type": @debug.Repr(self.data_type),
    "dimensions": @debug.Repr(self.dimensions),
    "attributes": @debug.Repr(self.attributes),
    "values": @debug.Repr(self.values),
  })
}

///|
pub impl @debug.Debug for Document with fn to_repr(self) {
  @debug.Repr::record({
    "format": @debug.Repr(self.format),
    "dimensions": @debug.Repr(self.dimensions),
    "attributes": @debug.Repr(self.attributes),
    "variables": @debug.Repr(self.variables),
  })
}

///|
pub impl @debug.Debug for Limits with fn to_repr(self) {
  @debug.Repr::record({
    "file_bytes": @debug.Repr(self.file_bytes),
    "header_items": @debug.Repr(self.header_items),
    "result_values": @debug.Repr(self.result_values),
    "rank": @debug.Repr(self.rank),
    "name_bytes": @debug.Repr(self.name_bytes),
  })
}
