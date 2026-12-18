///|
test "text streaming with a word parser" {
  let p : Parser[PartialView[StringView], StringView] = map(
    tag_value(PartialView::new("hello".exact_view(), false)),
    fn(v) { v.inner() },
  )
  let stream : StreamParser[StringView, StringView] = StreamParser::new(
    p,
    "".exact_view(),
  )
  match stream.feed(Some("hel".exact_view())) {
    Need(needed) => assert_eq(needed, 2)
    _ => abort("expected a need")
  }
  match stream.feed(Some("lo!".exact_view())) {
    Done(value) => assert_eq(value.to_owned(), "hello")
    _ => abort("expected a done")
  }
  assert_eq(stream.buffered().to_owned(), "!")
}
