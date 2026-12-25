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

///|
/// Run `inner` without consuming any input, returning its output.
///
/// `Incomplete` is propagated: on a growing stream a lookahead cannot decide
/// until the missing units arrive.
pub fn[I, O] peek(inner : Parser[I, O]) -> Parser[I, O] {
  fn(input) {
    match inner(input) {
      Ok(out, _rest) => Ok(out, input)
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Succeed with `()` only when `inner` fails recoverably, leaving the input
/// untouched. An `Incomplete` result is propagated rather than treated as a
/// failure, so a growing stream cannot pass a negative lookahead too early.
pub fn[I : Input, O] not(
  inner : Parser[I, O],
  description : String,
) -> Parser[I, Unit] {
  fn(input) {
    match inner(input) {
      Ok(_, _) =>
        Err(
          ParseError::new(
            Custom("not"),
            Input::input_position(input),
            description,
          ),
        )
      Err(_) => Ok((), input)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Run `inner` and return the slice of input it consumed, discarding its
/// output. Useful when a structure is validated by a parser but needed as raw
/// text or bytes.
pub fn[I : Input, O] recognize(inner : Parser[I, O]) -> Parser[I, I] {
  fn(input) {
    match inner(input) {
      Ok(_, rest) => {
        let consumed = Input::input_len(input) - Input::input_len(rest)
        Ok(Input::input_take(input, consumed), rest)
      }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Run `inner`, discard its output and produce the fixed value `output`.
pub fn[I, A, B] value(output : B, inner : Parser[I, A]) -> Parser[I, B] {
  fn(input) {
    match inner(input) {
      Ok(_, rest) => Ok(output, rest)
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Transform `inner`'s output with a fallible function `f`.
///
/// A `Result::Err` message becomes a `Custom("map_res")` parse error at the
/// position where `inner` started, without touching the remaining input.
pub fn[I : Input, A, B] map_res(
  inner : Parser[I, A],
  f : (A) -> Result[B, String],
) -> Parser[I, B] {
  fn(input) {
    match inner(input) {
      Ok(out, rest) =>
        match f(out) {
          Result::Ok(value) => Ok(value, rest)
          Result::Err(message) =>
            Err(
              ParseError::new(
                Custom("map_res"),
                Input::input_position(input),
                message,
              ),
            )
        }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Choose the next parser based on `inner`'s output (monadic binding).
///
/// Unlike `map`, the parser returned by `f` runs on the input left by `inner`,
/// so later grammar choices can depend on earlier parsed values.
pub fn[I, A, B] flat_map(
  inner : Parser[I, A],
  f : (A) -> Parser[I, B],
) -> Parser[I, B] {
  fn(input) {
    match inner(input) {
      Ok(out, rest) => f(out)(rest)
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}
