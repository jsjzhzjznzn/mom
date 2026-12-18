// Tests for the atomic combinators in basic.mbt.

///|
fn bytes_view(literal : String) -> BytesView {
  // Helper so tests can build byte inputs from readable literals.
  // `String::to_bytes` yields UTF-16 code units; build raw bytes per char
  // instead so that "abc" stays three bytes.
  let raw : Array[Byte] = []
  for ch in literal.to_array() {
    raw.push(ch.to_int().to_byte())
  }
  Bytes::from_array(raw).exact_view()
}

///|
fn bytes_view_from_codes(codes : Array[Int32]) -> BytesView {
  // Build a byte input straight from integer codes, for control characters.
  let raw : Array[Byte] = []
  for code in codes {
    raw.push(code.to_byte())
  }
  Bytes::from_array(raw).exact_view()
}

///|
fn decode(bytes : BytesView) -> String {
  // Render the raw bytes of a slice as readable text for assertions.
  let buf = StringBuilder()
  let mut i = 0
  while i < bytes.length() {
    buf.write_char(bytes.at(i).to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
test "tag matches and consumes only the prefix" {
  let input = bytes_view("hello world")
  let p : Parser[BytesView, Unit] = tag(bytes_view("hello"))
  match p(input) {
    Ok(_unit, rest) => {
      assert_eq(Input::input_len(rest), 6)
      assert_eq(Input::input_position(rest), 5)
      assert_eq(decode(Input::input_take(rest, 6)), " world")
    }
    Err(err) => abort(Show::to_string(err))
    Incomplete(needed) => abort("unexpected incomplete " + needed.to_string())
  }
}

///|
test "tag rejects a mismatching prefix" {
  let input = bytes_view("hello")
  let p : Parser[BytesView, Unit] = tag(bytes_view("world"))
  let result = p(input)
  assert_true(result.is_err())
  match result {
    Err(err) => {
      assert_eq(err.kind, Tag)
      assert_eq(err.position, 0)
    }
    _ => abort("expected an error")
  }
}

///|
test "tag reports insufficient input" {
  let input = bytes_view("hi")
  let p : Parser[BytesView, Unit] = tag(bytes_view("hello"))
  match p(input) {
    Err(err) => {
      assert_eq(err.kind, Tag)
      assert_eq(err.position, 0)
    }
    _ => abort("expected an error")
  }
}

///|
test "tag_value returns the matched slice" {
  let input = bytes_view("abcdef")
  let p : Parser[BytesView, BytesView] = tag_value(bytes_view("abc"))
  match p(input) {
    Ok(matched, rest) => {
      assert_eq(decode(matched), "abc")
      assert_eq(Input::input_len(rest), 3)
    }
    _ => abort("expected a match")
  }
}

///|
test "take slices a fixed size and advances" {
  let input = bytes_view("abcdef")
  let p : Parser[BytesView, BytesView] = take(2)
  match p(input) {
    Ok(head, rest) => {
      assert_eq(decode(head), "ab")
      assert_eq(Input::input_len(rest), 4)
      assert_eq(Input::input_position(rest), 2)
    }
    _ => abort("expected a match")
  }
}

///|
test "take fails when the input is too short" {
  let input = bytes_view("ab")
  let p : Parser[BytesView, BytesView] = take(3)
  match p(input) {
    Err(err) => assert_eq(err.kind, Take)
    _ => abort("expected an error")
  }
}

///|
test "rest consumes everything" {
  let input = bytes_view("abc")
  let p : Parser[BytesView, BytesView] = rest()
  match p(input) {
    Ok(all, rest_input) => {
      assert_eq(decode(all), "abc")
      assert_eq(Input::input_len(rest_input), 0)
      assert_eq(Input::input_position(rest_input), 3)
    }
    _ => abort("expected a match")
  }
}

///|
test "ignore discards the value but keeps the consumed prefix" {
  let input = bytes_view("abc")
  let inner : Parser[BytesView, BytesView] = take(2)
  let p : Parser[BytesView, Unit] = ignore(inner)
  match p(input) {
    Ok(_unit, rest) => assert_eq(Input::input_len(rest), 1)
    _ => abort("expected a match")
  }
}

///|
test "any_unit returns the first code and advances one unit" {
  let input = bytes_view_from_codes([0x41, 0x42])
  let p : Parser[BytesView, Int32] = any_unit()
  match p(input) {
    Ok(value, rest) => {
      assert_eq(value, 0x41)
      assert_eq(Input::input_position(rest), 1)
    }
    _ => abort("expected a unit")
  }
}

///|
test "any_unit reports exhaustion" {
  let input = bytes_view("")
  let p : Parser[BytesView, Int32] = any_unit()
  match p(input) {
    Err(err) => assert_eq(err.kind, Take)
    _ => abort("expected an error")
  }
}

///|
test "satisfy accepts matching units" {
  let input = bytes_view("xyz")
  let p : Parser[BytesView, Int32] = satisfy(
    fn(code) { code == 0x78 },
    "expected 'x'",
  )
  match p(input) {
    Ok(value, rest) => {
      assert_eq(value, 0x78)
      assert_eq(Input::input_position(rest), 1)
    }
    _ => abort("expected a match")
  }
}

///|
test "satisfy reports the predicate description" {
  let input = bytes_view("xyz")
  let p : Parser[BytesView, Int32] = satisfy(
    fn(code) { code == 0x79 },
    "expected 'y'",
  )
  match p(input) {
    Err(err) => {
      assert_eq(err.kind, Satisfy)
      assert_true(err.message.contains("expected 'y'"))
    }
    _ => abort("expected an error")
  }
}

///|
test "unit matches a specific code" {
  let input = bytes_view_from_codes([0x00, 0x01])
  let p : Parser[BytesView, Int32] = unit(0, "nul")
  match p(input) {
    Ok(value, rest) => {
      assert_eq(value, 0)
      assert_eq(Input::input_position(rest), 1)
    }
    _ => abort("expected a match")
  }
}

///|
test "one_of accepts members of the set" {
  let input = bytes_view("b")
  let p : Parser[BytesView, Int32] = one_of([0x61, 0x62, 0x63], "a, b or c")
  match p(input) {
    Ok(value, _) => assert_eq(value, 0x62)
    _ => abort("expected a match")
  }
}

///|
test "one_of rejects non-members" {
  let input = bytes_view("z")
  let p : Parser[BytesView, Int32] = one_of([0x61, 0x62], "a or b")
  match p(input) {
    Err(err) => assert_eq(err.kind, OneOf)
    _ => abort("expected an error")
  }
}

///|
test "take_while consumes a matching run" {
  let input = bytes_view("abc123")
  let is_alpha = fn(code) { code >= 0x61 && code <= 0x7a }
  let p : Parser[BytesView, BytesView] = take_while(is_alpha)
  match p(input) {
    Ok(run, rest) => {
      assert_eq(decode(run), "abc")
      assert_eq(Input::input_position(rest), 3)
    }
    _ => abort("expected a match")
  }
}

///|
test "take_while accepts an empty run" {
  let input = bytes_view("123")
  let is_alpha = fn(code) { code >= 0x61 && code <= 0x7a }
  let p : Parser[BytesView, BytesView] = take_while(is_alpha)
  match p(input) {
    Ok(run, rest) => {
      assert_eq(Input::input_len(run), 0)
      assert_eq(Input::input_position(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "take_while1 requires at least one unit" {
  let input = bytes_view("123")
  let is_alpha = fn(code) { code >= 0x61 && code <= 0x7a }
  let p : Parser[BytesView, BytesView] = take_while1(
    is_alpha, "expected letters",
  )
  match p(input) {
    Err(err) => {
      assert_eq(err.kind, TakeWhile)
      assert_eq(err.position, 0)
    }
    _ => abort("expected an error")
  }
}

///|
test "take_until stops before the delimiter" {
  let input = bytes_view("key=value;rest")
  let p : Parser[BytesView, BytesView] = take_until(bytes_view(";"))
  match p(input) {
    Ok(before, rest) => {
      assert_eq(decode(before), "key=value")
      assert_eq(Input::input_position(rest), 9)
      // The delimiter is left unconsumed for the next parser.
      assert_eq(Input::input_at(rest, 0), 0x3b)
    }
    _ => abort("expected a match")
  }
}

///|
test "take_until fails when the delimiter is missing" {
  let input = bytes_view("noseparator")
  let p : Parser[BytesView, BytesView] = take_until(bytes_view(";"))
  match p(input) {
    Err(err) => assert_eq(err.kind, TakeWhile)
    _ => abort("expected an error")
  }
}

///|
test "basic combinators work over text input" {
  let input = "hello, world"
  let p : Parser[StringView, Unit] = tag("hello")
  match p(input) {
    Ok(_unit, rest) => {
      assert_eq(Input::input_len(rest), 7)
      assert_eq(rest.to_owned(), ", world")
    }
    _ => abort("expected a match")
  }
}

///|
test "text take counts UTF-16 units" {
  // 'é' is a single code unit, '日' is a single BMP code unit.
  let input = "é日x"
  let p : Parser[StringView, StringView] = take(2)
  match p(input) {
    Ok(head, rest) => {
      assert_eq(head.to_owned(), "é日")
      assert_eq(rest.to_owned(), "x")
    }
    _ => abort("expected a match")
  }
}
