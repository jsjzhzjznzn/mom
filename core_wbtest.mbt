///|
test "core basics" {
  let b : Bytes = b"\x01\x02\x03"
  let v = b.exact_view()
  assert_eq(Input::input_len(v), 3)
  assert_eq(Input::input_position(v), 0)
  assert_eq(Input::input_at(v, 0), 1)
  let d = Input::input_drop(v, 1)
  assert_eq(Input::input_len(d), 2)
  assert_eq(Input::input_position(d), 1)
  let s = "日本語".exact_view()
  assert_eq(Input::input_len(s), 3)
  let e = ParseError::new(Tag, 7, "boom")
  assert_true(Show::to_string(e).contains("boom"))
  assert_true(Show::to_string(e).contains("(tag)"))
  let ok : IResult[BytesView, Int32] = Ok(1, b.exact_view())
  assert_true(ok.is_ok())
  assert_eq(ok.unwrap(), 1)
  assert_eq(ok.into_result().unwrap(), 1)
}

///|
test "every error kind renders a stable name" {
  let kinds : Array[ErrorKind] = [
    Tag,
    Take,
    TakeWhile,
    Satisfy,
    OneOf,
    Many1,
    Count,
    SeparatedList,
    Length,
    Verify,
    Eof,
    Custom("mine"),
  ]
  let names : Array[String] = [
    "tag", "take", "take_while", "satisfy", "one_of", "many1", "count", "separated_list",
    "length", "verify", "eof", "custom",
  ]
  let mut i = 0
  while i < kinds.length() {
    assert_eq(kinds[i].name(), names[i])
    i = i + 1
  }
}

///|
test "an error without a message prints only its kind and position" {
  let err = ParseError::new(Eof, 12, "")
  assert_eq(Show::to_string(err), "parse error at 12 (eof)")
}

///|
test "an error with a message appends it" {
  let err = ParseError::new(Tag, 0, "expected a comma")
  assert_eq(Show::to_string(err), "parse error at 0 (tag): expected a comma")
}

///|
test "result predicates distinguish all three cases" {
  let ok : IResult[Int32, Int32] = Ok(1, 0)
  let err : IResult[Int32, Int32] = Err(ParseError::new(Take, 0, "x"))
  let inc : IResult[Int32, Int32] = Incomplete(2)
  assert_true(ok.is_ok())
  assert_true(!ok.is_err())
  assert_true(!ok.is_incomplete())
  assert_true(err.is_err())
  assert_true(!err.is_ok())
  assert_true(!err.is_incomplete())
  assert_true(inc.is_incomplete())
  assert_true(!inc.is_ok())
  assert_true(!inc.is_err())
}

///|
test "into_result maps incomplete to a readable message" {
  let inc : IResult[Int32, Int32] = Incomplete(3)
  match inc.into_result() {
    Result::Err(text) => {
      assert_true(text.contains("incomplete"))
      assert_true(text.contains("3"))
    }
    Result::Ok(_) => abort("expected an error")
  }
}

///|
test "into_result keeps error text for a failure" {
  let err : IResult[Int32, Int32] = Err(ParseError::new(Verify, 4, "no"))
  match err.into_result() {
    Result::Err(text) => {
      assert_true(text.contains("verify"))
      assert_true(text.contains("no"))
      assert_true(text.contains("4"))
    }
    Result::Ok(_) => abort("expected an error")
  }
}

///|
test "succeed and fail build results directly" {
  let ok : IResult[Int32, String] = succeed("value", 7)
  assert_eq(ok.unwrap(), "value")
  let bad : IResult[Int32, String] = fail(Count, 3, "wrong count")
  match bad {
    Err(err) => {
      assert_eq(err.kind, Count)
      assert_eq(err.position, 3)
      assert_eq(err.message, "wrong count")
    }
    _ => abort("expected an error")
  }
}
