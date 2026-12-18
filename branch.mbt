// Branching, alternative selection and result transformation.
//
// `alt` picks the first branch that succeeds (with backtracking), while the
// `map`/`verify` family adapts values and the `opt`/`cond` family makes
// failure optional.

///|
/// Try `first`; if it fails without being incomplete, retry `second` on the
/// *original* input. This is nom's backtracking choice operator.
pub fn[I, O] alt(p1 : Parser[I, O], p2 : Parser[I, O]) -> Parser[I, O] {
  fn(input) {
    match p1(input) {
      Ok(out, rest) => Ok(out, rest)
      Err(_) => p2(input)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Try three branches in order, backtracking to the original input each time.
pub fn[I, O] alt3(
  p1 : Parser[I, O],
  p2 : Parser[I, O],
  p3 : Parser[I, O],
) -> Parser[I, O] {
  fn(input) {
    match p1(input) {
      Ok(out, rest) => Ok(out, rest)
      Err(_) =>
        match p2(input) {
          Ok(out, rest) => Ok(out, rest)
          Err(_) => p3(input)
          Incomplete(needed) => Incomplete(needed)
        }
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Try each parser in `branches` in order, backtracking on failure.
///
/// An `Incomplete` result from a branch stops the search instead of falling
/// through: the missing input may still decide that branch, so falling through
/// could pick a wrong alternative once the input arrives.
pub fn[I : Input, O] alt_choice(branches : Array[Parser[I, O]]) -> Parser[I, O] {
  fn(input) {
    let mut result : IResult[I, O] = Err(
      ParseError::new(
        Custom("alt"),
        Input::input_position(input),
        "no branch matched",
      ),
    )
    let mut settled = false
    for branch in branches {
      if !settled {
        match branch(input) {
          Ok(out, rest) => {
            result = Ok(out, rest)
            settled = true
          }
          Err(err) => result = Err(err)
          Incomplete(needed) => {
            result = Incomplete(needed)
            settled = true
          }
        }
      }
    }
    result
  }
}

///|
/// Apply `f` to the successful output of `inner`.
pub fn[I, A, B] map(inner : Parser[I, A], f : (A) -> B) -> Parser[I, B] {
  fn(input) {
    match inner(input) {
      Ok(out, rest) => Ok(f(out), rest)
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Keep `inner`'s success only if `pred` accepts its output; otherwise fail at
/// the position where `inner` started.
pub fn[I : Input, O] verify(
  inner : Parser[I, O],
  pred : (O) -> Bool,
) -> Parser[I, O] {
  fn(input) {
    match inner(input) {
      Ok(out, rest) =>
        if pred(out) {
          Ok(out, rest)
        } else {
          Err(
            ParseError::new(
              Verify,
              Input::input_position(input),
              "verification failed",
            ),
          )
        }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Make `inner` optional: its output becomes `Some` on success and `None` on a
/// recoverable failure, with the input left untouched in the failing case.
/// An incomplete result is still propagated.
pub fn[I, O] opt(inner : Parser[I, O]) -> Parser[I, O?] {
  fn(input) {
    match inner(input) {
      Ok(out, rest) => Ok(Some(out), rest)
      Err(_) => Ok(None, input)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Return `inner`'s output when `condition` is true, and a default value
/// otherwise.
pub fn[I, O] cond(
  condition : Bool,
  inner : Parser[I, O],
  default : O,
) -> Parser[I, O] {
  fn(input) { if condition { inner(input) } else { Ok(default, input) } }
}

///|
/// Place the output of `inner` into `Ok`/`Err` based on `pred`, keeping the
/// parse itself deterministic.
pub fn[I, O] to_std_result(
  inner : Parser[I, O],
) -> Parser[I, Result[O, String]] {
  fn(input) {
    match inner(input) {
      Ok(out, rest) => Ok(Result::Ok(out), rest)
      Err(err) => Ok(Result::Err(Show::to_string(err)), input)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Fail with a fixed error, ignoring the input. Useful as an always-failing
/// branch or as a placeholder while building a grammar.
pub fn[I : Input, O] nothing(
  kind : ErrorKind,
  description : String,
) -> Parser[I, O] {
  fn(input) {
    Err(ParseError::new(kind, Input::input_position(input), description))
  }
}
