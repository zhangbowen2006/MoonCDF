///|
// An integer superaccumulator in units of the least Float64 subnormal, 2^-1074.
// Separate signs make every finite addition exact, independently of input order.
// 72 base-2^30 limbs cover the sum of up to Int32::max_value finite Float64s.
priv struct ExactSum {
  positive : Array[Int64]
  negative : Array[Int64]
}

///|
fn exact_sum() -> ExactSum {
  { positive: Array::make(72, 0L), negative: Array::make(72, 0L), }
}

///|
fn ExactSum::clear(self : ExactSum) -> Unit {
  for index in 0..<72 {
    self.positive[index] = 0L
    self.negative[index] = 0L
  }
}

///|
// Callers validate finiteness before adding a value.
fn ExactSum::add(self : ExactSum, number : Double) -> Unit {
  let bits = number.reinterpret_as_uint64()
  let exponent = ((bits >> 52) & 0x7ffUL).to_int()
  let mut mantissa = bits & ((1UL << 52) - 1UL)
  if exponent != 0 {
    mantissa = mantissa | (1UL << 52)
  }
  let limbs = if bits >> 63 == 0UL { self.positive } else { self.negative }
  let mut shift = if exponent == 0 { 0 } else { exponent - 1 }
  while mantissa != 0UL {
    let chunk = mantissa & ((1UL << 30) - 1UL)
    let mut carry = (chunk << (shift % 30)).reinterpret_as_int64()
    let mut index = shift / 30
    while carry != 0L {
      let total = limbs[index] + carry
      limbs[index] = total & ((1L << 30) - 1L)
      carry = total >> 30
      index += 1
    }
    mantissa = mantissa >> 30
    shift += 30
  }
}

///|
fn exact_sum_bit(limbs : Array[Int64], bit : Int32) -> Bool {
  (limbs[bit / 30] & (1L << (bit % 30))) != 0L
}

///|
// Divide the exact integer first, then round the remaining rational once.
// This also permits a finite mean when the undivided sum exceeds Float64.
fn ExactSum::value(self : ExactSum, divisor : Int32) -> Double raise CdfError {
  if divisor <= 0 {
    raise Invalid("exact sum divisor must be positive")
  }
  let mut comparison = 0
  for index = 71; index >= 0; index = index - 1 {
    if self.positive[index] != self.negative[index] {
      comparison = if self.positive[index] > self.negative[index] {
        1
      } else {
        -1
      }
      break
    }
  }
  if comparison == 0 {
    return 0.0
  }
  let larger = if comparison > 0 { self.positive } else { self.negative }
  let smaller = if comparison > 0 { self.negative } else { self.positive }
  let quotient = Array::make(72, 0L)
  let mut borrow = 0L
  for index in 0..<72 {
    let difference = larger[index] - smaller[index] - borrow
    if difference < 0L {
      quotient[index] = difference + (1L << 30)
      borrow = 1L
    } else {
      quotient[index] = difference
      borrow = 0L
    }
  }
  let denominator = divisor.to_int64()
  let mut remainder = 0L
  for index = 71; index >= 0; index = index - 1 {
    // remainder < Int32::max_value, so this intermediate is below 2^61.
    let dividend = (remainder << 30) + quotient[index]
    quotient[index] = dividend / denominator
    remainder = dividend % denominator
  }
  let mut highest = -1
  for index = 71; index >= 0; index = index - 1 {
    if quotient[index] != 0L {
      let mut top = quotient[index]
      highest = index * 30
      while top > 1L {
        top = top >> 1
        highest += 1
      }
      break
    }
  }
  let shift = if highest > 52 { highest - 52 } else { 0 }
  let mut significand = 0UL
  for bit = highest; bit >= shift; bit = bit - 1 {
    significand = (significand << 1) |
      (if exact_sum_bit(quotient, bit) { 1UL } else { 0UL })
  }
  let odd = (significand & 1UL) != 0UL
  let round_up = if shift == 0 {
    let twice = remainder * 2L
    twice > denominator || (twice == denominator && odd)
  } else if exact_sum_bit(quotient, shift - 1) {
    let mut sticky = remainder != 0L
    for bit in 0..<(shift - 1) {
      if exact_sum_bit(quotient, bit) {
        sticky = true
        break
      }
    }
    sticky || odd
  } else {
    false
  }
  if round_up {
    significand += 1UL
  }
  let sign = if comparison < 0 { 1UL << 63 } else { 0UL }
  if highest < 52 {
    // Rounding the largest subnormal up directly encodes the least normal.
    return (sign | significand).reinterpret_as_double()
  }
  let mut exponent = highest - 51
  if significand == 1UL << 53 {
    significand = significand >> 1
    exponent += 1
  }
  if exponent >= 2047 {
    raise Unsupported("sum exceeds Float64 range")
  }
  let fraction = significand & ((1UL << 52) - 1UL)
  (sign | (exponent.to_uint64() << 52) | fraction).reinterpret_as_double()
}
