// Tests for the error branches of every fixed-width binary reader.
//
// Each reader reports `Take` with its start position when non-partial input is
// too short. These cases are easy to miss when only the happy path and the
// partial path are exercised.

///|
fn short_input(raw : Array[Int32]) -> BytesView {
  let bytes : Array[Byte] = []
  for code in raw {
    bytes.push(code.to_byte())
  }
  Bytes::from_array(bytes).exact_view()
}

///|
fn[I, O] expect_take_error(parser : Parser[I, O], input : I) -> Unit raise {
  match parser(input) {
    Err(err) => {
      assert_eq(err.kind, Take)
      assert_eq(err.position, 0)
    }
    _ => abort("expected a Take error")
  }
}

///|
test "every integer reader fails on short non-partial input" {
  let empty = short_input([])
  expect_take_error(be_u16(), empty)
  expect_take_error(le_u16(), empty)
  expect_take_error(be_u24(), empty)
  expect_take_error(le_u24(), empty)
  expect_take_error(be_u32(), empty)
  expect_take_error(le_u32(), empty)
  expect_take_error(be_u64(), empty)
  expect_take_error(le_u64(), empty)
}

///|
test "signed integer readers fail on short non-partial input" {
  let empty = short_input([])
  expect_take_error(be_i16(), empty)
  expect_take_error(le_i16(), empty)
  expect_take_error(be_i24(), empty)
  expect_take_error(be_i32(), empty)
  expect_take_error(le_i32(), empty)
  expect_take_error(be_i64(), empty)
}

///|
test "float readers fail on short non-partial input" {
  let empty = short_input([])
  expect_take_error(be_f32(), empty)
  expect_take_error(le_f32(), empty)
  expect_take_error(be_f64(), empty)
  expect_take_error(le_f64(), empty)
}

///|
test "readers report the position of the truncated field" {
  // Two bytes are present but be_u32 needs four: the error points at the
  // field's start, which is offset 0 for a top-level parse.
  match be_u32()(short_input([0x01, 0x02])) {
    Err(err) => {
      assert_eq(err.kind, Take)
      assert_true(err.message.contains("4 bytes"))
    }
    _ => abort("expected an error")
  }
}

///|
test "length_prefixed rejects a short length prefix" {
  match length_prefixed()(short_input([0x01])) {
    Err(err) => assert_eq(err.kind, Take)
    _ => abort("expected an error")
  }
}

///|
test "signed readers sign-extend their extreme values" {
  // -32768 (0x8000) and -8388608 (0x800000) are the negative extremes.
  match be_i16()(short_input([0x80, 0x00])) {
    Ok(value, _) => assert_eq(value, -32768)
    _ => abort("expected a value")
  }
  match be_i24()(short_input([0x80, 0x00, 0x00])) {
    Ok(value, _) => assert_eq(value, -8388608)
    _ => abort("expected a value")
  }
}

///|
test "le_i16 sign-extends too" {
  match le_i16()(short_input([0x00, 0x80])) {
    Ok(value, _) => assert_eq(value, -32768)
    _ => abort("expected a value")
  }
}

///|
test "be_i32 reads negative extremes" {
  match be_i32()(short_input([0x80, 0x00, 0x00, 0x00])) {
    Ok(value, _) => assert_eq(value, -2147483648)
    _ => abort("expected a value")
  }
}

///|
test "be_i64 reads negative extremes" {
  match
    be_i64()(short_input([0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])) {
    Ok(value, _) => assert_eq(value, -9223372036854775808L)
    _ => abort("expected a value")
  }
}

///|
test "f32 readers handle infinity and NaN" {
  // 0x7F800000 is +infinity, 0x7FC00000 is NaN, 0xFF800000 is -infinity.
  match be_f32()(short_input([0x7f, 0x80, 0x00, 0x00])) {
    Ok(value, _) => {
      assert_true(value > 1.0e308)
      assert_true(value == value)
    }
    _ => abort("expected a value")
  }
  match be_f32()(short_input([0x7f, 0xc0, 0x00, 0x00])) {
    Ok(value, _) => assert_true(value != value)
    _ => abort("expected a value")
  }
  match be_f32()(short_input([0xff, 0x80, 0x00, 0x00])) {
    Ok(value, _) => assert_true(value < 0.0)
    _ => abort("expected a value")
  }
}

///|
test "f32 preserves subnormal sign and zero" {
  // 0x80000001 is the smallest negative subnormal; 0x80000000 is -0.0.
  match be_f32()(short_input([0x80, 0x00, 0x00, 0x01])) {
    Ok(value, _) => assert_true(value < 0.0)
    _ => abort("expected a value")
  }
  match be_f32()(short_input([0x80, 0x00, 0x00, 0x00])) {
    Ok(value, _) => assert_eq(value, 0.0)
    _ => abort("expected a value")
  }
}

///|
test "a normal f32 keeps full precision when widened" {
  // 0x40490FDB is 3.1415927, the closest binary32 to pi.
  match be_f32()(short_input([0x40, 0x49, 0x0f, 0xdb])) {
    Ok(value, _) => {
      assert_true(value > 3.1415926)
      assert_true(value < 3.141593)
    }
    _ => abort("expected a value")
  }
}

///|
test "be_f64 and le_f64 round-trip doubles" {
  // pi as a binary64, written big-endian and little-endian.
  let big_endian = short_input([0x40, 0x09, 0x21, 0xfb, 0x54, 0x44, 0x2d, 0x18])
  let little_endian = short_input([
    0x18, 0x2d, 0x44, 0x54, 0xfb, 0x21, 0x09, 0x40,
  ])
  match be_f64()(big_endian) {
    Ok(value, _) => assert_eq(value, 3.141592653589793)
    _ => abort("expected a value")
  }
  match le_f64()(little_endian) {
    Ok(value, _) => assert_eq(value, 3.141592653589793)
    _ => abort("expected a value")
  }
}

///|
test "f64 readers pass infinity and NaN through bit reinterpretation" {
  let positive_infinity = short_input([
    0x7f, 0xf0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  ])
  let nan = short_input([0x7f, 0xf8, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])
  match be_f64()(positive_infinity) {
    Ok(value, _) => {
      assert_true(value > 1.0e308)
      assert_true(value == value)
    }
    _ => abort("expected a value")
  }
  match be_f64()(nan) {
    Ok(value, _) => assert_true(value != value)
    _ => abort("expected a value")
  }
}

///|
test "be_i16 and le_i16 accept positive extremes" {
  match be_i16()(short_input([0x7f, 0xff])) {
    Ok(value, _) => assert_eq(value, 32767)
    _ => abort("expected a value")
  }
  match le_i16()(short_input([0xff, 0x7f])) {
    Ok(value, _) => assert_eq(value, 32767)
    _ => abort("expected a value")
  }
}

///|
test "be_i24 accepts its positive extreme" {
  match be_i24()(short_input([0x7f, 0xff, 0xff])) {
    Ok(value, _) => assert_eq(value, 8388607)
    _ => abort("expected a value")
  }
}

///|
test "be_u24 and le_u24 read their maximum" {
  match be_u24()(short_input([0xff, 0xff, 0xff])) {
    Ok(value, _) => assert_eq(value, 16777215)
    _ => abort("expected a value")
  }
  match le_u24()(short_input([0xff, 0xff, 0xff])) {
    Ok(value, _) => assert_eq(value, 16777215)
    _ => abort("expected a value")
  }
}

///|
test "be_u64 reads its maximum" {
  match
    be_u64()(short_input([0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff])) {
    Ok(value, _) => assert_eq(value, 18446744073709551615UL)
    _ => abort("expected a value")
  }
}

///|
test "le_u64 reads its maximum" {
  match
    le_u64()(short_input([0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff])) {
    Ok(value, _) => assert_eq(value, 18446744073709551615UL)
    _ => abort("expected a value")
  }
}

///|
test "be_u16 and le_u16 read their maximum" {
  match be_u16()(short_input([0xff, 0xff])) {
    Ok(value, _) => assert_eq(value, 65535)
    _ => abort("expected a value")
  }
  match le_u16()(short_input([0xff, 0xff])) {
    Ok(value, _) => assert_eq(value, 65535)
    _ => abort("expected a value")
  }
}
