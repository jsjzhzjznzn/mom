// Tests for the streaming and edge-case branches of the repetition combinators.
//
// The repetition loops have three exits each: a recoverable failure, a zero-width
// success (which would otherwise loop forever) and an `Incomplete` request. The
// ordinary tests cover the first two; these cover the third, plus the
// incomplete propagation of every repetition entry point.

///|
fn growing(raw : Array[Int32]) -> PartialView[BytesView] {
  let bytes : Array[Byte] = []
  for code in raw {
    bytes.push(code.to_byte())
  }
  PartialView::new(Bytes::from_array(bytes).exact_view(), true)
}

///|
test "many0 stops when the run reaches the end of a growing buffer" {
  // `take_while` returns Incomplete when its run reaches the buffer end on a
  // partial input, so many0 must propagate that request.
  let p : Parser[PartialView[BytesView], Array[PartialView[BytesView]]] = many0(
    take_while1(fn(code) { code >= 0x61 && code <= 0x7a }, "letters"),
  )
  match p(growing([0x61, 0x62, 0x63])) {
    Incomplete(needed) => assert_true(needed > 0)
    _ => abort("expected an incomplete result")
  }
}

///|
test "many1 propagates incompleteness from the first application" {
  let p : Parser[PartialView[BytesView], Array[PartialView[BytesView]]] = many1(
    take_while1(fn(code) { code >= 0x61 && code <= 0x7a }, "letters"),
  )
  match p(growing([])) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "count propagates incompleteness" {
  let p : Parser[PartialView[BytesView], Array[PartialView[BytesView]]] = count(
    2,
    take(1),
  )
  match p(growing([])) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "count propagates Incomplete(0) as an unknown amount still needed" {
  // A zero `needed` means "unknown", not "nothing missing": count must not
  // mistake it for a completed repetition.
  let p : Parser[PartialView[BytesView], Array[Int32]] = count(3, fn(input) {
    if Input::input_len(input) > 0 {
      Incomplete(0)
    } else {
      Ok(1, input)
    }
  })
  match p(growing([0x61])) {
    Incomplete(needed) => assert_eq(needed, 0)
    _ => abort("expected an incomplete result")
  }
}

///|
test "many1 stops on a zero-width inner parser" {
  // `take(0)` always succeeds without consuming; the loop must stop after the
  // first application instead of spinning.
  let p : Parser[PartialView[BytesView], Array[PartialView[BytesView]]] = many1(
    take(0),
  )
  match p(growing([0x61])) {
    Ok(items, rest) => {
      assert_eq(items.length(), 1)
      assert_eq(Input::input_len(rest), 1)
    }
    _ => abort("expected a match")
  }
}

///|
test "separated_list0 stops on a zero-width element" {
  let separator : Parser[PartialView[BytesView], PartialView[BytesView]] = take(
    0,
  )
  let element : Parser[PartialView[BytesView], PartialView[BytesView]] = take(0)
  let p : Parser[PartialView[BytesView], Array[PartialView[BytesView]]] = separated_list0(
    separator, element,
  )
  match p(growing([0x61])) {
    Ok(items, rest) => {
      assert_eq(items.length(), 1)
      assert_eq(Input::input_len(rest), 1)
    }
    _ => abort("expected a match")
  }
}

///|
test "separated_list0 propagates incompleteness from its first element" {
  let separator : Parser[PartialView[BytesView], PartialView[BytesView]] = take(
    0,
  )
  let element : Parser[PartialView[BytesView], PartialView[BytesView]] = take(1)
  let p : Parser[PartialView[BytesView], Array[PartialView[BytesView]]] = separated_list0(
    separator, element,
  )
  match p(growing([])) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "separated_list1 propagates incompleteness" {
  let separator : Parser[PartialView[BytesView], PartialView[BytesView]] = take(
    0,
  )
  let element : Parser[PartialView[BytesView], PartialView[BytesView]] = take(1)
  let p : Parser[PartialView[BytesView], Array[PartialView[BytesView]]] = separated_list1(
    separator, element,
  )
  match p(growing([])) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "fold_many0 propagates incompleteness" {
  let p : Parser[PartialView[BytesView], Int32] = fold_many0(take(1), 0, fn(
    acc,
    _v,
  ) {
    acc + 1
  })
  match p(growing([])) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "fold_many1 propagates incompleteness from the first match" {
  let p : Parser[PartialView[BytesView], Int32] = fold_many1(take(1), 0, fn(
    acc,
    _v,
  ) {
    acc + 1
  })
  match p(growing([])) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "repetition over a streaming buffer eventually completes" {
  // Feed one byte at a time until the parser has consumed its three matches.
  let p : Parser[PartialView[BytesView], Array[Unit]] = many0(
    tag(PartialView::new(b"\x01".exact_view(), false)),
  )
  let stream : StreamParser[BytesView, Array[Unit]] = StreamParser::new(
    p,
    b"".exact_view(),
  )
  let mut fed = 0
  let mut done = false
  while !done && fed < 5 {
    match stream.feed(Some(b"\x01".exact_view())) {
      Done(_) => done = true
      Need(_) => fed = fed + 1
      Failed(err) => abort(Show::to_string(err))
    }
  }
  // The parser only settles once the stream is declared complete, because
  // `many0` keeps looking for another match while input is still partial.
  match stream.feed(None, complete=true) {
    Done(items) => assert_eq(items.length(), 5)
    Need(_) => abort("expected the parse to finish")
    Failed(err) => abort(Show::to_string(err))
  }
}

///|
test "many1 propagates incompleteness from a later iteration" {
  // The first match succeeds, then the buffer runs dry mid-repetition.
  let p : Parser[PartialView[BytesView], Array[PartialView[BytesView]]] = many1(
    take(1),
  )
  match p(growing([0x01])) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "separated_list0 propagates incompleteness from the separator" {
  // The element matched, then the separator itself needs more input.
  let separator : Parser[PartialView[BytesView], PartialView[BytesView]] = take(
    2,
  )
  let element : Parser[PartialView[BytesView], PartialView[BytesView]] = take(1)
  let p : Parser[PartialView[BytesView], Array[PartialView[BytesView]]] = separated_list0(
    separator, element,
  )
  match p(growing([0x01])) {
    Incomplete(needed) => assert_eq(needed, 2)
    _ => abort("expected an incomplete result")
  }
}

///|
test "separated_list0 propagates incompleteness from a later element" {
  // One element and one separator fit; the next element then runs dry.
  let separator : Parser[PartialView[BytesView], PartialView[BytesView]] = take(
    1,
  )
  let element : Parser[PartialView[BytesView], PartialView[BytesView]] = take(1)
  let p : Parser[PartialView[BytesView], Array[PartialView[BytesView]]] = separated_list0(
    separator, element,
  )
  match p(growing([0x01, 0x02])) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "separated_list1 stops on a zero-width element after the first" {
  // The first element is zero-width, so the loop must stop rather than spin.
  let separator : Parser[PartialView[BytesView], PartialView[BytesView]] = take(
    0,
  )
  let element : Parser[PartialView[BytesView], PartialView[BytesView]] = take(0)
  let p : Parser[PartialView[BytesView], Array[PartialView[BytesView]]] = separated_list1(
    separator, element,
  )
  match p(growing([0x01])) {
    Ok(items, _rest) => assert_eq(items.length(), 1)
    _ => abort("expected a match")
  }
}

///|
test "separated_list1 stops when a later separator fails" {
  // A non-matching separator ends the list rather than failing the whole parse.
  let separator : Parser[PartialView[BytesView], Unit] = tag(
    PartialView::new(b",".exact_view(), false),
  )
  let element : Parser[PartialView[BytesView], PartialView[BytesView]] = take(1)
  let p : Parser[PartialView[BytesView], Array[PartialView[BytesView]]] = separated_list1(
    separator, element,
  )
  match p(growing([0x41, 0x42])) {
    Ok(items, rest) => {
      assert_eq(items.length(), 1)
      assert_eq(Input::input_len(rest), 1)
    }
    _ => abort("expected a match")
  }
}

///|
test "fold_many0 propagates incompleteness from a later iteration" {
  let p : Parser[PartialView[BytesView], Int32] = fold_many0(take(2), 0, fn(
    acc,
    _v,
  ) {
    acc + 1
  })
  match p(growing([0x01, 0x02])) {
    Incomplete(needed) => assert_eq(needed, 2)
    _ => abort("expected an incomplete result")
  }
}

///|
test "fold_many1 propagates incompleteness from a later iteration" {
  let p : Parser[PartialView[BytesView], Int32] = fold_many1(take(2), 0, fn(
    acc,
    _v,
  ) {
    acc + 1
  })
  match p(growing([0x01, 0x02])) {
    Incomplete(needed) => assert_eq(needed, 2)
    _ => abort("expected an incomplete result")
  }
}
