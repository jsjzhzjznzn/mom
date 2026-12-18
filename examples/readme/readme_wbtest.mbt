// Tests that the documented snippets actually work.

///|
fn letters(text : String) -> StringView {
  text.exact_view()
}

///|
test "word_parser accepts a single word" {
  match word_parser()(letters("moonbit")) {
    @mom.Ok(value, rest) => {
      assert_eq(value.to_owned(), "moonbit")
      assert_eq(rest.length(), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "word_parser rejects trailing input" {
  match word_parser()(letters("moon bit")) {
    @mom.Err(err) => assert_eq(err.kind, @mom.Eof)
    _ => abort("expected an error")
  }
}

///|
test "framed_record decodes a kind and length-delimited payload" {
  // kind 7, u16 length 3, payload "abc"
  let input = b"\x07\x03\x00abc".exact_view()
  match framed_record()(input) {
    @mom.Ok(record, rest) => {
      let (kind, payload) = record
      assert_eq(kind, 7)
      assert_eq(payload.length(), 3)
      assert_eq(rest.length(), 0)
    }
    _ => abort("expected a record")
  }
}

///|
test "streaming_parser works over PartialView" {
  let parser = streaming_parser()
  let stream : @mom.StreamParser[BytesView, BytesView] = @mom.StreamParser::new(
    parser,
    b"".exact_view(),
  )
  match stream.feed(Some(b"abcd".exact_view())) {
    @mom.Done(value) => assert_eq(value.to_owned(), b"abcd")
    @mom.Need(_) => abort("expected the parse to finish")
    @mom.Failed(err) => abort(Show::to_string(err))
  }
}

///|
test "streaming_parser asks for more input when short" {
  let parser = streaming_parser()
  let stream : @mom.StreamParser[BytesView, BytesView] = @mom.StreamParser::new(
    parser,
    b"".exact_view(),
  )
  match stream.feed(Some(b"ab".exact_view())) {
    @mom.Need(needed) => assert_eq(needed, 2)
    _ => abort("expected a request for more input")
  }
  match stream.feed(Some(b"cd".exact_view())) {
    @mom.Done(value) => assert_eq(value.to_owned(), b"abcd")
    _ => abort("expected the parse to finish")
  }
}
