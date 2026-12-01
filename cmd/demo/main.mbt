///|
fn main raise {
  let document : @cdf.Document = {
    format: @cdf.Cdf2,
    dimensions: [{ name: "sample", length: 3L, unlimited: false, }],
    attributes: [@cdf.text_attribute("title", "MoonCDF runnable example")],
    variables: [
      {
        name: "temperature",
        data_type: @cdf.Int16,
        dimensions: [0],
        attributes: [
          {
            name: "scale_factor",
            data_type: @cdf.Float64,
            values: [@cdf.Real(0.5)],
          },
        ],
        values: [@cdf.Signed(10L), @cdf.Signed(20L), @cdf.Int16.fill_value()],
      },
    ],
  }
  let bytes = @cdf.write_bytes(document)
  let dataset = @cdf.open_bytes(bytes)
  let physical = dataset.physical_section("temperature", [0L], [3L])
  let summary = @cdf.summarize(physical.values)
  println(
    "CDF-2 bytes=\{bytes.length()}, valid=\{summary.count}, missing=\{summary.missing}",
  )
  if summary.mean is Some(mean) {
    println("physical mean=\{mean}")
  }
}
