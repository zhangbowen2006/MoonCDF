///|
// Update a mean without squaring values, summing equal-sign extreme values,
// or dividing a constant subnormal observation before restoring its scale.
fn weighted_mean(
  left : Double,
  left_count : Int32,
  right : Double,
  right_count : Int32,
) -> Double {
  if left_count == 0 {
    return right
  }
  if right_count == 0 || left == right {
    return left
  }
  let weight = right_count.to_double() / (left_count + right_count).to_double()
  let difference = right - left
  let mean = if difference.is_inf() {
    left * (left_count.to_double() / (left_count + right_count).to_double()) +
    right * weight
  } else {
    left + difference * weight
  }
  mean.max(left.min(right)).min(left.max(right))
}

///|
// Represent left-right as scale * normalized. The representation itself
// remains finite even when subtracting opposite Double extrema would overflow.
fn scaled_gap(left : Double, right : Double) -> (Double, Double) {
  let difference = left - right
  if difference.is_inf() {
    let scale = left.abs().max(right.abs())
    let normalized = left / scale - right / scale
    (scale, normalized)
  } else {
    (
      difference.abs(),
      if difference == 0.0 {
        0.0
      } else if difference < 0.0 {
        -1.0
      } else {
        1.0
      },
    )
  }
}

///|
// Centering on the first sample retains small spreads around a large offset.
// All normalized arithmetic stays bounded, even for opposite Double extrema.
fn centered_moment(
  anchor : Double,
  scale : Double,
  mean : Double,
  squares : Double,
  correction : Double,
  number : Double,
  count : Int32,
) -> (Double, Double, Double, Double) {
  let (gap_scale, gap) = scaled_gap(number, anchor)
  let (new_scale, old_mean, old_squares, old_correction) = if gap_scale > scale {
    let ratio = scale / gap_scale
    (
      gap_scale,
      mean * ratio,
      squares * ratio * ratio,
      correction * ratio * ratio,
    )
  } else {
    (scale, mean, squares, correction)
  }
  if new_scale == 0.0 {
    return (0.0, 0.0, 0.0, 0.0)
  }
  let normalized = gap * (gap_scale / new_scale)
  let mean = weighted_mean(old_mean, count - 1, normalized, 1)
  let difference = normalized - old_mean
  let contribution = difference *
    difference *
    ((count - 1).to_double() / count.to_double())
  let (scale, sum, correction) = add_squares(
    new_scale, old_squares, old_correction, new_scale, contribution,
  )
  (scale, mean, sum, correction)
}

///|
priv struct SummaryState {
  mut count : Int32
  mut missing : Int32
  mut marked_missing : Int32
  mut outside_valid_range : Int32
  mut nonfinite : Int32
  mut minimum : Double?
  mut maximum : Double?
  total : ExactSum
  mut anchor : Double
  mut scale : Double
  mut centered_mean : Double
  mut squares : Double
  mut correction : Double
}

///|
fn summary_state() -> SummaryState {
  {
    count: 0,
    missing: 0,
    marked_missing: 0,
    outside_valid_range: 0,
    nonfinite: 0,
    minimum: None,
    maximum: None,
    total: exact_sum(),
    anchor: 0.0,
    scale: 0.0,
    centered_mean: 0.0,
    squares: 0.0,
    correction: 0.0,
  }
}

///|
fn SummaryState::observe(self : SummaryState, optional : Double?) -> Unit {
  guard optional is Some(number) else {
    self.missing += 1
    self.marked_missing += 1
    return
  }
  if number.is_nan() || number.is_inf() {
    self.missing += 1
    self.nonfinite += 1
    return
  }
  self.count += 1
  self.minimum = Some(
    match self.minimum {
      None => number
      Some(old) => old.min(number)
    },
  )
  self.maximum = Some(
    match self.maximum {
      None => number
      Some(old) => old.max(number)
    },
  )
  self.total.add(number)
  if self.count == 1 {
    self.anchor = number
    return
  }
  let (scale, mean, squares, correction) = centered_moment(
    self.anchor,
    self.scale,
    self.centered_mean,
    self.squares,
    self.correction,
    number,
    self.count,
  )
  self.scale = scale
  self.centered_mean = mean
  self.squares = squares
  self.correction = correction
}

///|
fn SummaryState::finish(self : SummaryState) -> NumericSummary raise CdfError {
  {
    count: self.count,
    missing: self.missing,
    marked_missing: self.marked_missing,
    outside_valid_range: self.outside_valid_range,
    nonfinite: self.nonfinite,
    minimum: self.minimum,
    maximum: self.maximum,
    mean: if self.count == 0 {
      None
    } else {
      Some(self.total.value(self.count))
    },
    population_stddev: moment_stddev(self.scale, self.squares, self.count),
  }
}

///|
fn SummaryState::observe_physical(
  self : SummaryState,
  data : PhysicalData,
) -> Unit raise CdfError {
  if data.values.length() > 1000000 ||
    shape_count(data.shape, 1000000L) != data.values.length().to_int64() {
    raise Invalid("physical summary shape and value budget disagree")
  }
  if data.missing < 0 ||
    data.marked_missing < 0 ||
    data.nonfinite < 0 ||
    data.outside_valid_range < 0 ||
    data.missing.to_int64() !=
    data.marked_missing.to_int64() +
    data.nonfinite.to_int64() +
    data.outside_valid_range.to_int64() {
    raise Invalid("physical summary exclusion counters disagree")
  }
  let mut excluded = 0
  for value in data.values {
    match value {
      None => excluded += 1
      Some(number) => {
        if number.is_nan() || number.is_inf() {
          raise Invalid(
            "decoded physical values were modified to nonfinite data",
          )
        }
        self.observe(value)
      }
    }
  }
  if excluded != data.missing {
    raise Invalid("decoded physical values and exclusion counters disagree")
  }
  self.missing += data.missing
  self.marked_missing += data.marked_missing
  self.nonfinite += data.nonfinite
  self.outside_valid_range += data.outside_valid_range
}

///|
// Scaled sum of squares, with compensated additions. Rescaling carries both
// the accumulated sum and its correction; raw squared magnitudes never form.
fn add_squares(
  scale : Double,
  squares : Double,
  correction : Double,
  added_scale : Double,
  added_squares : Double,
) -> (Double, Double, Double) {
  if added_scale == 0.0 || added_squares == 0.0 {
    return (scale, squares, correction)
  }
  if scale == 0.0 {
    return (added_scale, added_squares, 0.0)
  }
  let (new_scale, old_sum, old_correction) = if added_scale > scale {
    let ratio = scale / added_scale
    (added_scale, squares * ratio * ratio, correction * ratio * ratio)
  } else {
    (scale, squares, correction)
  }
  let ratio = added_scale / new_scale
  let term = added_squares * ratio * ratio - old_correction
  let sum = old_sum + term
  (new_scale, sum, sum - old_sum - term)
}

///|
fn moment_stddev(scale : Double, squares : Double, count : Int32) -> Double? {
  if count == 0 {
    return None
  }
  let value = scale * (squares.max(0.0) / count.to_double()).sqrt()
  if value.is_nan() || value.is_inf() {
    None
  } else {
    Some(value)
  }
}
