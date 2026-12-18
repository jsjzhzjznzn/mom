// The snippets used in `README.mbt.md`, kept as compilable code so the
// documentation cannot drift from the API.
//
// `moon fmt` rewrites the MoonBit fences inside the README, so this package is
// the single source of truth for the examples: the tests below exercise exactly
// the shapes the README shows.

///|
/// Any run of lowercase letters with nothing trailing.
pub fn word_parser() -> @mom.Parser[StringView, StringView] {
  @mom.terminated(
    @mom.take_while1(
      fn(code) { code >= 0x61 && code <= 0x7a },
      "expected a word",
    ),
    @mom.eof(),
  )
}

///|
/// A kind byte followed by a u16 little-endian length and that many bytes.
pub fn framed_record() -> @mom.Parser[BytesView, (Int32, BytesView)] {
  @mom.pair(@mom.u8(), @mom.length_data(@mom.le_u16()))
}

///|
/// A stream parser has the type `Parser[PartialView[I], O]`.
pub fn streaming_parser() -> @mom.Parser[@mom.PartialView[BytesView], BytesView] {
  @mom.map(@mom.take(4), fn(view) { view.inner() })
}

///|
/// Drive a streaming parser over a chunk list, printing each outcome.
///
/// This mirrors the README's `drive` snippet, which shows the three
/// `StreamResult` cases.
pub fn drive(
  parser : @mom.Parser[@mom.PartialView[BytesView], BytesView],
  chunks : Array[BytesView],
  empty : BytesView,
) -> Array[String] {
  let stream : @mom.StreamParser[BytesView, BytesView] = @mom.StreamParser::new(
    parser, empty,
  )
  let log : Array[String] = []
  let mut i = 0
  let mut settled = false
  while i < chunks.length() && !settled {
    match stream.feed(Some(chunks[i])) {
      @mom.Done(value) => {
        log.push("done:" + value.to_owned().length().to_string())
        settled = true
      }
      @mom.Need(needed) => {
        log.push("need:" + needed.to_string())
        i = i + 1
      }
      @mom.Failed(err) => {
        log.push("failed:" + Show::to_string(err))
        settled = true
      }
    }
  }
  // Declaring the stream over turns a still-hungry parser into a failure.
  if !settled {
    match stream.feed(None, complete=true) {
      @mom.Done(value) =>
        log.push("done:" + value.to_owned().length().to_string())
      @mom.Need(needed) => log.push("need:" + needed.to_string())
      @mom.Failed(err) => log.push("failed:" + Show::to_string(err))
    }
  }
  log
}

///|
/// A four-byte reader used as the streaming subject in the demo.
pub fn four_bytes() -> @mom.Parser[@mom.PartialView[BytesView], BytesView] {
  @mom.map(@mom.take(4), fn(view) { view.inner() })
}
