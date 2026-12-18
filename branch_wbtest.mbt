// Tests for the branching and transformation combinators in branch.mbt.

///|
fn branch_bytes(literal : String) -> BytesView {
  let raw : Array[Byte] = []
  for ch in literal.to_array() {
    raw.push(ch.to_int().to_byte())
  }
  Bytes::from_array(raw).exact_view()
}

///|
test "alt picks the first matching branch" {
  let input = branch_bytes("cat")
  let p : Parser[BytesView, Unit] = alt(
    tag(branch_bytes("dog")),
    tag(branch_bytes("cat")),
  )
  match p(input) {
    Ok(_, rest) => assert_eq(Input::input_position(rest), 3)
    _ => abort("expected a match")
  }
}

///|
test "alt falls through to the second branch" {
  let input = branch_bytes("dog")
  let p : Parser[BytesView, Unit] = alt(
    tag(branch_bytes("dog")),
    tag(branch_bytes("cat")),
  )
  match p(input) {
    Ok(_, rest) => assert_eq(Input::input_position(rest), 3)
    _ => abort("expected a match")
  }
}

///|
test "alt backtracks to the original input" {
  // The first branch consumes "ab" then fails; the second branch must still
  // see the full input rather than the partially consumed remainder.
  let input = branch_bytes("ax")
  let failing : Parser[BytesView, (Unit, Unit)] = pair(
    tag(branch_bytes("a")),
    tag(branch_bytes("b")),
  )
  let fallback : Parser[BytesView, (Unit, Unit)] = pair(
    tag(branch_bytes("a")),
    tag(branch_bytes("x")),
  )
  let p : Parser[BytesView, (Unit, Unit)] = alt(failing, fallback)
  match p(input) {
    Ok(_, rest) => assert_eq(Input::input_position(rest), 2)
    _ => abort("expected the fallback branch to match")
  }
}

///|
test "alt fails when no branch matches" {
  let input = branch_bytes("zzz")
  let p : Parser[BytesView, Unit] = alt(
    tag(branch_bytes("a")),
    tag(branch_bytes("b")),
  )
  match p(input) {
    Err(err) => assert_eq(err.kind, Tag)
    _ => abort("expected an error")
  }
}

///|
test "alt3 tries three branches in order" {
  let input = branch_bytes("gamma")
  let p : Parser[BytesView, Unit] = alt3(
    tag(branch_bytes("alpha")),
    tag(branch_bytes("beta")),
    tag(branch_bytes("gamma")),
  )
  match p(input) {
    Ok(_, rest) => assert_eq(Input::input_position(rest), 5)
    _ => abort("expected a match")
  }
}

///|
test "alt_choice walks a branch array" {
  let input = branch_bytes("two")
  let branches : Array[Parser[BytesView, Unit]] = [
    tag(branch_bytes("one")),
    tag(branch_bytes("two")),
    tag(branch_bytes("three")),
  ]
  let p : Parser[BytesView, Unit] = alt_choice(branches)
  match p(input) {
    Ok(_, rest) => assert_eq(Input::input_position(rest), 3)
    _ => abort("expected a match")
  }
}

///|
test "alt_choice reports the last branch error" {
  let input = branch_bytes("zzz")
  let branches : Array[Parser[BytesView, Unit]] = [
    tag(branch_bytes("one")),
    tag(branch_bytes("two")),
  ]
  let p : Parser[BytesView, Unit] = alt_choice(branches)
  match p(input) {
    Err(err) => assert_eq(err.kind, Tag)
    _ => abort("expected an error")
  }
}

///|
test "map transforms a successful value" {
  let input = branch_bytes("abc")
  let len : Parser[BytesView, Int32] = map(take(3), fn(slice) { slice.length() })
  match len(input) {
    Ok(value, rest) => {
      assert_eq(value, 3)
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "map can change the output type" {
  let input = branch_bytes("abc")
  let doubled : Parser[BytesView, String] = map(take(3), fn(_slice) {
    "ignored"
  })
  match doubled(input) {
    Ok(value, _) => assert_eq(value, "ignored")
    _ => abort("expected a match")
  }
}

///|
test "map propagates inner failures" {
  let input = branch_bytes("ab")
  let p : Parser[BytesView, Int32] = map(take(3), fn(slice) { slice.length() })
  match p(input) {
    Err(err) => assert_eq(err.kind, Take)
    _ => abort("expected an error")
  }
}

///|
test "verify rejects an output that fails the predicate" {
  let input = branch_bytes("42")
  let is_even : Parser[BytesView, BytesView] = verify(take(2), fn(_v) { false })
  match is_even(input) {
    Err(err) => {
      assert_eq(err.kind, Verify)
      assert_eq(err.position, 0)
    }
    _ => abort("expected an error")
  }
}

///|
test "verify accepts an output that passes the predicate" {
  let input = branch_bytes("42")
  let p : Parser[BytesView, BytesView] = verify(take(2), fn(v) {
    v.length() == 2
  })
  match p(input) {
    Ok(_, rest) => assert_eq(Input::input_len(rest), 0)
    _ => abort("expected a match")
  }
}

///|
test "opt returns some on success" {
  let input = branch_bytes("abc")
  let p : Parser[BytesView, Unit?] = opt(tag(branch_bytes("a")))
  match p(input) {
    Ok(value, rest) => {
      assert_true(value is Some(_))
      assert_eq(Input::input_position(rest), 1)
    }
    _ => abort("expected a match")
  }
}

///|
test "opt returns none without consuming input" {
  let input = branch_bytes("xyz")
  let p : Parser[BytesView, Unit?] = opt(tag(branch_bytes("a")))
  match p(input) {
    Ok(value, rest) => {
      assert_true(value is None)
      assert_eq(Input::input_position(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "cond runs the parser only when the condition holds" {
  let input = branch_bytes("abc")
  let yes : Parser[BytesView, Unit] = tag(branch_bytes("a"))
  let enabled : Parser[BytesView, Unit] = cond(true, yes, ())
  let disabled : Parser[BytesView, Unit] = cond(false, yes, ())
  match enabled(input) {
    Ok(_, rest) => assert_eq(Input::input_position(rest), 1)
    _ => abort("expected the enabled branch to match")
  }
  match disabled(input) {
    Ok(_, rest) => assert_eq(Input::input_position(rest), 0)
    _ => abort("expected the disabled branch to leave input untouched")
  }
}

///|
test "to_std_result converts outcomes without failing the parse" {
  let ok_input = branch_bytes("a")
  let bad_input = branch_bytes("z")
  let p : Parser[BytesView, Result[Unit, String]] = to_std_result(
    tag(branch_bytes("a")),
  )
  match p(ok_input) {
    Ok(value, rest) => {
      assert_eq(Input::input_position(rest), 1)
      match value {
        Result::Ok(_) => ()
        Result::Err(_) => abort("expected Ok")
      }
    }
    _ => abort("expected a match")
  }
  match p(bad_input) {
    Ok(value, rest) => {
      assert_eq(Input::input_position(rest), 0)
      match value {
        Result::Ok(_) => abort("expected Err")
        Result::Err(_) => ()
      }
    }
    _ => abort("expected a match")
  }
}

///|
test "nothing always fails" {
  let input = branch_bytes("a")
  let p : Parser[BytesView, Unit] = nothing(Tag, "no match")
  match p(input) {
    Err(err) => {
      assert_eq(err.kind, Tag)
      assert_true(err.message.contains("no match"))
    }
    _ => abort("expected an error")
  }
}
