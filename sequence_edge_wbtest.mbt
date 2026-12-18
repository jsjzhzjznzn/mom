// Tests for the failure and streaming propagation branches of the sequencing
// combinators.
//
// Each stage of a sequence can fail, and either stage can ask for more input.
// These cases pin down that failures are attributed to the failing stage and
// that `Incomplete` is never swallowed.

///|
fn seq_input(raw : Array[Int32]) -> BytesView {
  let bytes : Array[Byte] = []
  for code in raw {
    bytes.push(code.to_byte())
  }
  Bytes::from_array(bytes).exact_view()
}

///|
fn seq_growing(raw : Array[Int32]) -> PartialView[BytesView] {
  let bytes : Array[Byte] = []
  for code in raw {
    bytes.push(code.to_byte())
  }
  PartialView::new(Bytes::from_array(bytes).exact_view(), true)
}

///|
test "pair propagates incomplete from the first parser" {
  let p : Parser[
    PartialView[BytesView],
    (PartialView[BytesView], PartialView[BytesView]),
  ] = pair(take(3), take(1))
  match p(seq_growing([])) {
    Incomplete(needed) => assert_eq(needed, 3)
    _ => abort("expected an incomplete result")
  }
}

///|
test "pair propagates incomplete from the second parser" {
  let p : Parser[
    PartialView[BytesView],
    (PartialView[BytesView], PartialView[BytesView]),
  ] = pair(take(1), take(3))
  match p(seq_growing([0x01])) {
    Incomplete(needed) => assert_eq(needed, 3)
    _ => abort("expected an incomplete result")
  }
}

///|
test "tuple3 attributes failure to the failing stage" {
  let p : Parser[BytesView, (Unit, Unit, Unit)] = tuple3(
    tag(seq_input([0x01])),
    tag(seq_input([0x02])),
    tag(seq_input([0xff])),
  )
  match p(seq_input([0x01, 0x02, 0x03])) {
    Err(err) => {
      assert_eq(err.kind, Tag)
      assert_eq(err.position, 2)
    }
    _ => abort("expected an error")
  }
}

///|
test "tuple3 reports a failure in the first stage" {
  let p : Parser[BytesView, (Unit, Unit, Unit)] = tuple3(
    tag(seq_input([0xff])),
    tag(seq_input([0x02])),
    tag(seq_input([0x03])),
  )
  match p(seq_input([0x01, 0x02, 0x03])) {
    Err(err) => {
      assert_eq(err.kind, Tag)
      assert_eq(err.position, 0)
    }
    _ => abort("expected an error")
  }
}

///|
test "tuple3 reports a failure in the second stage" {
  let p : Parser[BytesView, (Unit, Unit, Unit)] = tuple3(
    tag(seq_input([0x01])),
    tag(seq_input([0xff])),
    tag(seq_input([0x03])),
  )
  match p(seq_input([0x01, 0x02, 0x03])) {
    Err(err) => {
      assert_eq(err.kind, Tag)
      assert_eq(err.position, 1)
    }
    _ => abort("expected an error")
  }
}

///|
test "tuple3 propagates incompleteness" {
  let p : Parser[
    PartialView[BytesView],
    (PartialView[BytesView], PartialView[BytesView], PartialView[BytesView]),
  ] = tuple3(take(1), take(5), take(1))
  match p(seq_growing([0x01])) {
    Incomplete(needed) => assert_eq(needed, 5)
    _ => abort("expected an incomplete result")
  }
}

///|
test "tuple4 attributes failure to the last stage" {
  let p : Parser[BytesView, (Unit, Unit, Unit, Unit)] = tuple4(
    tag(seq_input([0x01])),
    tag(seq_input([0x02])),
    tag(seq_input([0x03])),
    tag(seq_input([0xff])),
  )
  match p(seq_input([0x01, 0x02, 0x03, 0x04])) {
    Err(err) => {
      assert_eq(err.kind, Tag)
      assert_eq(err.position, 3)
    }
    _ => abort("expected an error")
  }
}

///|
test "tuple4 reports failures in every earlier stage" {
  let bytes = seq_input([0x01, 0x02, 0x03, 0x04])
  // Fail at stage 1, 2 and 3 in turn by giving the wrong literal.
  match
    tuple4(
      tag(seq_input([0xff])),
      tag(seq_input([0x02])),
      tag(seq_input([0x03])),
      tag(seq_input([0x04])),
    )(bytes) {
    Err(err) => assert_eq(err.position, 0)
    _ => abort("expected stage 1 to fail")
  }
  match
    tuple4(
      tag(seq_input([0x01])),
      tag(seq_input([0xff])),
      tag(seq_input([0x03])),
      tag(seq_input([0x04])),
    )(bytes) {
    Err(err) => assert_eq(err.position, 1)
    _ => abort("expected stage 2 to fail")
  }
  match
    tuple4(
      tag(seq_input([0x01])),
      tag(seq_input([0x02])),
      tag(seq_input([0xff])),
      tag(seq_input([0x04])),
    )(bytes) {
    Err(err) => assert_eq(err.position, 2)
    _ => abort("expected stage 3 to fail")
  }
}

///|
test "tuple4 propagates incompleteness" {
  let p : Parser[
    PartialView[BytesView],
    (
      PartialView[BytesView],
      PartialView[BytesView],
      PartialView[BytesView],
      PartialView[BytesView],
    ),
  ] = tuple4(take(1), take(1), take(9), take(1))
  match p(seq_growing([0x01, 0x02])) {
    Incomplete(needed) => assert_eq(needed, 9)
    _ => abort("expected an incomplete result")
  }
}

///|
test "delimited reports an inner failure" {
  let p : Parser[BytesView, Unit] = delimited(
    tag(seq_input([0x28])),
    tag(seq_input([0xff])),
    tag(seq_input([0x29])),
  )
  match p(seq_input([0x28, 0x01, 0x29])) {
    Err(err) => {
      assert_eq(err.kind, Tag)
      assert_eq(err.position, 1)
    }
    _ => abort("expected an error")
  }
}

///|
test "delimited reports an opening failure" {
  let p : Parser[BytesView, BytesView] = delimited(
    tag(seq_input([0xff])),
    take(1),
    tag(seq_input([0x29])),
  )
  match p(seq_input([0x28, 0x01, 0x29])) {
    Err(err) => assert_eq(err.position, 0)
    _ => abort("expected an error")
  }
}

///|
test "delimited propagates incompleteness from the closing parser" {
  let p : Parser[PartialView[BytesView], PartialView[BytesView]] = delimited(
    take(1),
    take(1),
    take(4),
  )
  match p(seq_growing([0x01, 0x02])) {
    Incomplete(needed) => assert_eq(needed, 4)
    _ => abort("expected an incomplete result")
  }
}

///|
test "preceded reports failures in both stages" {
  let p : Parser[BytesView, Unit] = preceded(
    tag(seq_input([0x01])),
    tag(seq_input([0xff])),
  )
  match p(seq_input([0x01, 0x02])) {
    Err(err) => assert_eq(err.position, 1)
    _ => abort("expected an error")
  }
  let q : Parser[BytesView, Unit] = preceded(
    tag(seq_input([0xff])),
    tag(seq_input([0x02])),
  )
  match q(seq_input([0x01, 0x02])) {
    Err(err) => assert_eq(err.position, 0)
    _ => abort("expected an error")
  }
}

///|
test "preceded propagates incompleteness" {
  let p : Parser[PartialView[BytesView], PartialView[BytesView]] = preceded(
    take(1),
    take(7),
  )
  match p(seq_growing([0x01])) {
    Incomplete(needed) => assert_eq(needed, 7)
    _ => abort("expected an incomplete result")
  }
}

///|
test "terminated reports failures in both stages" {
  let p : Parser[BytesView, Unit] = terminated(
    tag(seq_input([0x01])),
    tag(seq_input([0xff])),
  )
  match p(seq_input([0x01, 0x02])) {
    Err(err) => assert_eq(err.position, 1)
    _ => abort("expected an error")
  }
  let q : Parser[BytesView, Unit] = terminated(
    tag(seq_input([0xff])),
    tag(seq_input([0x02])),
  )
  match q(seq_input([0x01, 0x02])) {
    Err(err) => assert_eq(err.position, 0)
    _ => abort("expected an error")
  }
}

///|
test "terminated propagates incompleteness" {
  let p : Parser[PartialView[BytesView], PartialView[BytesView]] = terminated(
    take(1),
    take(6),
  )
  match p(seq_growing([0x01])) {
    Incomplete(needed) => assert_eq(needed, 6)
    _ => abort("expected an incomplete result")
  }
}

///|
test "tuple3 propagates incompleteness from each stage" {
  // Stage 1, 2 and 3 run dry in turn.
  let first : Parser[
    PartialView[BytesView],
    (PartialView[BytesView], PartialView[BytesView], PartialView[BytesView]),
  ] = tuple3(take(9), take(1), take(1))
  match first(seq_growing([])) {
    Incomplete(needed) => assert_eq(needed, 9)
    _ => abort("expected stage 1 to be incomplete")
  }
  let second : Parser[
    PartialView[BytesView],
    (PartialView[BytesView], PartialView[BytesView], PartialView[BytesView]),
  ] = tuple3(take(1), take(9), take(1))
  match second(seq_growing([0x01])) {
    Incomplete(needed) => assert_eq(needed, 9)
    _ => abort("expected stage 2 to be incomplete")
  }
  let third : Parser[
    PartialView[BytesView],
    (PartialView[BytesView], PartialView[BytesView], PartialView[BytesView]),
  ] = tuple3(take(1), take(1), take(9))
  match third(seq_growing([0x01, 0x02])) {
    Incomplete(needed) => assert_eq(needed, 9)
    _ => abort("expected stage 3 to be incomplete")
  }
}

///|
test "tuple4 propagates incompleteness from each stage" {
  let stage1 : Parser[
    PartialView[BytesView],
    (
      PartialView[BytesView],
      PartialView[BytesView],
      PartialView[BytesView],
      PartialView[BytesView],
    ),
  ] = tuple4(take(9), take(1), take(1), take(1))
  match stage1(seq_growing([])) {
    Incomplete(needed) => assert_eq(needed, 9)
    _ => abort("expected stage 1 to be incomplete")
  }
  let stage2 : Parser[
    PartialView[BytesView],
    (
      PartialView[BytesView],
      PartialView[BytesView],
      PartialView[BytesView],
      PartialView[BytesView],
    ),
  ] = tuple4(take(1), take(9), take(1), take(1))
  match stage2(seq_growing([0x01])) {
    Incomplete(needed) => assert_eq(needed, 9)
    _ => abort("expected stage 2 to be incomplete")
  }
  let stage3 : Parser[
    PartialView[BytesView],
    (
      PartialView[BytesView],
      PartialView[BytesView],
      PartialView[BytesView],
      PartialView[BytesView],
    ),
  ] = tuple4(take(1), take(1), take(9), take(1))
  match stage3(seq_growing([0x01, 0x02])) {
    Incomplete(needed) => assert_eq(needed, 9)
    _ => abort("expected stage 3 to be incomplete")
  }
  let stage4 : Parser[
    PartialView[BytesView],
    (
      PartialView[BytesView],
      PartialView[BytesView],
      PartialView[BytesView],
      PartialView[BytesView],
    ),
  ] = tuple4(take(1), take(1), take(1), take(9))
  match stage4(seq_growing([0x01, 0x02, 0x03])) {
    Incomplete(needed) => assert_eq(needed, 9)
    _ => abort("expected stage 4 to be incomplete")
  }
}

///|
test "delimited propagates incompleteness from the inner parser" {
  let p : Parser[PartialView[BytesView], PartialView[BytesView]] = delimited(
    take(1),
    take(9),
    take(1),
  )
  match p(seq_growing([0x01])) {
    Incomplete(needed) => assert_eq(needed, 9)
    _ => abort("expected an incomplete result")
  }
}
