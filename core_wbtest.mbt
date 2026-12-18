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
