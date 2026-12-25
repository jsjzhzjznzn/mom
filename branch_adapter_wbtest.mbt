// Tests for the lookahead and output-adapter combinators in branch.mbt.

///|
fn adapter_bytes(literal : String) -> BytesView {
  let raw : Array[Byte] = []
  for ch in literal.to_array() {
    raw.push(ch.to_int().to_byte())
  }
  Bytes::from_array(raw).exact_view()
}

///|
fn adapter_growing(input : BytesView) -> PartialView[BytesView] {
  PartialView::new(input, true)
}

///|
fn adapter_decode(bytes : BytesView) -> String {
  let buf = StringBuilder()
  let mut i = 0
  while i < bytes.length() {
    buf.write_char(bytes.at(i).to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
test "peek returns the output without consuming input" {
  let p : Parser[BytesView, Int32] = peek(u8())
  match p(adapter_bytes("ab")) {
    Ok(out, rest) => {
      assert_eq(out, 0x61)
      assert_eq(Input::input_position(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "peek propagates errors and incompleteness" {
  let p : Parser[BytesView, Unit] = peek(tag(adapter_bytes("z")))
  match p(adapter_bytes("ab")) {
    Err(err) => assert_eq(err.kind, Tag)
    _ => abort("expected an error")
  }
  let q : Parser[PartialView[BytesView], Int32] = peek(u8())
  match q(adapter_growing(adapter_bytes(""))) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "not succeeds without consuming when the inner parser fails" {
  let p : Parser[BytesView, Unit] = not(tag(adapter_bytes("z")), "no z")
  match p(adapter_bytes("abc")) {
    Ok(_, rest) => assert_eq(Input::input_position(rest), 0)
    _ => abort("expected a match")
  }
}

///|
test "not rejects input when the inner parser succeeds" {
  let p : Parser[BytesView, Unit] = not(tag(adapter_bytes("a")), "no a")
  match p(adapter_bytes("abc")) {
    Err(err) => {
      assert_eq(err.kind, Custom("not"))
      assert_eq(err.message, "no a")
      assert_eq(err.position, 0)
    }
    _ => abort("expected a rejection")
  }
}

///|
test "not waits for more input on a partial stream" {
  let p : Parser[PartialView[BytesView], Unit] = not(
    tag(adapter_growing(adapter_bytes("ab"))),
    "no ab",
  )
  match p(adapter_growing(adapter_bytes("a"))) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "recognize returns the consumed slice and discards the output" {
  let p : Parser[BytesView, BytesView] = recognize(pair(u8(), u8()))
  match p(adapter_bytes("abcd")) {
    Ok(slice, rest) => {
      assert_eq(adapter_decode(slice), "ab")
      assert_eq(Input::input_position(rest), 2)
    }
    _ => abort("expected a match")
  }
}

///|
test "recognize propagates failures and incompleteness" {
  let p : Parser[BytesView, BytesView] = recognize(tag(adapter_bytes("z")))
  match p(adapter_bytes("ab")) {
    Err(err) => assert_eq(err.kind, Tag)
    _ => abort("expected an error")
  }
  let q : Parser[PartialView[BytesView], PartialView[BytesView]] = recognize(
    take(3),
  )
  match q(adapter_growing(adapter_bytes("a"))) {
    Incomplete(needed) => assert_eq(needed, 2)
    _ => abort("expected an incomplete result")
  }
}

///|
test "value replaces the inner output with a fixed value" {
  let p : Parser[BytesView, String] = value("letter-a", tag(adapter_bytes("a")))
  match p(adapter_bytes("ab")) {
    Ok(out, rest) => {
      assert_eq(out, "letter-a")
      assert_eq(Input::input_position(rest), 1)
    }
    _ => abort("expected a match")
  }
  match p(adapter_bytes("z")) {
    Err(err) => assert_eq(err.kind, Tag)
    _ => abort("expected an error")
  }
  let q : Parser[PartialView[BytesView], String] = value("ok", take(2))
  match q(adapter_growing(adapter_bytes(""))) {
    Incomplete(needed) => assert_eq(needed, 2)
    _ => abort("expected an incomplete result")
  }
}

///|
test "map_res converts a successful output or reports a custom error" {
  let p : Parser[BytesView, Int32] = map_res(u8(), fn(code) {
    if code >= 0x30 && code <= 0x39 {
      Result::Ok(code - 0x30)
    } else {
      Result::Err("expected a decimal digit")
    }
  })
  match p(adapter_bytes("7x")) {
    Ok(out, rest) => {
      assert_eq(out, 7)
      assert_eq(Input::input_position(rest), 1)
    }
    _ => abort("expected a digit")
  }
  match p(adapter_bytes("ax")) {
    Err(err) => {
      assert_eq(err.kind, Custom("map_res"))
      assert_eq(err.position, 0)
      assert_eq(err.message, "expected a decimal digit")
    }
    _ => abort("expected a custom error")
  }
  match p(adapter_bytes("")) {
    Err(err) => assert_eq(err.kind, Take)
    _ => abort("expected an inner error")
  }
  let q : Parser[PartialView[BytesView], Int32] = map_res(u8(), fn(code) {
    Result::Ok(code)
  })
  match q(adapter_growing(adapter_bytes(""))) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "flat_map chooses the next parser from the first output" {
  // A length byte decides how many units the second stage consumes.
  let p : Parser[BytesView, String] = flat_map(u8(), fn(len) {
    map(take(len), fn(slice) { adapter_decode(slice) })
  })
  match p(b"\x02ab!".exact_view()) {
    Ok(out, rest) => {
      assert_eq(out, "ab")
      assert_eq(Input::input_position(rest), 3)
    }
    _ => abort("expected a match")
  }
  match p(b"\x02a".exact_view()) {
    Err(err) => assert_eq(err.kind, Take)
    _ => abort("expected an inner error")
  }
  let q : Parser[PartialView[BytesView], PartialView[BytesView]] = flat_map(
    u8(),
    fn(_len) { take(4) },
  )
  match q(adapter_growing(b"\x02".exact_view())) {
    Incomplete(needed) => assert_eq(needed, 4)
    _ => abort("expected an incomplete result")
  }
}

///|
test "many_m_n accepts between min and max matches" {
  let p : Parser[BytesView, Array[Int32]] = many_m_n(1, 3, u8())
  match p(adapter_bytes("abcde")) {
    Ok(items, rest) => {
      assert_eq(items.length(), 3)
      assert_eq(Input::input_position(rest), 3)
    }
    _ => abort("expected a match")
  }
  match p(adapter_bytes("ab")) {
    Ok(items, rest) => {
      assert_eq(items.length(), 2)
      assert_eq(Input::input_position(rest), 2)
    }
    _ => abort("expected a match")
  }
  match p(adapter_bytes("")) {
    Err(err) => assert_eq(err.kind, Count)
    _ => abort("expected a count error")
  }
  let optional : Parser[BytesView, Array[Int32]] = many_m_n(0, 2, u8())
  match optional(adapter_bytes("")) {
    Ok(items, rest) => {
      assert_eq(items.length(), 0)
      assert_eq(Input::input_position(rest), 0)
    }
    _ => abort("expected zero matches")
  }
}

///|
test "many_m_n stops on zero-width success and rejects invalid bounds" {
  let p : Parser[BytesView, Array[Unit]] = many_m_n(
    1,
    5,
    tag(adapter_bytes("")),
  )
  match p(adapter_bytes("ab")) {
    Ok(items, rest) => {
      assert_eq(items.length(), 1)
      assert_eq(Input::input_position(rest), 0)
    }
    _ => abort("expected a match")
  }
  let bad : Parser[BytesView, Array[Int32]] = many_m_n(3, 1, u8())
  match bad(adapter_bytes("abc")) {
    Err(err) => {
      assert_eq(err.kind, Count)
      assert_eq(err.message, "invalid repetition bounds")
    }
    _ => abort("expected a bounds error")
  }
}

///|
test "many_m_n propagates incompleteness" {
  let p : Parser[PartialView[BytesView], Array[PartialView[BytesView]]] = many_m_n(
    1,
    3,
    take(2),
  )
  match p(adapter_growing(adapter_bytes("a"))) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}
