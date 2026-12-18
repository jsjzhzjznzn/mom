// Tests for the streaming and edge-case branches of the branching combinators.

///|
fn branch_input(raw : Array[Int32]) -> BytesView {
  let bytes : Array[Byte] = []
  for code in raw {
    bytes.push(code.to_byte())
  }
  Bytes::from_array(bytes).exact_view()
}

///|
fn branch_growing(raw : Array[Int32]) -> PartialView[BytesView] {
  let bytes : Array[Byte] = []
  for code in raw {
    bytes.push(code.to_byte())
  }
  PartialView::new(Bytes::from_array(bytes).exact_view(), true)
}

///|
test "alt does not fall through when the first branch needs more input" {
  // Falling through here would let a wrong branch win once the input arrives,
  // so alt must propagate the request instead.
  let p : Parser[PartialView[BytesView], PartialView[BytesView]] = alt(
    take(3),
    take(1),
  )
  match p(branch_growing([0x01])) {
    Incomplete(needed) => assert_eq(needed, 2)
    _ => abort("expected an incomplete result")
  }
}

///|
test "alt3 accepts the first branch" {
  let p : Parser[BytesView, Unit] = alt3(
    tag(branch_input([0x01])),
    tag(branch_input([0x02])),
    tag(branch_input([0x03])),
  )
  match p(branch_input([0x01, 0x09])) {
    Ok(_, rest) => assert_eq(Input::input_position(rest), 1)
    _ => abort("expected the first branch")
  }
}

///|
test "alt3 accepts the second branch" {
  let p : Parser[BytesView, Unit] = alt3(
    tag(branch_input([0x01])),
    tag(branch_input([0x02])),
    tag(branch_input([0x03])),
  )
  match p(branch_input([0x02, 0x09])) {
    Ok(_, rest) => assert_eq(Input::input_position(rest), 1)
    _ => abort("expected the second branch")
  }
}

///|
test "alt3 propagates incompleteness from either branch" {
  let p : Parser[PartialView[BytesView], PartialView[BytesView]] = alt3(
    take(4),
    take(5),
    take(6),
  )
  match p(branch_growing([])) {
    Incomplete(needed) => assert_eq(needed, 4)
    _ => abort("expected an incomplete result")
  }
  let q : Parser[PartialView[BytesView], PartialView[BytesView]] = alt3(
    fn(_i) { fail(Tag, 0, "nope") },
    take(3),
    take(6),
  )
  match q(branch_growing([])) {
    Incomplete(needed) => assert_eq(needed, 3)
    _ => abort("expected an incomplete result")
  }
}

///|
test "alt_choice stops the search on an incomplete branch" {
  let branches : Array[Parser[PartialView[BytesView], PartialView[BytesView]]] = [
    take(4),
    take(1),
  ]
  let p : Parser[PartialView[BytesView], PartialView[BytesView]] = alt_choice(
    branches,
  )
  match p(branch_growing([])) {
    Incomplete(needed) => assert_eq(needed, 4)
    _ => abort("expected an incomplete result")
  }
}

///|
test "alt_choice with no branches reports a custom error" {
  let branches : Array[Parser[BytesView, Unit]] = []
  let p : Parser[BytesView, Unit] = alt_choice(branches)
  match p(branch_input([0x01])) {
    Err(err) => {
      assert_eq(err.kind, Custom("alt"))
      assert_eq(err.position, 0)
    }
    _ => abort("expected an error")
  }
}

///|
test "verify keeps the inner error when the inner parser fails" {
  let p : Parser[BytesView, BytesView] = verify(take(4), fn(_v) { true })
  match p(branch_input([0x01])) {
    Err(err) => assert_eq(err.kind, Take)
    _ => abort("expected an error")
  }
}

///|
test "verify propagates incompleteness" {
  let p : Parser[PartialView[BytesView], PartialView[BytesView]] = verify(
    take(3),
    fn(_v) { true },
  )
  match p(branch_growing([])) {
    Incomplete(needed) => assert_eq(needed, 3)
    _ => abort("expected an incomplete result")
  }
}

///|
test "map propagates incompleteness" {
  let p : Parser[PartialView[BytesView], Int32] = map(take(3), fn(v) {
    Input::input_len(v)
  })
  match p(branch_growing([])) {
    Incomplete(needed) => assert_eq(needed, 3)
    _ => abort("expected an incomplete result")
  }
}

///|
test "opt propagates incompleteness instead of defaulting to none" {
  // Treating this as `None` would silently skip a construct that has not
  // arrived yet.
  let p : Parser[PartialView[BytesView], PartialView[BytesView]?] = opt(take(3))
  match p(branch_growing([])) {
    Incomplete(needed) => assert_eq(needed, 3)
    _ => abort("expected an incomplete result")
  }
}

///|
test "to_std_result propagates incompleteness" {
  let p : Parser[PartialView[BytesView], Result[PartialView[BytesView], String]] = to_std_result(
    take(3),
  )
  match p(branch_growing([])) {
    Incomplete(needed) => assert_eq(needed, 3)
    _ => abort("expected an incomplete result")
  }
}

///|
test "to_std_result records the inner error text" {
  let p : Parser[BytesView, Result[BytesView, String]] = to_std_result(take(4))
  match p(branch_input([0x01])) {
    Ok(Result::Err(text), rest) => {
      assert_eq(Input::input_position(rest), 0)
      assert_true(text.contains("take"))
    }
    _ => abort("expected an Ok wrapping an Err")
  }
}

///|
test "cond with false leaves the input untouched even on short input" {
  let p : Parser[BytesView, BytesView] = cond(false, take(9), branch_input([]))
  match p(branch_input([0x01])) {
    Ok(value, rest) => {
      assert_eq(Input::input_len(value), 0)
      assert_eq(Input::input_position(rest), 0)
    }
    _ => abort("expected the default value")
  }
}
