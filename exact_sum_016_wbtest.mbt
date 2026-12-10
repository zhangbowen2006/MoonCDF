///|
fn exact_sum_016(
  values : Array[Double],
  divisor : Int32,
) -> Double raise CdfError {
  let accumulator = exact_sum()
  for value in values {
    accumulator.add(value)
  }
  accumulator.value(divisor)
}

///|
test "exact accumulator preserves cancellation across permutations and exponents" {
  for
    values in [
      [1.0e16, 1.0, -1.0e16],
      [1.0e16, -1.0e16, 1.0],
      [1.0, 1.0e16, -1.0e16],
      [1.0, -1.0e16, 1.0e16],
      [-1.0e16, 1.0e16, 1.0],
      [-1.0e16, 1.0, 1.0e16],
      [1.0e308, 1.0e100, 1.0, -1.0e308, -1.0e100],
    ] {
    assert_eq(exact_sum_016(values, 1), 1.0)
    assert_eq(exact_sum_016(values, 3), 1.0 / 3.0)
  }
  let tiny = [1.0e308, 1.0e-308, -1.0e308]
  assert_eq(exact_sum_016(tiny, 1), 1.0e-308)
  assert_eq(exact_sum_016(tiny, 3), 3.33333333333333e-309)
}

///|
test "exact accumulator divides before overflow and leaves state reusable" {
  let largest = 1.7976931348623157e308
  assert_eq(exact_sum_016([largest, largest, -largest], 1), largest)
  assert_eq(
    exact_sum_016([largest, largest, -largest], 3),
    5.992310449541053e307,
  )
  assert_eq(
    exact_sum_016([largest, 0x7c80000000000000UL.reinterpret_as_double()], 1),
    largest,
  )
  assert_true(
    try {
      ignore(
        exact_sum_016(
          [largest, 0x7c90000000000000UL.reinterpret_as_double()],
          1,
        ),
      )
      false
    } catch {
      Unsupported(_) => true
      _ => false
    },
  )
  let accumulator = exact_sum()
  accumulator.add(largest)
  accumulator.add(largest)
  assert_true(
    try {
      ignore(accumulator.value(1))
      false
    } catch {
      Unsupported(_) => true
      _ => false
    },
  )
  assert_eq(accumulator.value(2), largest)
  assert_eq(accumulator.value(2), largest)
  accumulator.add(largest)
  assert_eq(
    accumulator.value(2147483647),
    0x7e180000002fffffUL.reinterpret_as_double(),
  )
  accumulator.add(-largest)
  accumulator.add(-largest)
  assert_eq(accumulator.value(1), largest)
  assert_eq(accumulator.value(3), 5.992310449541053e307)
  accumulator.clear()
  assert_eq(accumulator.value(1), 0.0)
  accumulator.add(-1.0)
  assert_eq(accumulator.value(1), -1.0)
}

///|
test "exact accumulator rounds subnormals and halfway cases to even" {
  let smallest = 1UL.reinterpret_as_double()
  assert_eq(exact_sum_016([smallest, smallest, 0.0], 3), smallest)
  assert_eq(exact_sum_016([smallest, 0.0], 2), 0.0)
  assert_eq(exact_sum_016([smallest, smallest, smallest], 2), smallest * 2.0)
  assert_eq(exact_sum_016([-smallest], 2).reinterpret_as_uint64(), 1UL << 63)
  assert_eq(exact_sum_016([1.0, 1.0 / 9007199254740992.0], 1), 1.0)
  assert_eq(
    exact_sum_016([1.0, 3.0 / 9007199254740992.0], 1),
    0x3ff0000000000002UL.reinterpret_as_double(),
  )
  // Dividing an already rounded sum would incorrectly return the lower neighbor.
  assert_eq(
    exact_sum_016([1.0, 1.0 / 9007199254740992.0], 3),
    0x3fd5555555555556UL.reinterpret_as_double(),
  )
  let below_normal = 0x000fffffffffffffUL.reinterpret_as_double()
  let least_normal = 0x0010000000000000UL.reinterpret_as_double()
  assert_eq(exact_sum_016([below_normal, least_normal], 2), least_normal)
  assert_eq(
    exact_sum_016([below_normal, smallest, smallest], 2),
    0x0008000000000000UL.reinterpret_as_double(),
  )
}

///|
test "exact accumulator rejects nonpositive divisors" {
  for divisor in [0, -1] {
    assert_true(
      try {
        ignore(exact_sum().value(divisor))
        false
      } catch {
        Invalid(_) => true
        _ => false
      },
    )
  }
}
