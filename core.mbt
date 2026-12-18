// Core result and error types for the mom parser combinator library.
//
// Every parser in `mom` has the shape `(I) -> IResult[I, O]`: it consumes a
// prefix of the input `I` and either produces an output value plus the
// remaining input, reports a recoverable error, or asks for more input.

///|
/// The result of applying a parser to an input.
///
/// * `Ok(out, rest)` — the parser succeeded. `out` is the parsed value and
///   `rest` is the input left unconsumed.
/// * `Err(err)` — the parser failed. The failure is recoverable: combinators
///   such as `alt` may backtrack and try another branch.
/// * `Incomplete(needed)` — the parser ran out of input. `needed` is the
///   number of additional units (bytes or UTF-16 code units) required to make
///   progress; `0` means the required amount is unknown.
#derive(Debug, Eq)
pub(all) enum IResult[I, O] {
  Ok(O, I)
  Err(ParseError)
  Incomplete(Int32)
}

///|
/// The reason a parser rejected its input.
///
/// The variants mirror the common nom error kinds so that failures stay
/// machine-inspectable instead of collapsing into strings.
#derive(Debug, Eq)
pub(all) enum ErrorKind {
  /// A literal sequence of input units was expected.
  Tag
  /// A fixed number of input units was expected.
  Take
  /// At least one unit satisfying a predicate was expected.
  TakeWhile
  /// A single unit satisfying a predicate was expected.
  Satisfy
  /// One unit out of a set was expected.
  OneOf
  /// A repetition required at least one match.
  Many1
  /// A repetition required a fixed number of matches.
  Count
  /// A separated list required at least one element.
  SeparatedList
  /// A length prefix or length-delimited payload was invalid.
  Length
  /// A semantic check applied by `verify` failed.
  Verify
  /// Any remaining input was rejected by `eof`.
  Eof
  /// A user supplied predicate or closure rejected the input.
  Custom(String)
}

///|
/// A structured parsing failure.
///
/// `position` is the absolute offset, inside the original buffer, of the unit
/// where the failure was detected. Consumers can use it to highlight the error
/// site in their own diagnostics.
#derive(Debug, Eq)
pub struct ParseError {
  kind : ErrorKind
  position : Int32
  message : String
}

///|
/// Build a new parse error.
pub fn ParseError::new(
  kind : ErrorKind,
  position : Int32,
  message : String,
) -> ParseError {
  { kind, position, message, }
}

///|
pub fn ErrorKind::name(self : ErrorKind) -> String {
  match self {
    Tag => "tag"
    Take => "take"
    TakeWhile => "take_while"
    Satisfy => "satisfy"
    OneOf => "one_of"
    Many1 => "many1"
    Count => "count"
    SeparatedList => "separated_list"
    Length => "length"
    Verify => "verify"
    Eof => "eof"
    Custom(_) => "custom"
  }
}

///|
/// A human readable rendering of the failure, including its offset.
pub impl Show for ParseError with fn to_string(self : ParseError) -> String {
  let base = "parse error at " +
    self.position.to_string() +
    " (" +
    self.kind.name() +
    ")"
  if self.message.is_empty() {
    base
  } else {
    base + ": " + self.message
  }
}

///|
/// A parser over an input of type `I` producing values of type `O`.
///
/// This is a plain function type alias: any closure with the right signature is
/// a parser, and combinators are ordinary functions that accept and return
/// parsers.
pub type Parser[I, O] = (I) -> IResult[I, O]

///|
/// `true` when the result is a success.
pub fn[I, O] IResult::is_ok(self : IResult[I, O]) -> Bool {
  match self {
    Ok(_, _) => true
    _ => false
  }
}

///|
/// `true` when the result is a recoverable failure.
pub fn[I, O] IResult::is_err(self : IResult[I, O]) -> Bool {
  match self {
    Err(_) => true
    _ => false
  }
}

///|
/// `true` when the parser asked for more input.
pub fn[I, O] IResult::is_incomplete(self : IResult[I, O]) -> Bool {
  match self {
    Incomplete(_) => true
    _ => false
  }
}

///|
/// Discard the remaining input of a success.
pub fn[I, O] IResult::unwrap(self : IResult[I, O]) -> O {
  match self {
    Ok(out, _) => out
    Err(err) => abort(Show::to_string(err))
    Incomplete(needed) =>
      abort("incomplete: " + needed.to_string() + " more unit(s)")
  }
}

///|
/// Turn an `IResult` into the standard `Result` type, dropping the remaining
/// input and mapping incomplete results to an error string.
pub fn[I, O] IResult::into_result(self : IResult[I, O]) -> Result[O, String] {
  match self {
    Ok(out, _) => Result::Ok(out)
    Err(err) => Result::Err(Show::to_string(err))
    Incomplete(needed) =>
      Result::Err("incomplete: " + needed.to_string() + " more unit(s)")
  }
}

///|
/// Construct a successful result.
pub fn[I, O] succeed(out : O, rest : I) -> IResult[I, O] {
  Ok(out, rest)
}

///|
/// Construct a recoverable failure carrying a custom message.
pub fn[I, O] fail(
  kind : ErrorKind,
  position : Int32,
  message : String,
) -> IResult[I, O] {
  Err(ParseError::new(kind, position, message))
}
