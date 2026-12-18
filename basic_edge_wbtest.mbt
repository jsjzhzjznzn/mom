// Tests for the streaming and failure branches of the atomic combinators.
//
// Each recogniser has a non-partial failure path and a partial `Incomplete`
// path; the ordinary tests cover the success paths and most failures, and this
// file pins down the remaining edges.

///|
fn raw_view(codes : Array[Int32]) -> BytesView {
  let bytes : Array[Byte] = []
  for code in codes {
    bytes.push(code.to_byte())
  }
  Bytes::from_array(bytes).exact_view()
}

///|
fn growing_view(codes : Array[Int32]) -> PartialView[BytesView] {
  PartialView::new(raw_view(codes), true)
}

///|
test "tag_value asks for more input on a growing buffer" {
  match
    tag_value(PartialView::new(raw_view([0x61, 0x62, 0x63]), false))(
      growing_view([0x61]),
    ) {
    Incomplete(needed) => assert_eq(needed, 2)
    _ => abort("expected an incomplete result")
  }
}

///|
test "tag_value reports a short non-partial buffer" {
  match tag_value(raw_view([0x61, 0x62, 0x63]))(raw_view([0x61])) {
    Err(err) => {
      assert_eq(err.kind, Tag)
      assert_eq(err.position, 0)
    }
    _ => abort("expected an error")
  }
}

///|
test "tag_value reports a literal mismatch" {
  match tag_value(raw_view([0x61, 0x62]))(raw_view([0x61, 0x63])) {
    Err(err) => {
      assert_eq(err.kind, Tag)
      assert_true(err.message.contains("mismatch"))
    }
    _ => abort("expected an error")
  }
}

///|
test "tag asks for more input on a growing buffer" {
  match
    tag(PartialView::new(raw_view([0x61, 0x62, 0x63]), false))(
      growing_view([0x61]),
    ) {
    Incomplete(needed) => assert_eq(needed, 2)
    _ => abort("expected an incomplete result")
  }
}

///|
test "take asks for more input on a growing buffer" {
  match take(4)(growing_view([0x61])) {
    Incomplete(needed) => assert_eq(needed, 3)
    _ => abort("expected an incomplete result")
  }
}

///|
test "any_unit asks for one unit on an empty growing buffer" {
  match any_unit()(growing_view([])) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "satisfy asks for more input before testing the predicate" {
  let p : Parser[PartialView[BytesView], Int32] = satisfy(
    fn(_c) { true },
    "any",
  )
  match p(growing_view([])) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "one_of asks for more input on an empty growing buffer" {
  let p : Parser[PartialView[BytesView], Int32] = one_of([0x61, 0x62], "a or b")
  match p(growing_view([])) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "take_while1 asks for more input when the run fills the buffer" {
  let p : Parser[PartialView[BytesView], PartialView[BytesView]] = take_while1(
    fn(code) { code >= 0x61 && code <= 0x7a },
    "letters",
  )
  match p(growing_view([0x61, 0x62])) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "take_while asks for more input when the run fills the buffer" {
  let p : Parser[PartialView[BytesView], PartialView[BytesView]] = take_while(fn(
    code,
  ) {
    code >= 0x61 && code <= 0x7a
  })
  match p(growing_view([0x61])) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "take_until asks for more input when the literal is not yet present" {
  let p : Parser[PartialView[BytesView], PartialView[BytesView]] = take_until(
    PartialView::new(raw_view([0x3b]), false),
  )
  match p(growing_view([0x61, 0x62])) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "take_until reports a missing literal on non-partial input" {
  match take_until(raw_view([0x3b]))(raw_view([0x61, 0x62])) {
    Err(err) => {
      assert_eq(err.kind, TakeWhile)
      assert_true(err.message.contains("not found"))
    }
    _ => abort("expected an error")
  }
}

///|
test "take_until accepts an empty needle without consuming" {
  // An empty literal is trivially found at offset 0.
  match take_until(raw_view([]))(raw_view([0x61])) {
    Ok(before, rest) => {
      assert_eq(Input::input_len(before), 0)
      assert_eq(Input::input_position(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "ignore propagates errors and incompleteness" {
  let p : Parser[PartialView[BytesView], Unit] = ignore(take(3))
  match p(growing_view([])) {
    Incomplete(needed) => assert_eq(needed, 3)
    _ => abort("expected an incomplete result")
  }
  let q : Parser[BytesView, Unit] = ignore(take(3))
  match q(raw_view([0x61])) {
    Err(err) => assert_eq(err.kind, Take)
    _ => abort("expected an error")
  }
}

///|
test "alt style choice over tagged literals keeps positions right" {
  // A short non-partial input for `tag_value` must not be mistaken for a
  // mismatch: the message distinguishes the two cases.
  match tag_value(raw_view([0x61, 0x62, 0x63]))(raw_view([])) {
    Err(err) => assert_true(err.message.contains("not enough input"))
    _ => abort("expected an error")
  }
}

///|
test "satisfy reports its description on empty non-partial input" {
  let p : Parser[BytesView, Int32] = satisfy(
    fn(_c) { true },
    "expected anything",
  )
  match p(raw_view([])) {
    Err(err) => {
      assert_eq(err.kind, Satisfy)
      assert_true(err.message.contains("expected anything"))
    }
    _ => abort("expected an error")
  }
}

///|
test "one_of reports its description on empty non-partial input" {
  let p : Parser[BytesView, Int32] = one_of([0x61], "a only")
  match p(raw_view([])) {
    Err(err) => {
      assert_eq(err.kind, OneOf)
      assert_true(err.message.contains("a only"))
    }
    _ => abort("expected an error")
  }
}

///|
test "StringView buffers concatenate" {
  let first = "ab".exact_view()
  let second = "cd".exact_view()
  let combined = Input::input_concat(first, second)
  assert_eq(Input::input_len(combined), 4)
  assert_eq(combined.to_owned(), "abcd")
}
