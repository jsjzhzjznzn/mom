// Tests for the protocol example. Each test round-trips through the encoder so
// the wire format stays self-consistent.

///|
test "text frame decodes end to end" {
  let wire = encode_text(7U, "hello")
  match frame()(wire.exact_view()) {
    @mom.Ok(message, rest) => {
      assert_eq(message.version, 1)
      assert_eq(message.flags, 0)
      assert_eq(message.request_id, 7U)
      match message.kind {
        Text(body) => assert_eq(body, "hello")
        _ => abort("expected a text body")
      }
      assert_eq(rest.length(), 0)
    }
    @mom.Err(err) => abort(Show::to_string(err))
    @mom.Incomplete(needed) =>
      abort("unexpected incomplete " + needed.to_string())
  }
}

///|
test "ping frame decodes without a payload" {
  let wire = encode_ping(1U)
  match message()(wire.exact_view()) {
    @mom.Ok(message, rest) => {
      assert_eq(message.kind, Ping)
      assert_eq(message.request_id, 1U)
      assert_eq(rest.length(), 0)
    }
    @mom.Err(err) => abort(Show::to_string(err))
    @mom.Incomplete(needed) =>
      abort("unexpected incomplete " + needed.to_string())
  }
}

///|
test "frame rejects trailing bytes" {
  // A valid ping frame plus one extra byte must not be accepted as a frame.
  let base = encode_ping(2U)
  let extra = base + b"\x00"
  match frame()(extra.exact_view()) {
    @mom.Err(err) => assert_eq(err.kind, @mom.Eof)
    @mom.Ok(_, _) => abort("expected eof to reject trailing bytes")
    @mom.Incomplete(_) => abort("unexpected incomplete")
  }
}

///|
test "unknown kind is reported with its position" {
  // Build a frame with an unknown body kind 0x7f.
  let out : Array[Byte] = []
  for ch in MAGIC.to_array() {
    out.push(ch.to_int().to_byte())
  }
  out.push((1 : Int32).to_byte())
  out.push((0 : Int32).to_byte())
  out.push((0 : Int32).to_byte())
  out.push((0 : Int32).to_byte())
  out.push((0 : Int32).to_byte())
  out.push((0 : Int32).to_byte())
  out.push((0x7f : Int32).to_byte())
  let wire = Bytes::from_array(out)
  match message()(wire.exact_view()) {
    @mom.Err(err) => {
      // The magic is 4 bytes, then version, flags and request id take 6 more.
      assert_eq(err.position, 10)
      assert_true(err.message.contains("unknown message kind"))
    }
    _ => abort("expected an error")
  }
}

///|
test "magic mismatch is reported before the body" {
  let wire = Bytes::from_array([b'\x4e', b'\x4f', b'\x4d', b'\x32'])
  match message()(wire.exact_view()) {
    @mom.Err(err) => {
      assert_eq(err.kind, @mom.Tag)
      assert_eq(err.position, 0)
    }
    _ => abort("expected an error")
  }
}

///|
test "truncated text body reports a length error" {
  // Length prefix claims five bytes but only three are present.
  let wire = encode_text(3U, "abc")
  // Chop the frame before the payload finishes.
  let cut = wire.exact_view().exact_view(end=wire.length() - 1)
  match message()(cut) {
    @mom.Err(err) =>
      // The last length-delimited read is what fails.
      assert_eq(err.kind, @mom.Length)
    _ => abort("expected a length error")
  }
}

///|
test "metric frame round-trips through the encoder" {
  let wire = encode_metric(11U, 2.5, "cpu")
  match frame()(wire.exact_view()) {
    @mom.Ok(message, rest) => {
      assert_eq(message.request_id, 11U)
      assert_eq(rest.length(), 0)
      match message.kind {
        Metric(value, label) => {
          assert_eq(value, 2.5)
          assert_eq(label, "cpu")
        }
        _ => abort("expected a metric body")
      }
    }
    @mom.Err(err) => abort(Show::to_string(err))
    @mom.Incomplete(needed) =>
      abort("unexpected incomplete " + needed.to_string())
  }
}

///|
test "metric frames carry negative values" {
  let wire = encode_metric(12U, 0.0 - 1.25, "temp")
  match frame()(wire.exact_view()) {
    @mom.Ok(message, _) =>
      match message.kind {
        Metric(value, label) => {
          assert_eq(value, 0.0 - 1.25)
          assert_eq(label, "temp")
        }
        _ => abort("expected a metric body")
      }
    _ => abort("expected a message")
  }
}

///|
test "metric frames preserve zero" {
  let wire = encode_metric(13U, 0.0, "idle")
  match frame()(wire.exact_view()) {
    @mom.Ok(message, _) =>
      match message.kind {
        Metric(value, _) => assert_eq(value, 0.0)
        _ => abort("expected a metric body")
      }
    _ => abort("expected a message")
  }
}
