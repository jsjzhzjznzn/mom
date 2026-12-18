///|
test "metric encoder handles pi closely" {
  let wire = encode_metric(1U, 3.141592653589793, "pi")
  match frame()(wire.exact_view()) {
    @mom.Ok(message, _) =>
      match message.kind {
        Metric(value, _) => {
          assert_true(value > 3.1415926)
          assert_true(value < 3.141593)
        }
        _ => abort("metric expected")
      }
    _ => abort("message expected")
  }
}

///|
test "metric encoder rounds a mantissa carry" {
  // 1.9999999 rounds up to 2.0 in binary32; the encoder must still produce a
  // value that decodes finite and near 2.
  let wire = encode_metric(2U, 1.9999999, "n")
  match frame()(wire.exact_view()) {
    @mom.Ok(message, _) =>
      match message.kind {
        Metric(value, _) => {
          assert_true(value >= 1.999)
          assert_true(value <= 2.001)
        }
        _ => abort("metric expected")
      }
    _ => abort("message expected")
  }
}
