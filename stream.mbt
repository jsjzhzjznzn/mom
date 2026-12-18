// Incremental (streaming) parsing support.
//
// A streaming parser cannot assume that all input is available at once. `mom`
// models this by wrapping the input in `PartialView`, which reports itself as
// partial; recognisers that run out of units then return `Incomplete(n)` instead
// of an error. The driver keeps the unconsumed tail buffered and feeds it
// together with the next chunk.
//
// Because every combinator is generic over `Input` and `PartialView[I]`
// implements `Input`, a parser written as `Parser[BytesView, O]` cannot be fed
// directly. Write streaming parsers as `Parser[PartialView[BytesView], O]`
// instead: all combinators accept that type unchanged.

///|
/// An input wrapper that can report itself as partial and be extended.
pub struct PartialView[I] {
  inner : I
  partial : Bool
}

///|
/// Wrap an input, marking whether the stream may still grow.
pub fn[I] PartialView::new(inner : I, partial : Bool) -> PartialView[I] {
  { inner, partial, }
}

///|
/// The wrapped input, discarding the partial flag.
pub fn[I] PartialView::inner(self : PartialView[I]) -> I {
  self.inner
}

///|
pub impl[I : Input] Input for PartialView[I] with fn input_len(
  self : PartialView[I],
) -> Int32 {
  Input::input_len(self.inner)
}

///|
pub impl[I : Input] Input for PartialView[I] with fn input_position(
  self : PartialView[I],
) -> Int32 {
  Input::input_position(self.inner)
}

///|
pub impl[I : Input] Input for PartialView[I] with fn input_is_partial(
  self : PartialView[I],
) -> Bool {
  self.partial
}

///|
pub impl[I : Input] Input for PartialView[I] with fn input_drop(
  self : PartialView[I],
  n : Int32,
) -> PartialView[I] {
  { inner: Input::input_drop(self.inner, n), partial: self.partial, }
}

///|
pub impl[I : Input] Input for PartialView[I] with fn input_take(
  self : PartialView[I],
  n : Int32,
) -> PartialView[I] {
  { inner: Input::input_take(self.inner, n), partial: self.partial, }
}

///|
pub impl[I : Input] Input for PartialView[I] with fn input_at(
  self : PartialView[I],
  i : Int32,
) -> Int32 {
  Input::input_at(self.inner, i)
}

///|
pub impl[I : Input] Input for PartialView[I] with fn input_equal(
  self : PartialView[I],
  other : PartialView[I],
) -> Bool {
  Input::input_equal(self.inner, other.inner)
}

///|
pub impl[I : Input] Input for PartialView[I] with fn input_concat(
  self : PartialView[I],
  other : PartialView[I],
) -> PartialView[I] {
  {
    inner: Input::input_concat(self.inner, other.inner),
    partial: self.partial || other.partial,
  }
}

///|
/// The outcome of a single `StreamParser::feed` call.
#derive(Debug, Eq)
pub(all) enum StreamResult[O] {
  /// The parser finished; the value is final.
  Done(O)
  /// The parser needs at least `needed` more units (may be `0` when unknown).
  Need(Int32)
  /// The parser failed for good.
  Failed(ParseError)
}

///|
/// Driver state for parsing a stream in chunks.
///
/// `buffer` holds the units the parser has not consumed yet, so feeding a chunk
/// never restarts parsing from the beginning.
pub struct StreamParser[I, O] {
  parser : Parser[PartialView[I], O]
  mut buffer : I
}

///|
/// Build a streaming parser over an initial buffer (often empty).
pub fn[I, O] StreamParser::new(
  parser : Parser[PartialView[I], O],
  initial : I,
) -> StreamParser[I, O] {
  { parser, buffer: initial, }
}

///|
/// The units still buffered after the last `feed`.
pub fn[I, O] StreamParser::buffered(self : StreamParser[I, O]) -> I {
  self.buffer
}

///|
/// Feed the next chunk and report the parser's status.
///
/// When `complete` is true the stream is declared over: a parser that would ask
/// for more input then fails with a descriptive `Custom("stream")` error instead
/// of returning `Need`.
pub fn[I : Input, O] StreamParser::feed(
  self : StreamParser[I, O],
  chunk : I?,
  complete~ : Bool = false,
) -> StreamResult[O] {
  match chunk {
    Some(units) => self.buffer = Input::input_concat(self.buffer, units)
    None => ()
  }
  let is_over = complete || chunk is None
  let input = PartialView::new(self.buffer, !is_over)
  match (self.parser)(input) {
    Ok(out, rest) => {
      // Keep whatever the parser did not consume so trailing data stays visible.
      self.buffer = PartialView::inner(rest)
      StreamResult::Done(out)
    }
    Err(err) => StreamResult::Failed(err)
    Incomplete(needed) =>
      if is_over {
        StreamResult::Failed(
          ParseError::new(
            Custom("stream"),
            Input::input_position(input),
            "unexpected end of stream, needed " +
            needed.to_string() +
            " more unit(s)",
          ),
        )
      } else {
        StreamResult::Need(needed)
      }
  }
}

///|
/// Parse a whole stream given as a list of chunks, starting from `initial`.
///
/// Convenience wrapper around `StreamParser` for the common "consume this
/// stream" case. Parsing stops at the first final result; when the chunks are
/// exhausted the stream is declared complete so a truncated document fails
/// rather than asking forever.
pub fn[I : Input, O] run_stream(
  parser : Parser[PartialView[I], O],
  initial : I,
  chunks : Array[I],
) -> Result[O, ParseError] {
  let stream : StreamParser[I, O] = { parser, buffer: initial, }
  let mut index = 0
  let mut result : Result[O, ParseError]? = None
  while index < chunks.length() && result is None {
    let chunk = chunks[index]
    index = index + 1
    match stream.feed(Some(chunk)) {
      Done(value) => result = Some(Result::Ok(value))
      Failed(err) => result = Some(Result::Err(err))
      Need(_) => ()
    }
  }
  match result {
    Some(outcome) => outcome
    None =>
      // Chunks are exhausted; let the parser settle against the full buffer.
      match stream.feed(None, complete=true) {
        Done(value) => Result::Ok(value)
        Failed(err) => Result::Err(err)
        Need(_) =>
          Result::Err(
            ParseError::new(
              Custom("stream"),
              0,
              "stream ended while parser still incomplete",
            ),
          )
      }
  }
}
