// Tests for incremental parsing in stream.mbt.

///|
fn stream_bytes(literal : String) -> Bytes {
  let raw : Array[Byte] = []
  for ch in literal.to_array() {
    raw.push(ch.to_int().to_byte())
  }
  Bytes::from_array(raw)
}

///|
fn stream_decode(bytes : BytesView) -> String {
  let buf = StringBuilder()
  let mut i = 0
  while i < bytes.length() {
    buf.write_char(bytes.at(i).to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
test "tag over partial input asks for more instead of failing" {
  // "hello" needs five bytes; only two arrive in the first chunk.
  let p : Parser[PartialView[BytesView], Unit] = tag(
    PartialView::new(stream_bytes("hello").exact_view(), false),
  )
  let input = PartialView::new(stream_bytes("he").exact_view(), true)
  match p(input) {
    Incomplete(needed) => assert_eq(needed, 3)
    _ => abort("expected an incomplete result")
  }
}

///|
test "stream feed completes after enough chunks arrive" {
  let p : Parser[PartialView[BytesView], Unit] = tag(
    PartialView::new(stream_bytes("abcdef").exact_view(), false),
  )
  let stream : StreamParser[BytesView, Unit] = StreamParser::new(
    p,
    stream_bytes("").exact_view(),
  )
  let first = stream.feed(Some(stream_bytes("abc").exact_view()))
  match first {
    Need(needed) => assert_true(needed > 0)
    _ => abort("expected the parser to ask for more input")
  }
  let second = stream.feed(Some(stream_bytes("def").exact_view()))
  match second {
    Done(_) => ()
    Need(_) => abort("expected the parse to finish")
    Failed(err) => abort(Show::to_string(err))
  }
}

///|
test "stream keeps the unconsumed tail between feeds" {
  // Parse the first 4 bytes, then inspect the buffered remainder.
  let p : Parser[PartialView[BytesView], Unit] = tag(
    PartialView::new(stream_bytes("abcd").exact_view(), false),
  )
  let stream : StreamParser[BytesView, Unit] = StreamParser::new(
    p,
    stream_bytes("").exact_view(),
  )
  match stream.feed(Some(stream_bytes("abcdef").exact_view())) {
    Done(_) => assert_eq(stream_decode(stream.buffered()), "ef")
    Need(_) => abort("expected the parse to finish")
    Failed(err) => abort(Show::to_string(err))
  }
}

///|
test "declaring the stream complete turns Need into a failure" {
  let p : Parser[PartialView[BytesView], Unit] = tag(
    PartialView::new(stream_bytes("abcdef").exact_view(), false),
  )
  let stream : StreamParser[BytesView, Unit] = StreamParser::new(
    p,
    stream_bytes("").exact_view(),
  )
  match stream.feed(Some(stream_bytes("abc").exact_view())) {
    Need(_) => ()
    _ => abort("expected the parser to ask for more input")
  }
  match stream.feed(None, complete=true) {
    Failed(err) => {
      // Declaring the stream over makes the input non-partial, so the parser
      // reports its own error (here `Tag`) instead of asking again.
      assert_eq(err.kind, Tag)
      assert_eq(err.position, 0)
    }
    Done(_) => abort("expected a failure")
    Need(_) => abort("expected a failure")
  }
}

///|
test "feed without a chunk treats the stream as over" {
  let p : Parser[PartialView[BytesView], Unit] = tag(
    PartialView::new(stream_bytes("abcdef").exact_view(), false),
  )
  let stream : StreamParser[BytesView, Unit] = StreamParser::new(
    p,
    stream_bytes("ab").exact_view(),
  )
  match stream.feed(None) {
    Failed(err) => assert_eq(err.kind, Tag)
    _ => abort("expected a failure")
  }
}

///|
test "run_stream parses across chunk boundaries" {
  let p : Parser[PartialView[BytesView], BytesView] = map(take(6), fn(
    slice : PartialView[BytesView],
  ) {
    slice.inner()
  })
  let parts : Array[BytesView] = [
    stream_bytes("ab").exact_view(),
    stream_bytes("cd").exact_view(),
    stream_bytes("ef").exact_view(),
  ]
  match run_stream(p, stream_bytes("").exact_view(), parts) {
    Result::Ok(value) => assert_eq(stream_decode(value.to_owned()), "abcdef")
    Result::Err(err) => abort(Show::to_string(err))
  }
}

///|
test "run_stream fails on a truncated stream" {
  let p : Parser[PartialView[BytesView], BytesView] = map(take(10), fn(
    slice : PartialView[BytesView],
  ) {
    slice.inner()
  })
  let parts : Array[BytesView] = [
    stream_bytes("ab").exact_view(),
    stream_bytes("cd").exact_view(),
  ]
  match run_stream(p, stream_bytes("").exact_view(), parts) {
    Result::Ok(_) => abort("expected a failure")
    Result::Err(err) => {
      // The stream is declared complete, so the parser fails on its own terms.
      assert_eq(err.kind, Take)
      assert_eq(err.position, 0)
    }
  }
}

///|
test "incremental parsing assembles a framed record" {
  // Record: length-prefixed payload, fed one byte at a time.
  let p : Parser[PartialView[BytesView], BytesView] = fn(input) {
    match le_u32()(input) {
      Ok(raw_len, after_len) => {
        let len = raw_len.reinterpret_as_int()
        match take(len)(after_len) {
          Ok(payload, rest) => Ok(payload.inner(), rest)
          Err(err) => Err(err)
          Incomplete(needed) => Incomplete(needed)
        }
      }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
  // Payload "hi" is two bytes, so the frame is 02 00 00 00 68 69.
  let frame = stream_bytes("\u{02}\u{00}\u{00}\u{00}hi")
  let chunks : Array[BytesView] = []
  let mut i = 0
  while i < frame.length() {
    chunks.push(frame.exact_view(start=i, end=i + 1))
    i = i + 1
  }
  match run_stream(p, stream_bytes("").exact_view(), chunks) {
    Result::Ok(payload) => assert_eq(stream_decode(payload.to_owned()), "hi")
    Result::Err(err) => abort(Show::to_string(err))
  }
}
