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
