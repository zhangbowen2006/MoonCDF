///|
/// Enforce the boundary limit before parsing without using the core parser's
/// max_nesting_depth label, which differs across supported toolchains. Quoted
/// brackets and escaped quotes do not contribute to the container depth.
fn parse_request_json(text : String) -> Json raise {
  let mut depth = 0
  let mut quoted = false
  let mut escaped = false
  for character in text.iter() {
    if quoted {
      if escaped {
        escaped = false
      } else if character == '\\' {
        escaped = true
      } else if character == '"' {
        quoted = false
      }
    } else if character == '"' {
      quoted = true
    } else if character == '[' || character == '{' {
      depth += 1
      if depth > 32 {
        raise @cdf.Invalid("JSON nesting depth exceeds 32")
      }
    } else if character == ']' || character == '}' {
      depth -= 1
    }
  }
  @json.parse(text, reject_duplicate_keys=true, preserve_number_repr=true)
}
