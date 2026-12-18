// Tests for the driver edge cases of the streaming layer.
//
// These cover the paths that ordinary parsers rarely reach: a parser that asks
// for input even on a non-partial buffer, buffer concatenation, and
// `run_stream` settling from a chunk feed.

///|
fn stream_view(codes : Array[Int32]) -> BytesView {
  let bytes : Array[Byte] = []
  for code in codes {
    bytes.push(code.to_byte())
  }
  Bytes::from_array(bytes).exact_view()
}

///|
test "PartialView concatenates buffers and keeps the partial flag" {
  let growing = PartialView::new(stream_view([0x01, 0x02]), true)
  let final_chunk = PartialView::new(stream_view([0x03]), false)
  let combined = Input::input_concat(growing, final_chunk)
  assert_eq(Input::input_len(combined), 3)
  assert_eq(Input::input_at(combined, 2), 0x03)
  // Either side being partial keeps the result partial.
  assert_true(Input::input_is_partial(combined))
}

///|
test "a parser that always asks for input fails once the stream is over" {
  // A user-written parser may keep requesting input regardless of the partial
  // flag; the driver turns that into a descriptive failure instead of looping.
  let always_incomplete : Parser[PartialView[BytesView], Unit] = fn(_input) {
    Incomplete(0)
  }
  let stream : StreamParser[BytesView, Unit] = StreamParser::new(
    always_incomplete,
    stream_view([]),
  )
  match stream.feed(None, complete=true) {
    Failed(err) => {
      assert_eq(err.kind, Custom("stream"))
      assert_true(err.message.contains("end of stream"))
      assert_true(err.message.contains("more unit(s)"))
    }
    Done(_) => abort("expected a failure")
    Need(_) => abort("expected a failure")
  }
}

///|
test "run_stream stops at the first final result" {
  // The parser finishes inside the first chunk, so later chunks never matter.
  let p : Parser[PartialView[BytesView], Unit] = tag(
    PartialView::new(stream_view([0x1f]), false),
  )
  let chunks : Array[BytesView] = [stream_view([0x1f]), stream_view([0x2f])]
  match run_stream(p, stream_view([]), chunks) {
    Result::Ok(_) => ()
    Result::Err(err) => abort(Show::to_string(err))
  }
}

///|
test "run_stream reports a failure raised inside a chunk" {
  let p : Parser[PartialView[BytesView], Unit] = tag(
    PartialView::new(stream_view([0xff]), false),
  )
  let chunks : Array[BytesView] = [stream_view([0x00])]
  match run_stream(p, stream_view([]), chunks) {
    Result::Ok(_) => abort("expected a failure")
    Result::Err(err) => assert_eq(err.kind, Tag)
  }
}

///|
test "run_stream with no chunks still settles the parser" {
  let p : Parser[PartialView[BytesView], Unit] = ignore(eof())
  match run_stream(p, stream_view([]), []) {
    Result::Ok(_) => ()
    Result::Err(err) => abort(Show::to_string(err))
  }
}

///|
test "run_stream reports exhaustion for a parser that never settles" {
  let never_settles : Parser[PartialView[BytesView], Unit] = fn(_input) {
    Incomplete(1)
  }
  match run_stream(never_settles, stream_view([]), []) {
    Result::Ok(_) => abort("expected a failure")
    Result::Err(err) => {
      assert_eq(err.kind, Custom("stream"))
      assert_true(err.message.contains("end of stream"))
    }
  }
}

///|
test "buffered never holds input the parser consumed" {
  // After a full parse the buffer is empty, because every unit was consumed.
  let p : Parser[PartialView[BytesView], Unit] = tag(
    PartialView::new(stream_view([0x01, 0x02, 0x03]), false),
  )
  let stream : StreamParser[BytesView, Unit] = StreamParser::new(
    p,
    stream_view([]),
  )
  match stream.feed(Some(stream_view([0x01, 0x02, 0x03, 0x04]))) {
    Done(_) => assert_eq(Input::input_len(stream.buffered()), 1)
    Need(_) => abort("expected the parse to finish")
    Failed(err) => abort(Show::to_string(err))
  }
}
