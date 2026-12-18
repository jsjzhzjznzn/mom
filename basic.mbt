// Basic (atomic) combinators.
//
// These recognisers consume a fixed shape of input and produce a value:
// literal tags, fixed-size slices, single-unit predicates, and the
// primitive projections that other combinators build on.

///|
/// Recognise the exact literal `literal` at the start of the input and consume
/// it, producing `()`.
///
/// The literal is compared with `Input::input_equal`, so no copy of the input
/// is made. The remaining input is returned on success.
pub fn[I : Input] tag(literal : I) -> Parser[I, Unit] {
  fn(input) {
    let n = Input::input_len(literal)
    if Input::input_len(input) < n {
      if Input::input_is_partial(input) {
        Incomplete(n - Input::input_len(input))
      } else {
        Err(
          ParseError::new(
            Tag,
            Input::input_position(input),
            "not enough input for tag",
          ),
        )
      }
    } else {
      let head = Input::input_take(input, n)
      if Input::input_equal(head, literal) {
        Ok((), Input::input_drop(input, n))
      } else {
        Err(ParseError::new(Tag, Input::input_position(input), "tag mismatch"))
      }
    }
  }
}

///|
/// Recognise the literal `literal` and produce the matched slice instead of
/// `()`.
pub fn[I : Input] tag_value(literal : I) -> Parser[I, I] {
  fn(input) {
    let n = Input::input_len(literal)
    if Input::input_len(input) < n {
      if Input::input_is_partial(input) {
        Incomplete(n - Input::input_len(input))
      } else {
        Err(
          ParseError::new(
            Tag,
            Input::input_position(input),
            "not enough input for tag",
          ),
        )
      }
    } else {
      let head = Input::input_take(input, n)
      if Input::input_equal(head, literal) {
        Ok(head, Input::input_drop(input, n))
      } else {
        Err(ParseError::new(Tag, Input::input_position(input), "tag mismatch"))
      }
    }
  }
}

///|
/// Consume exactly `n` units and return them as a slice of the input.
pub fn[I : Input] take(n : Int32) -> Parser[I, I] {
  fn(input) {
    if Input::input_len(input) < n {
      if Input::input_is_partial(input) {
        Incomplete(n - Input::input_len(input))
      } else {
        Err(
          ParseError::new(
            Take,
            Input::input_position(input),
            "not enough input for take",
          ),
        )
      }
    } else {
      Ok(Input::input_take(input, n), Input::input_drop(input, n))
    }
  }
}

///|
/// Consume the rest of the input and return it.
pub fn[I : Input] rest() -> Parser[I, I] {
  fn(input) { Ok(input, Input::input_drop(input, Input::input_len(input))) }
}

///|
/// Match `p` and discard its output, returning `()` and the rest.
pub fn[I, O] ignore(p : Parser[I, O]) -> Parser[I, Unit] {
  fn(input) {
    match p(input) {
      Ok(_, rest) => Ok((), rest)
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Consume one unit and return it as an `Int` code.
pub fn[I : Input] any_unit() -> Parser[I, Int32] {
  fn(input) {
    if Input::input_len(input) < 1 {
      if Input::input_is_partial(input) {
        Incomplete(1)
      } else {
        Err(
          ParseError::new(
            Take,
            Input::input_position(input),
            "expected one unit",
          ),
        )
      }
    } else {
      Ok(Input::input_at(input, 0), Input::input_drop(input, 1))
    }
  }
}

///|
/// Consume one unit if its integer value satisfies `pred`, producing that
/// value; otherwise fail without consuming anything.
pub fn[I : Input] satisfy(
  pred : (Int32) -> Bool,
  description : String,
) -> Parser[I, Int32] {
  fn(input) {
    if Input::input_len(input) < 1 {
      if Input::input_is_partial(input) {
        Incomplete(1)
      } else {
        Err(ParseError::new(Satisfy, Input::input_position(input), description))
      }
    } else {
      let unit = Input::input_at(input, 0)
      if pred(unit) {
        Ok(unit, Input::input_drop(input, 1))
      } else {
        Err(ParseError::new(Satisfy, Input::input_position(input), description))
      }
    }
  }
}

///|
/// Consume one unit that equals `expected`.
pub fn[I : Input] unit(
  expected : Int32,
  description : String,
) -> Parser[I, Int32] {
  satisfy(fn(value) { value == expected }, description)
}

///|
/// Consume one unit that belongs to `set`.
pub fn[I : Input] one_of(
  set : Array[Int32],
  description : String,
) -> Parser[I, Int32] {
  fn(input) {
    if Input::input_len(input) < 1 {
      if Input::input_is_partial(input) {
        Incomplete(1)
      } else {
        Err(ParseError::new(OneOf, Input::input_position(input), description))
      }
    } else {
      let value = Input::input_at(input, 0)
      let mut found = false
      for candidate in set {
        if candidate == value {
          found = true
        }
      }
      if found {
        Ok(value, Input::input_drop(input, 1))
      } else {
        Err(ParseError::new(OneOf, Input::input_position(input), description))
      }
    }
  }
}

///|
/// Consume zero or more leading units while `pred` holds and return the
/// consumed slice. Fails only when more input is required in partial mode.
pub fn[I : Input] take_while(pred : (Int32) -> Bool) -> Parser[I, I] {
  fn(input) {
    let mut i = 0
    let n = Input::input_len(input)
    let mut stopped = false
    while i < n && !stopped {
      if pred(Input::input_at(input, i)) {
        i = i + 1
      } else {
        stopped = true
      }
    }
    if i == n && Input::input_is_partial(input) {
      // The run might continue past the current buffer.
      Incomplete(1)
    } else {
      Ok(Input::input_take(input, i), Input::input_drop(input, i))
    }
  }
}

///|
/// Consume one or more leading units while `pred` holds and return the slice.
pub fn[I : Input] take_while1(
  pred : (Int32) -> Bool,
  description : String,
) -> Parser[I, I] {
  fn(input) {
    let mut i = 0
    let n = Input::input_len(input)
    let mut stopped = false
    while i < n && !stopped {
      if pred(Input::input_at(input, i)) {
        i = i + 1
      } else {
        stopped = true
      }
    }
    if i == n && Input::input_is_partial(input) {
      Incomplete(1)
    } else if i == 0 {
      Err(ParseError::new(TakeWhile, Input::input_position(input), description))
    } else {
      Ok(Input::input_take(input, i), Input::input_drop(input, i))
    }
  }
}

///|
/// Consume input until the literal `until` is found, returning the slice before
/// it. `until` itself is left in the remaining input. Fails when the literal is
/// absent, or returns `Incomplete` in partial mode.
pub fn[I : Input] take_until(until : I) -> Parser[I, I] {
  fn(input) {
    let needle = Input::input_len(until)
    let n = Input::input_len(input)
    let mut found = -1
    if needle == 0 {
      // An empty literal matches immediately, consuming nothing.
      found = 0
    } else if n >= needle {
      let last = n - needle
      let mut i = 0
      let mut scanning = true
      while i <= last && scanning {
        let candidate = Input::input_take(Input::input_drop(input, i), needle)
        if Input::input_equal(candidate, until) {
          found = i
          scanning = false
        } else {
          i = i + 1
        }
      }
    }
    if found >= 0 {
      Ok(Input::input_take(input, found), Input::input_drop(input, found))
    } else if Input::input_is_partial(input) {
      Incomplete(1)
    } else {
      Err(
        ParseError::new(
          TakeWhile,
          Input::input_position(input),
          "take_until: literal not found",
        ),
      )
    }
  }
}
