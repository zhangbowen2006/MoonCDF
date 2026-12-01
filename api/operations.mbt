///|
fn dispatch(value : Json) -> Json raise @cdf.CdfError {
  let fields = object(value, [
    "op", "file", "files", "document", "variable", "start", "count", "stride", "physical",
    "axes", "selections", "records", "batches", "format", "values", "attributes",
    "units", "calendar", "reduction", "keep_dimensions", "dimension", "lower", "upper",
  ])
  let op = string(required(fields, "op"))
  let allowed = match op {
    "encode" => ["op", "document"]
    "time" => ["op", "values", "units", "calendar"]
    "concatenate" => ["op", "files"]
    "inspect" => ["op", "file"]
    "read" =>
      ["op", "file", "variable", "start", "count", "stride", "physical", "axes"]
    "stats" => ["op", "file", "variable", "start", "count", "stride"]
    "reduce" =>
      [
        "op", "file", "variable", "start", "count", "stride", "axes", "reduction",
        "keep_dimensions",
      ]
    "range" => ["op", "file", "dimension", "lower", "upper", "stride"]
    "times" => ["op", "file", "variable"]
    "subset" => ["op", "file", "selections"]
    "append" => ["op", "file", "records", "batches"]
    "replace" =>
      [
        "op", "file", "variable", "start", "count", "stride", "values", "physical",
      ]
    "convert" => ["op", "file", "format"]
    "attributes" => ["op", "file", "attributes"]
    _ => raise @cdf.Unsupported("unknown operation: " + op)
  }
  let _ = object(value, allowed)
  if op == "encode" {
    return output_file(@cdf.write_bytes(document(required(fields, "document"))))
  }
  if op == "time" {
    let calendar = match fields.get("calendar") {
      None => @cdf.Standard
      Some(v) => @cdf.calendar_from_name(string(v))
    }
    let units = @cdf.parse_time_units(
      string(required(fields, "units")),
      calendar~,
    )
    return {
      "ok": true,
      "values": Json::array(
        array(required(fields, "values")).map(v => {
          Json::string(@cdf.decode_time(real(v), units).format())
        }),
      ),
    }
  }
  if op == "concatenate" {
    let files = array(required(fields, "files"), limit=64)
    let mut budget = 89478488
    let datasets = files.map(v => {
      budget -= string(v).length()
      if budget < 0 {
        raise @cdf.ResourceLimit("combined files exceed 64 MiB")
      }
      file(v)
    })
    return output_file(@cdf.concatenate(datasets))
  }
  let dataset = file(required(fields, "file"))
  if op == "range" {
    let step = match fields.get("stride") {
      None => 1L
      Some(v) => signed(v)
    }
    let selection = dataset.coordinate_window(
      string(required(fields, "dimension")),
      real(required(fields, "lower")),
      real(required(fields, "upper")),
      stride=step,
    )
    return {
      "ok": true,
      "selection": {
        "dimension": Json::string(selection.dimension),
        "start": Json::string(selection.start.to_string()),
        "count": Json::string(selection.count.to_string()),
        "stride": Json::string(selection.stride.to_string()),
      },
    }
  }
  if op == "inspect" {
    return { "ok": true, "metadata": metadata(dataset) }
  }
  if op == "convert" {
    return output_file(dataset.convert(format(required(fields, "format"))))
  }
  if op == "attributes" {
    return output_file(
      dataset.with_global_attributes(
        attributes(array(required(fields, "attributes"), limit=4096)),
      ),
    )
  }
  if op == "subset" {
    let selections : Array[@cdf.AxisSelection] = array(
      required(fields, "selections"),
      limit=4096,
    ).map(v => {
      let s = object(v, ["dimension", "start", "count", "stride"])
      let stride = match s.get("stride") {
        None => 1L
        Some(v) => signed(v)
      }
      {
        dimension: string(required(s, "dimension")),
        start: signed(required(s, "start")),
        count: signed(required(s, "count")),
        stride,
      }
    })
    return output_file(dataset.subset(selections))
  }
  if op == "append" {
    let batches : Array[@cdf.RecordBatch] = array(
      required(fields, "batches"),
      limit=4096,
    ).map(v => {
      let batch = object(v, ["variable", "values"])
      let variable = string(required(batch, "variable"))
      let dtype = dataset.variable(variable).data_type
      {
        variable,
        values: array(required(batch, "values")).map(v => scalar(v, dtype)),
      }
    })
    return output_file(
      dataset.append(signed(required(fields, "records")), batches),
    )
  }
  let name = string(required(fields, "variable"))
  if op == "times" {
    return {
      "ok": true,
      "values": Json::array(
        dataset
        .times(name)
        .map(t => {
          match t {
            None => Json::null()
            Some(t) => Json::string(t.format())
          }
        }),
      ),
    }
  }
  let info = dataset.variable(name)
  let start = numbers(fields, "start", Array::make(info.shape.length(), 0L))
  let count = numbers(fields, "count", info.shape)
  let stride = numbers(fields, "stride", Array::make(info.shape.length(), 1L))
  let is_physical = match fields.get("physical") {
    None => false
    Some(v) => boolean(v)
  }
  if op == "replace" {
    let source = array(required(fields, "values"))
    let values = if is_physical {
      @cdf.pack_physical(
        source.map(v => {
          match v {
            Null => None
            _ => Some(real(v))
          }
        }),
        info.data_type,
        info.attributes,
      )
    } else {
      source.map(v => scalar(v, info.data_type))
    }
    return output_file(
      dataset.replace_section(name, start, count, values, stride~),
    )
  }
  let raw = dataset.section(name, start, count, stride~)
  if op == "reduce" {
    let reduction = match string(required(fields, "reduction")) {
      "mean" => @cdf.Mean
      "min" => @cdf.Minimum
      "max" => @cdf.Maximum
      "sum" => @cdf.Sum
      "count" => @cdf.Count
      "stddev" => @cdf.PopulationStddev
      _ => raise @cdf.Unsupported("unsupported reduction")
    }
    let axes = array(required(fields, "axes"), limit=16).map(v => {
      let n = signed(v)
      if n < 0L || n > 15L {
        raise @cdf.Invalid("reduction axis outside rank budget")
      }
      n.to_int()
    })
    let keep_dimensions = match fields.get("keep_dimensions") {
      None => false
      Some(v) => boolean(v)
    }
    let reduced = @cdf.reduce_physical(
      raw.shape,
      @cdf.decode_physical(raw, info.attributes).values,
      axes,
      reduction,
      keep_dimensions~,
    )
    return {
      "ok": true,
      "shape": Json::array(reduced.shape.map(n => Json::string(n.to_string()))),
      "values": physical_json(reduced.values),
      "counts": Json::array(
        reduced.counts.map(n => Json::number(n.to_double())),
      ),
    }
  }
  let block = match fields.get("axes") {
    None => raw
    Some(v) => {
      let axes = array(v, limit=16).map(v => {
        let n = signed(v)
        if n < 0L || n > 15L {
          raise @cdf.Invalid("permutation axis outside rank budget")
        }
        n.to_int()
      })
      @cdf.transpose(raw, axes)
    }
  }
  let shape = Json::array(block.shape.map(n => Json::string(n.to_string())))
  if is_physical || op == "stats" {
    let physical = @cdf.decode_physical(block, info.attributes)
    let stats = summary_json(@cdf.summarize(physical.values))
    return {
      "ok": true,
      "shape": shape,
      "values": if op == "stats" {
        Json::null()
      } else {
        physical_json(physical.values)
      },
      "summary": stats,
      "outside_valid_range": Json::number(
        physical.outside_valid_range.to_double(),
      ),
      "nonfinite": Json::number(physical.nonfinite.to_double()),
    }
  }
  {
    "ok": true,
    "dtype": Json::string(kind_name(info.data_type)),
    "shape": shape,
    "values": Json::array(block.values.map(scalar_json)),
  }
}

///|
/// Stable JSON boundary for JS and Wasm hosts. Raw integers are decimal strings.
/// File transformations return a new complete base64 file; input bytes are immutable.
pub fn run_json(text : String) -> String {
  if text.length() > 100663296 {
    return "{\"ok\":false,\"error\":{\"code\":\"LIMIT\",\"message\":\"request exceeds 96 MiB\"}}"
  }
  let value = @json.parse(
    text,
    max_nesting_depth=32,
    reject_duplicate_keys=true,
  ) catch {
    _ =>
      return "{\"ok\":false,\"error\":{\"code\":\"INVALID_JSON\",\"message\":\"malformed, duplicate-key or deeply nested JSON\"}}"
  }
  let response = dispatch(value) catch {
    @cdf.Invalid(message) => failure("INVALID", message)
    @cdf.Truncated(message) => failure("TRUNCATED", message)
    @cdf.Unsupported(message) => failure("UNSUPPORTED", message)
    @cdf.ResourceLimit(message) => failure("LIMIT", message)
  }
  response.stringify()
}

///|
fn failure(code : String, message : String) -> Json {
  {
    "ok": false,
    "error": { "code": Json::string(code), "message": Json::string(message) },
  }
}
