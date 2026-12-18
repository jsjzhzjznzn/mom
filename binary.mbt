// Binary readers.
//
// These combinators work on `BytesView` and decode fixed-width integers and
// floating point values in either endianness. They are the building blocks for
// binary protocol and file-format parsers.
//
// All multi-byte readers accumulate into `UInt64` first and then convert, so
// wide values never depend on intermediate signed arithmetic.

///|
/// Read a unit as a 64-bit value, for accumulating multi-byte integers.
fn[I : Input] unit_u64(input : I, i : Int32) -> UInt64 {
  Input::input_at(input, i).to_uint64()
}

///|
/// Read a single byte as an unsigned integer.
pub fn[I : Input] u8() -> Parser[I, Int32] {
  fn(input) {
    if Input::input_len(input) < 1 {
      if Input::input_is_partial(input) {
        Incomplete(1)
      } else {
        Err(
          ParseError::new(
            Take,
            Input::input_position(input),
            "expected 1 byte for u8",
          ),
        )
      }
    } else {
      Ok(Input::input_at(input, 0), Input::input_drop(input, 1))
    }
  }
}

///|
/// Read a big-endian unsigned 16-bit integer.
pub fn[I : Input] be_u16() -> Parser[I, Int32] {
  fn(input) {
    if Input::input_len(input) < 2 {
      if Input::input_is_partial(input) {
        Incomplete(2 - Input::input_len(input))
      } else {
        Err(
          ParseError::new(
            Take,
            Input::input_position(input),
            "expected 2 bytes for be_u16",
          ),
        )
      }
    } else {
      let mut acc : UInt64 = 0
      let mut i = 0
      while i < 2 {
        acc = (acc << 8).lor(unit_u64(input, i))
        i = i + 1
      }
      Ok(acc.to_int(), Input::input_drop(input, 2))
    }
  }
}

///|
/// Read a little-endian unsigned 16-bit integer.
pub fn[I : Input] le_u16() -> Parser[I, Int32] {
  fn(input) {
    if Input::input_len(input) < 2 {
      if Input::input_is_partial(input) {
        Incomplete(2 - Input::input_len(input))
      } else {
        Err(
          ParseError::new(
            Take,
            Input::input_position(input),
            "expected 2 bytes for le_u16",
          ),
        )
      }
    } else {
      let mut acc : UInt64 = 0
      let mut i = 1
      while i >= 0 {
        acc = (acc << 8).lor(unit_u64(input, i))
        i = i - 1
      }
      Ok(acc.to_int(), Input::input_drop(input, 2))
    }
  }
}

///|
/// Read a big-endian unsigned 24-bit integer.
pub fn[I : Input] be_u24() -> Parser[I, Int32] {
  fn(input) {
    if Input::input_len(input) < 3 {
      if Input::input_is_partial(input) {
        Incomplete(3 - Input::input_len(input))
      } else {
        Err(
          ParseError::new(
            Take,
            Input::input_position(input),
            "expected 3 bytes for be_u24",
          ),
        )
      }
    } else {
      let mut acc : UInt64 = 0
      let mut i = 0
      while i < 3 {
        acc = (acc << 8).lor(unit_u64(input, i))
        i = i + 1
      }
      Ok(acc.to_int(), Input::input_drop(input, 3))
    }
  }
}

///|
/// Read a little-endian unsigned 24-bit integer.
pub fn[I : Input] le_u24() -> Parser[I, Int32] {
  fn(input) {
    if Input::input_len(input) < 3 {
      if Input::input_is_partial(input) {
        Incomplete(3 - Input::input_len(input))
      } else {
        Err(
          ParseError::new(
            Take,
            Input::input_position(input),
            "expected 3 bytes for le_u24",
          ),
        )
      }
    } else {
      let mut acc : UInt64 = 0
      let mut i = 2
      while i >= 0 {
        acc = (acc << 8).lor(unit_u64(input, i))
        i = i - 1
      }
      Ok(acc.to_int(), Input::input_drop(input, 3))
    }
  }
}

///|
/// Read a big-endian unsigned 32-bit integer, returned as `UInt` so values
/// above `2^31 - 1` stay representable.
pub fn[I : Input] be_u32() -> Parser[I, UInt32] {
  fn(input) {
    if Input::input_len(input) < 4 {
      if Input::input_is_partial(input) {
        Incomplete(4 - Input::input_len(input))
      } else {
        Err(
          ParseError::new(
            Take,
            Input::input_position(input),
            "expected 4 bytes for be_u32",
          ),
        )
      }
    } else {
      let mut acc : UInt64 = 0
      let mut i = 0
      while i < 4 {
        acc = (acc << 8).lor(unit_u64(input, i))
        i = i + 1
      }
      Ok(acc.to_uint(), Input::input_drop(input, 4))
    }
  }
}

///|
/// Read a little-endian unsigned 32-bit integer.
pub fn[I : Input] le_u32() -> Parser[I, UInt32] {
  fn(input) {
    if Input::input_len(input) < 4 {
      if Input::input_is_partial(input) {
        Incomplete(4 - Input::input_len(input))
      } else {
        Err(
          ParseError::new(
            Take,
            Input::input_position(input),
            "expected 4 bytes for le_u32",
          ),
        )
      }
    } else {
      let mut acc : UInt64 = 0
      let mut i = 3
      while i >= 0 {
        acc = (acc << 8).lor(unit_u64(input, i))
        i = i - 1
      }
      Ok(acc.to_uint(), Input::input_drop(input, 4))
    }
  }
}

///|
/// Read a big-endian unsigned 64-bit integer.
pub fn[I : Input] be_u64() -> Parser[I, UInt64] {
  fn(input) {
    if Input::input_len(input) < 8 {
      if Input::input_is_partial(input) {
        Incomplete(8 - Input::input_len(input))
      } else {
        Err(
          ParseError::new(
            Take,
            Input::input_position(input),
            "expected 8 bytes for be_u64",
          ),
        )
      }
    } else {
      let mut acc : UInt64 = 0
      let mut i = 0
      while i < 8 {
        acc = (acc << 8).lor(Input::input_at(input, i).to_uint64())
        i = i + 1
      }
      Ok(acc, Input::input_drop(input, 8))
    }
  }
}

///|
/// Read a little-endian unsigned 64-bit integer.
pub fn[I : Input] le_u64() -> Parser[I, UInt64] {
  fn(input) {
    if Input::input_len(input) < 8 {
      if Input::input_is_partial(input) {
        Incomplete(8 - Input::input_len(input))
      } else {
        Err(
          ParseError::new(
            Take,
            Input::input_position(input),
            "expected 8 bytes for le_u64",
          ),
        )
      }
    } else {
      let mut acc : UInt64 = 0
      let mut i = 8
      while i > 0 {
        i = i - 1
        acc = (acc << 8).lor(Input::input_at(input, i).to_uint64())
      }
      Ok(acc, Input::input_drop(input, 8))
    }
  }
}

///|
/// Read a big-endian signed 16-bit integer.
pub fn[I : Input] be_i16() -> Parser[I, Int32] {
  map(be_u16(), fn(raw) { sign_extend16(raw) })
}

///|
/// Read a little-endian signed 16-bit integer.
pub fn[I : Input] le_i16() -> Parser[I, Int32] {
  map(le_u16(), fn(raw) { sign_extend16(raw) })
}

///|
/// Read a big-endian signed 24-bit integer.
pub fn[I : Input] be_i24() -> Parser[I, Int32] {
  map(be_u24(), fn(raw) { if raw >= 8388608 { raw - 16777216 } else { raw } })
}

///|
/// Read a big-endian signed 32-bit integer.
pub fn[I : Input] be_i32() -> Parser[I, Int32] {
  map(be_u32(), fn(raw) { raw.reinterpret_as_int() })
}

///|
/// Read a little-endian signed 32-bit integer.
pub fn[I : Input] le_i32() -> Parser[I, Int32] {
  map(le_u32(), fn(raw) { raw.reinterpret_as_int() })
}

///|
/// Read a big-endian signed 64-bit integer.
pub fn[I : Input] be_i64() -> Parser[I, Int64] {
  map(be_u64(), fn(raw) { raw.reinterpret_as_int64() })
}

///|
/// Read a little-endian 32-bit IEEE-754 float, widened to `Double`.
pub fn[I : Input] be_f32() -> Parser[I, Double] {
  map(be_u32(), fn(raw) { f32_bits_to_double(raw) })
}

///|
/// Read a little-endian 32-bit IEEE-754 float, widened to `Double`.
pub fn[I : Input] le_f32() -> Parser[I, Double] {
  map(le_u32(), fn(raw) { f32_bits_to_double(raw) })
}

///|
/// Read a big-endian 64-bit IEEE-754 double.
pub fn[I : Input] be_f64() -> Parser[I, Double] {
  map(be_u64(), fn(raw) { raw.reinterpret_as_double() })
}

///|
/// Read a little-endian 64-bit IEEE-754 double.
pub fn[I : Input] le_f64() -> Parser[I, Double] {
  map(le_u64(), fn(raw) { raw.reinterpret_as_double() })
}

///|
/// Sign-extend a raw 16-bit pattern held in `Int`.
fn sign_extend16(raw : Int32) -> Int32 {
  if raw >= 32768 {
    raw - 65536
  } else {
    raw
  }
}

///|
/// Decode an IEEE-754 binary32 bit pattern into a `Double`.
///
/// The three bit fields are unpacked and recombined arithmetically: the sign
/// multiplies, the mantissa becomes a fraction in `[1, 2)`, and the exponent is
/// applied as a power of two. Every finite binary32 value is exactly
/// representable as a `Double`, so no rounding is introduced.
fn f32_bits_to_double(bits : UInt32) -> Double {
  let sign_bit = bits.land(0x80000000U)
  let exponent = (bits.land(0x7F800000U) >> 23).reinterpret_as_int()
  let mantissa = bits.land(0x7FFFFFU).reinterpret_as_int()
  let sign : Double = if sign_bit != 0U { -1.0 } else { 1.0 }
  if exponent == 255 {
    // Infinity when the mantissa is zero, NaN otherwise.
    if mantissa == 0 {
      sign * f64_infinity()
    } else {
      f64_nan()
    }
  } else if exponent == 0 {
    // Subnormal: value = sign * mantissa * 2^-149.
    if mantissa == 0 {
      sign * 0.0
    } else {
      sign * mantissa.to_double() * pow2(-149)
    }
  } else {
    // Normal: value = sign * (1 + mantissa / 2^23) * 2^(exponent - 127).
    sign * (1.0 + mantissa.to_double() / 8388608.0) * pow2(exponent - 127)
  }
}

///|
/// Positive infinity as a `Double`, obtained without relying on bit
/// reinterpretation.
fn f64_infinity() -> Double {
  let zero : Double = 0.0
  let one : Double = 1.0
  one / zero
}

///|
/// A quiet NaN as a `Double`.
fn f64_nan() -> Double {
  let zero : Double = 0.0
  zero / zero
}

///|
/// `2^n` for the exponent range needed by the float decoder.
fn pow2(n : Int32) -> Double {
  let mut result : Double = 1.0
  let two : Double = 2.0
  let mut i = 0
  if n >= 0 {
    while i < n {
      result = result * two
      i = i + 1
    }
  } else {
    while i > n {
      result = result / two
      i = i - 1
    }
  }
  result
}

///|
/// Read a length-prefixed blob: a 32-bit little-endian length followed by that
/// many bytes of payload.
///
/// The length is validated before slicing, so a truncated blob reports
/// `Length` (or `Incomplete` in partial mode) instead of returning a short
/// slice.
pub fn[I : Input] length_prefixed() -> Parser[I, I] {
  fn(input) {
    match le_u32()(input) {
      Ok(raw_len, after_len) => {
        let len = raw_len.reinterpret_as_int()
        if len < 0 {
          Err(
            ParseError::new(
              Length,
              Input::input_position(input),
              "negative length prefix",
            ),
          )
        } else if Input::input_len(after_len) < len {
          if Input::input_is_partial(after_len) {
            Incomplete(len - Input::input_len(after_len))
          } else {
            Err(
              ParseError::new(
                Length,
                Input::input_position(after_len),
                "truncated length-prefixed payload",
              ),
            )
          }
        } else {
          Ok(
            Input::input_take(after_len, len),
            Input::input_drop(after_len, len),
          )
        }
      }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Read a payload whose length is produced by the `length` parser.
///
/// This is the generic form of `length_prefixed`: any length encoding works
/// (16-bit, 32-bit, big- or little-endian) as long as it yields an `Int`.
/// Callers usually wrap it with `map` to decode the payload.
pub fn[I : Input] length_data(length : Parser[I, Int32]) -> Parser[I, I] {
  fn(input) {
    match length(input) {
      Ok(len, after_len) =>
        if len < 0 {
          Err(
            ParseError::new(
              Length,
              Input::input_position(input),
              "negative payload length",
            ),
          )
        } else if Input::input_len(after_len) < len {
          if Input::input_is_partial(after_len) {
            Incomplete(len - Input::input_len(after_len))
          } else {
            Err(
              ParseError::new(
                Length,
                Input::input_position(after_len),
                "truncated length-delimited payload",
              ),
            )
          }
        } else {
          Ok(
            Input::input_take(after_len, len),
            Input::input_drop(after_len, len),
          )
        }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Read a payload of `n` bytes and discard it. Useful for reserved fields and
/// padding.
pub fn[I : Input] skip(n : Int32) -> Parser[I, Unit] {
  fn(input) {
    if Input::input_len(input) < n {
      if Input::input_is_partial(input) {
        Incomplete(n - Input::input_len(input))
      } else {
        Err(
          ParseError::new(
            Take,
            Input::input_position(input),
            "not enough input to skip",
          ),
        )
      }
    } else {
      Ok((), Input::input_drop(input, n))
    }
  }
}

///|
/// Succeed only when the input is exhausted.
pub fn[I : Input] eof() -> Parser[I, Unit] {
  fn(input) {
    if Input::input_is_partial(input) {
      // An empty buffer on a growing stream is not proof that the stream ended:
      // more units may still arrive, so ask for a feed before committing.
      Incomplete(1)
    } else if Input::input_len(input) == 0 {
      Ok((), input)
    } else {
      Err(
        ParseError::new(
          Eof,
          Input::input_position(input),
          "expected end of input",
        ),
      )
    }
  }
}
