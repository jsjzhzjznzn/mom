// Tests for the binary readers in binary.mbt.

///|
fn bin_input(raw : Array[Int32]) -> BytesView {
  let bytes : Array[Byte] = []
  for code in raw {
    bytes.push(code.to_byte())
  }
  Bytes::from_array(bytes).exact_view()
}

///|
test "u8 reads one byte" {
  let input = bin_input([0x7f, 0x00])
  let p : Parser[BytesView, Int32] = u8()
  match p(input) {
    Ok(value, rest) => {
      assert_eq(value, 0x7f)
      assert_eq(Input::input_position(rest), 1)
    }
    _ => abort("expected a byte")
  }
}

///|
test "u8 reports exhaustion" {
  let input = bin_input([])
  let p : Parser[BytesView, Int32] = u8()
  match p(input) {
    Err(err) => assert_eq(err.kind, Take)
    _ => abort("expected an error")
  }
}

///|
test "be_u16 decodes big-endian pairs" {
  let input = bin_input([0x12, 0x34])
  let p : Parser[BytesView, Int32] = be_u16()
  match p(input) {
    Ok(value, rest) => {
      assert_eq(value, 0x1234)
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a value")
  }
}

///|
test "le_u16 decodes little-endian pairs" {
  let input = bin_input([0x34, 0x12])
  let p : Parser[BytesView, Int32] = le_u16()
  match p(input) {
    Ok(value, _) => assert_eq(value, 0x1234)
    _ => abort("expected a value")
  }
}

///|
test "be_u24 decodes three bytes" {
  let input = bin_input([0x01, 0x02, 0x03])
  let p : Parser[BytesView, Int32] = be_u24()
  match p(input) {
    Ok(value, _) => assert_eq(value, 0x010203)
    _ => abort("expected a value")
  }
}

///|
test "le_u24 decodes three bytes in reverse" {
  let input = bin_input([0x03, 0x02, 0x01])
  let p : Parser[BytesView, Int32] = le_u24()
  match p(input) {
    Ok(value, _) => assert_eq(value, 0x010203)
    _ => abort("expected a value")
  }
}

///|
test "be_u32 keeps values above the signed range" {
  let input = bin_input([0xff, 0xff, 0xff, 0xff])
  let p : Parser[BytesView, UInt32] = be_u32()
  match p(input) {
    Ok(value, _) => assert_eq(value, 4294967295U)
    _ => abort("expected a value")
  }
}

///|
test "le_u32 decodes little-endian words" {
  let input = bin_input([0x78, 0x56, 0x34, 0x12])
  let p : Parser[BytesView, UInt32] = le_u32()
  match p(input) {
    Ok(value, _) => assert_eq(value, 0x12345678U)
    _ => abort("expected a value")
  }
}

///|
test "be_u64 decodes eight bytes" {
  let input = bin_input([0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02])
  let p : Parser[BytesView, UInt64] = be_u64()
  match p(input) {
    Ok(value, _) => assert_eq(value, 0x0100000000000002UL)
    _ => abort("expected a value")
  }
}

///|
test "le_u64 decodes eight bytes in reverse" {
  let input = bin_input([0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01])
  let p : Parser[BytesView, UInt64] = le_u64()
  match p(input) {
    Ok(value, _) => assert_eq(value, 0x0100000000000002UL)
    _ => abort("expected a value")
  }
}

///|
test "be_i16 sign-extends negative values" {
  let input = bin_input([0xff, 0xff])
  let p : Parser[BytesView, Int32] = be_i16()
  match p(input) {
    Ok(value, _) => assert_eq(value, -1)
    _ => abort("expected a value")
  }
}

///|
test "be_i24 sign-extends negative values" {
  let input = bin_input([0xff, 0xff, 0xfe])
  let p : Parser[BytesView, Int32] = be_i24()
  match p(input) {
    Ok(value, _) => assert_eq(value, -2)
    _ => abort("expected a value")
  }
}

///|
test "le_i32 reads negative words" {
  let input = bin_input([0xff, 0xff, 0xff, 0xff])
  let p : Parser[BytesView, Int32] = le_i32()
  match p(input) {
    Ok(value, _) => assert_eq(value, -1)
    _ => abort("expected a value")
  }
}

///|
test "be_f32 decodes one" {
  // 0x3F800000 is 1.0 in IEEE-754 binary32.
  let input = bin_input([0x3f, 0x80, 0x00, 0x00])
  let p : Parser[BytesView, Double] = be_f32()
  match p(input) {
    Ok(value, _) => assert_eq(value, 1.0)
    _ => abort("expected a value")
  }
}

///|
test "le_f32 decodes two and a half" {
  // 0x40200000 is 2.5; little-endian byte order is 00 00 20 40.
  let input = bin_input([0x00, 0x00, 0x20, 0x40])
  let p : Parser[BytesView, Double] = le_f32()
  match p(input) {
    Ok(value, _) => assert_eq(value, 2.5)
    _ => abort("expected a value")
  }
}

///|
test "be_f32 decodes a subnormal without losing sign" {
  // 0x00000001 is the smallest positive subnormal, 2^-149.
  let input = bin_input([0x00, 0x00, 0x00, 0x01])
  let p : Parser[BytesView, Double] = be_f32()
  match p(input) {
    Ok(value, _) => {
      assert_true(value > 0.0)
      assert_true(value < 1.0e-37)
    }
    _ => abort("expected a value")
  }
}

///|
test "le_f64 round-trips a double" {
  // 0x400921FB54442D18 is pi; little-endian byte order reverses the bytes.
  let input = bin_input([0x18, 0x2d, 0x44, 0x54, 0xfb, 0x21, 0x09, 0x40])
  let p : Parser[BytesView, Double] = le_f64()
  match p(input) {
    Ok(value, _) => assert_eq(value, 3.141592653589793)
    _ => abort("expected a value")
  }
}

///|
test "length_prefixed reads the payload after the length" {
  // 3-byte payload: length 0x00000003 little-endian, then "abc".
  let input = bin_input([0x03, 0x00, 0x00, 0x00, 0x61, 0x62, 0x63])
  let p : Parser[BytesView, BytesView] = length_prefixed()
  match p(input) {
    Ok(payload, rest) => {
      assert_eq(Input::input_len(payload), 3)
      assert_eq(Input::input_at(payload, 0), 0x61)
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a payload")
  }
}

///|
test "length_prefixed rejects a truncated payload" {
  // Length says 5 but only 2 payload bytes follow.
  let input = bin_input([0x05, 0x00, 0x00, 0x00, 0x61, 0x62])
  let p : Parser[BytesView, BytesView] = length_prefixed()
  match p(input) {
    Err(err) => assert_eq(err.kind, Length)
    _ => abort("expected an error")
  }
}

///|
test "length_prefixed accepts an empty payload" {
  let input = bin_input([0x00, 0x00, 0x00, 0x00, 0xaa])
  let p : Parser[BytesView, BytesView] = length_prefixed()
  match p(input) {
    Ok(payload, rest) => {
      assert_eq(Input::input_len(payload), 0)
      assert_eq(Input::input_len(rest), 1)
    }
    _ => abort("expected a payload")
  }
}

///|
test "skip consumes bytes without producing a value" {
  let input = bin_input([0x01, 0x02, 0x03, 0x04])
  let p : Parser[BytesView, Unit] = skip(3)
  match p(input) {
    Ok(_, rest) => assert_eq(Input::input_position(rest), 3)
    _ => abort("expected a skip")
  }
}

///|
test "skip fails when there are too few bytes" {
  let input = bin_input([0x01])
  let p : Parser[BytesView, Unit] = skip(3)
  match p(input) {
    Err(err) => assert_eq(err.kind, Take)
    _ => abort("expected an error")
  }
}

///|
test "eof succeeds only on empty input" {
  let empty = bin_input([])
  let non_empty = bin_input([0x00])
  let p : Parser[BytesView, Unit] = eof()
  match p(empty) {
    Ok(_, rest) => assert_eq(Input::input_len(rest), 0)
    _ => abort("expected eof to succeed")
  }
  match p(non_empty) {
    Err(err) => assert_eq(err.kind, Eof)
    _ => abort("expected eof to fail")
  }
}

///|
test "binary readers chain with the combinators" {
  // A tiny record: u8 tag, be_u16 length, then that many payload bytes.
  let input = bin_input([0x01, 0x00, 0x02, 0xde, 0xad])
  let record : Parser[BytesView, (Int32, Int32, BytesView)] = fn(source) {
    match u8()(source) {
      Ok(tag, r1) =>
        match be_u16()(r1) {
          Ok(len, r2) =>
            match take(len)(r2) {
              Ok(payload, r3) => Ok((tag, len, payload), r3)
              Err(err) => Err(err)
              Incomplete(needed) => Incomplete(needed)
            }
          Err(err) => Err(err)
          Incomplete(needed) => Incomplete(needed)
        }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
  match record(input) {
    Ok((tag, len, payload), rest) => {
      assert_eq(tag, 1)
      assert_eq(len, 2)
      assert_eq(Input::input_at(payload, 0), 0xde)
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a record")
  }
}

///|
test "binary readers report incomplete on partial input" {
  let input = bin_input([])
  let p : Parser[BytesView, Int32] = be_u16()
  // BytesView is never partial, so exhaustion surfaces as an error.
  match p(input) {
    Err(err) => assert_eq(err.kind, Take)
    _ => abort("expected an error")
  }
}
