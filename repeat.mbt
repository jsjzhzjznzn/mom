// Repetition combinators.
//
// All repetitions here stop when the inner parser fails recoverably, and they
// guard against inner parsers that succeed without consuming input: such a
// parser would otherwise loop forever, so repetition stops and reports the
// zero-width success.

///|
/// Apply `inner` zero or more times, collecting outputs into an array.
///
/// Stops on the first recoverable failure (returning what was collected so far)
/// or when the inner parser succeeds without consuming anything.
pub fn[I : Input, O] many0(inner : Parser[I, O]) -> Parser[I, Array[O]] {
  fn(input) {
    let acc : Array[O] = []
    let mut current = input
    let mut finished = false
    while !finished {
      match inner(current) {
        Ok(out, rest) =>
          if Input::input_len(rest) == Input::input_len(current) {
            // Zero-width success: stop instead of looping forever.
            finished = true
          } else {
            acc.push(out)
            current = rest
          }
        Err(_) => finished = true
        Incomplete(needed) => {
          // Hand the request back rather than building a partial list.
          finished = true
          let _ = needed
          return Incomplete(needed)
        }
      }
    }
    Ok(acc, current)
  }
}

///|
/// Apply `inner` one or more times, failing when the first application fails.
pub fn[I : Input, O] many1(inner : Parser[I, O]) -> Parser[I, Array[O]] {
  fn(input) {
    match inner(input) {
      Ok(out, rest) => {
        let acc : Array[O] = [out]
        let mut current = rest
        let mut finished = false
        while !finished {
          match inner(current) {
            Ok(next, next_rest) =>
              if Input::input_len(next_rest) == Input::input_len(current) {
                finished = true
              } else {
                acc.push(next)
                current = next_rest
              }
            Err(_) => finished = true
            Incomplete(needed) => return Incomplete(needed)
          }
        }
        Ok(acc, current)
      }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Apply `inner` exactly `n` times and return the outputs.
pub fn[I, O] count(n : Int32, inner : Parser[I, O]) -> Parser[I, Array[O]] {
  fn(input) {
    let acc : Array[O] = []
    let mut current = input
    let mut i = 0
    let mut failure : ParseError? = None
    let mut incomplete : Int32? = None
    let mut stopped = false
    while i < n && !stopped {
      match inner(current) {
        Ok(out, rest) => {
          acc.push(out)
          current = rest
          i = i + 1
        }
        Err(err) => {
          failure = Some(err)
          stopped = true
        }
        Incomplete(needed) => {
          // `needed == 0` means "an unknown amount more": still incomplete.
          incomplete = Some(needed)
          stopped = true
        }
      }
    }
    match incomplete {
      Some(needed) => Incomplete(needed)
      None =>
        match failure {
          Some(err) => Err(err)
          None => Ok(acc, current)
        }
    }
  }
}

///|
/// Apply `inner` zero or more times, stopping before `separator` fails.
/// Separators between elements are consumed; a trailing separator is *not*
/// consumed, so `many0_separated` behaves like nom's
/// `separated_list0` in its non-backtracking form.
pub fn[I : Input, O, S] separated_list0(
  separator : Parser[I, S],
  element : Parser[I, O],
) -> Parser[I, Array[O]] {
  fn(input) {
    let acc : Array[O] = []
    match element(input) {
      Ok(first, rest) => {
        acc.push(first)
        let mut current = rest
        let mut finished = false
        while !finished {
          match separator(current) {
            Ok(_, after_sep) =>
              match element(after_sep) {
                Ok(out, rest2) =>
                  if Input::input_len(rest2) == Input::input_len(current) {
                    finished = true
                  } else {
                    acc.push(out)
                    current = rest2
                  }
                Err(_) => finished = true
                Incomplete(needed) => return Incomplete(needed)
              }
            Err(_) => finished = true
            Incomplete(needed) => return Incomplete(needed)
          }
        }
        Ok(acc, current)
      }
      Err(_) => Ok(acc, input)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Like `separated_list0` but requires at least one element.
pub fn[I : Input, O, S] separated_list1(
  separator : Parser[I, S],
  element : Parser[I, O],
) -> Parser[I, Array[O]] {
  fn(input) {
    let acc : Array[O] = []
    match element(input) {
      Ok(first, rest) => {
        acc.push(first)
        let mut current = rest
        let mut finished = false
        while !finished {
          match separator(current) {
            Ok(_, after_sep) =>
              match element(after_sep) {
                Ok(out, rest2) =>
                  if Input::input_len(rest2) == Input::input_len(current) {
                    finished = true
                  } else {
                    acc.push(out)
                    current = rest2
                  }
                Err(_) => finished = true
                Incomplete(needed) => return Incomplete(needed)
              }
            Err(_) => finished = true
            Incomplete(needed) => return Incomplete(needed)
          }
        }
        Ok(acc, current)
      }
      Err(err) =>
        Err(
          ParseError::new(
            SeparatedList,
            err.position,
            "expected at least one element",
          ),
        )
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Fold the outputs of repeated applications into an accumulator.
///
/// `init` is the starting accumulator, `f` combines it with each parsed value.
/// Returns the final accumulator together with the remaining input.
pub fn[I : Input, O, A] fold_many0(
  inner : Parser[I, O],
  init : A,
  f : (A, O) -> A,
) -> Parser[I, A] {
  fn(input) {
    let mut acc = init
    let mut current = input
    let mut finished = false
    while !finished {
      match inner(current) {
        Ok(out, rest) =>
          if Input::input_len(rest) == Input::input_len(current) {
            finished = true
          } else {
            acc = f(acc, out)
            current = rest
          }
        Err(_) => finished = true
        Incomplete(needed) => return Incomplete(needed)
      }
    }
    Ok(acc, current)
  }
}

///|
/// Like `fold_many0`, but requires at least one successful application.
pub fn[I : Input, O, A] fold_many1(
  inner : Parser[I, O],
  init : A,
  f : (A, O) -> A,
) -> Parser[I, A] {
  fn(input) {
    match inner(input) {
      Ok(first, rest) => {
        let mut acc = f(init, first)
        let mut current = rest
        let mut finished = false
        while !finished {
          match inner(current) {
            Ok(out, next_rest) =>
              if Input::input_len(next_rest) == Input::input_len(current) {
                finished = true
              } else {
                acc = f(acc, out)
                current = next_rest
              }
            Err(_) => finished = true
            Incomplete(needed) => return Incomplete(needed)
          }
        }
        Ok(acc, current)
      }
      Err(err) =>
        Err(ParseError::new(Many1, err.position, "expected at least one match"))
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Apply `inner` between `min` and `max` times, inclusive.
///
/// Fewer than `min` matches fails with a `Count` error at the position of the
/// first failure; a zero-width success or a recoverable failure after `min`
/// stops the loop cleanly. `Incomplete` is always propagated.
pub fn[I : Input, O] many_m_n(
  min : Int32,
  max : Int32,
  inner : Parser[I, O],
) -> Parser[I, Array[O]] {
  fn(input) {
    if min < 0 || max < min {
      Err(
        ParseError::new(
          Count,
          Input::input_position(input),
          "invalid repetition bounds",
        ),
      )
    } else {
      let acc : Array[O] = []
      let mut current = input
      let mut i = 0
      let mut stopped = false
      while i < max && !stopped {
        match inner(current) {
          Ok(out, rest) => {
            acc.push(out)
            i = i + 1
            let zero_width = Input::input_len(rest) == Input::input_len(current)
            current = rest
            if zero_width {
              stopped = true
            }
          }
          Err(err) =>
            if i < min {
              return Err(
                ParseError::new(
                  Count,
                  err.position,
                  "expected at least " + min.to_string() + " matches",
                ),
              )
            } else {
              stopped = true
            }
          Incomplete(needed) => return Incomplete(needed)
        }
      }
      if i < min {
        Err(
          ParseError::new(
            Count,
            Input::input_position(input),
            "expected at least " + min.to_string() + " matches",
          ),
        )
      } else {
        Ok(acc, current)
      }
    }
  }
}
