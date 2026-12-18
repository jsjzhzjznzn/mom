// Tests for the repetition combinators in repeat.mbt.

///|
fn repeat_bytes(literal : String) -> BytesView {
  let raw : Array[Byte] = []
  for ch in literal.to_array() {
    raw.push(ch.to_int().to_byte())
  }
  Bytes::from_array(raw).exact_view()
}

///|
test "many0 collects every match" {
  let input = repeat_bytes("aaab")
  let p : Parser[BytesView, Array[Unit]] = many0(tag(repeat_bytes("a")))
  match p(input) {
    Ok(items, rest) => {
      assert_eq(items.length(), 3)
      assert_eq(Input::input_position(rest), 3)
    }
    _ => abort("expected a match")
  }
}

///|
test "many0 accepts zero matches" {
  let input = repeat_bytes("bbb")
  let p : Parser[BytesView, Array[Unit]] = many0(tag(repeat_bytes("a")))
  match p(input) {
    Ok(items, rest) => {
      assert_eq(items.length(), 0)
      assert_eq(Input::input_position(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "many0 stops on a zero-width parser instead of looping" {
  let input = repeat_bytes("abc")
  // `take(0)` succeeds without consuming: many0 must not spin forever.
  let p : Parser[BytesView, Array[BytesView]] = many0(take(0))
  match p(input) {
    Ok(items, rest) => {
      assert_eq(items.length(), 0)
      assert_eq(Input::input_len(rest), 3)
    }
    Incomplete(_) => abort("unexpected incomplete")
    Err(_) => abort("unexpected failure")
  }
}

///|
test "many1 requires at least one match" {
  let input = repeat_bytes("aa")
  let p : Parser[BytesView, Array[Unit]] = many1(tag(repeat_bytes("a")))
  match p(input) {
    Ok(items, rest) => {
      assert_eq(items.length(), 2)
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "many1 fails on zero matches" {
  let input = repeat_bytes("bbb")
  let p : Parser[BytesView, Array[Unit]] = many1(tag(repeat_bytes("a")))
  match p(input) {
    Err(err) => assert_eq(err.kind, Tag)
    _ => abort("expected an error")
  }
}

///|
test "count matches exactly n times" {
  let input = repeat_bytes("aaab")
  let p : Parser[BytesView, Array[Unit]] = count(3, tag(repeat_bytes("a")))
  match p(input) {
    Ok(items, rest) => {
      assert_eq(items.length(), 3)
      assert_eq(Input::input_position(rest), 3)
    }
    _ => abort("expected a match")
  }
}

///|
test "count fails when there are too few matches" {
  let input = repeat_bytes("aab")
  let p : Parser[BytesView, Array[Unit]] = count(3, tag(repeat_bytes("a")))
  match p(input) {
    Err(err) => assert_eq(err.kind, Tag)
    _ => abort("expected an error")
  }
}

///|
test "count with zero is a no-op" {
  let input = repeat_bytes("abc")
  let p : Parser[BytesView, Array[Unit]] = count(0, tag(repeat_bytes("a")))
  match p(input) {
    Ok(items, rest) => {
      assert_eq(items.length(), 0)
      assert_eq(Input::input_position(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "separated_list0 parses separated elements" {
  let input = repeat_bytes("1,2,3")
  let comma : Parser[BytesView, Unit] = tag(repeat_bytes(","))
  let digit : Parser[BytesView, BytesView] = take(1)
  let p : Parser[BytesView, Array[BytesView]] = separated_list0(comma, digit)
  match p(input) {
    Ok(items, rest) => {
      assert_eq(items.length(), 3)
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "separated_list0 accepts an empty list" {
  let input = repeat_bytes("x")
  let comma : Parser[BytesView, Unit] = tag(repeat_bytes(","))
  let digit : Parser[BytesView, Int32] = satisfy(
    fn(code) { code >= 0x30 && code <= 0x39 },
    "digit",
  )
  let p : Parser[BytesView, Array[Int32]] = separated_list0(comma, digit)
  match p(input) {
    Ok(items, rest) => {
      assert_eq(items.length(), 0)
      assert_eq(Input::input_position(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "separated_list0 keeps the trailing separator unconsumed" {
  // "1,2," -> two elements, the final comma stays in the remaining input.
  let input = repeat_bytes("1,2,")
  let comma : Parser[BytesView, Unit] = tag(repeat_bytes(","))
  let digit : Parser[BytesView, BytesView] = take(1)
  let p : Parser[BytesView, Array[BytesView]] = separated_list0(comma, digit)
  match p(input) {
    Ok(items, rest) => {
      assert_eq(items.length(), 2)
      assert_eq(Input::input_position(rest), 3)
      assert_eq(Input::input_at(rest, 0), 0x2c)
    }
    _ => abort("expected a match")
  }
}

///|
test "separated_list1 requires one element" {
  let input = repeat_bytes("1,2")
  let comma : Parser[BytesView, Unit] = tag(repeat_bytes(","))
  let digit : Parser[BytesView, BytesView] = take(1)
  let p : Parser[BytesView, Array[BytesView]] = separated_list1(comma, digit)
  match p(input) {
    Ok(items, rest) => {
      assert_eq(items.length(), 2)
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "separated_list1 fails on an empty list" {
  let input = repeat_bytes("x")
  let comma : Parser[BytesView, Unit] = tag(repeat_bytes(","))
  let digit : Parser[BytesView, Int32] = satisfy(
    fn(code) { code >= 0x30 && code <= 0x39 },
    "digit",
  )
  let p : Parser[BytesView, Array[Int32]] = separated_list1(comma, digit)
  match p(input) {
    Err(err) => assert_eq(err.kind, SeparatedList)
    _ => abort("expected an error")
  }
}

///|
test "fold_many0 accumulates values" {
  let input = repeat_bytes("aaab")
  let p : Parser[BytesView, Int32] = fold_many0(tag(repeat_bytes("a")), 0, fn(
    acc,
    _value,
  ) {
    acc + 1
  })
  match p(input) {
    Ok(total, rest) => {
      assert_eq(total, 3)
      assert_eq(Input::input_position(rest), 3)
    }
    _ => abort("expected a match")
  }
}

///|
test "fold_many0 returns the init value when nothing matches" {
  let input = repeat_bytes("bbb")
  let p : Parser[BytesView, String] = fold_many0(tag(repeat_bytes("a")), "", fn(
    acc,
    _value,
  ) {
    acc + "a"
  })
  match p(input) {
    Ok(total, rest) => {
      assert_eq(total, "")
      assert_eq(Input::input_position(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "fold_many1 requires one match" {
  let input = repeat_bytes("aa")
  let p : Parser[BytesView, Int32] = fold_many1(tag(repeat_bytes("a")), 0, fn(
    acc,
    _value,
  ) {
    acc + 1
  })
  match p(input) {
    Ok(total, rest) => {
      assert_eq(total, 2)
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "fold_many1 fails when nothing matches" {
  let input = repeat_bytes("bbb")
  let p : Parser[BytesView, Int32] = fold_many1(tag(repeat_bytes("a")), 0, fn(
    acc,
    _value,
  ) {
    acc + 1
  })
  match p(input) {
    Err(err) => assert_eq(err.kind, Many1)
    _ => abort("expected an error")
  }
}

///|
test "repetition works over text input" {
  let input = "ababab"
  let p : Parser[StringView, Array[Unit]] = many0(tag("ab"))
  match p(input) {
    Ok(items, rest) => {
      assert_eq(items.length(), 3)
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a match")
  }
}
