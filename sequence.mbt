// Sequencing combinators.
//
// These run several parsers one after another, threading the remaining input
// from each stage into the next, and combine their outputs into a tuple.

///|
/// Run `first` then `second`, producing both outputs as a pair.
///
/// If `first` succeeds but `second` fails, the whole parser fails: `pair` is
/// sequential, not backtracking. Use `alt` to try an alternative branch.
pub fn[I, A, B] pair(
  first : Parser[I, A],
  second : Parser[I, B],
) -> Parser[I, (A, B)] {
  fn(input) {
    match first(input) {
      Ok(a, rest) =>
        match second(rest) {
          Ok(b, after) => Ok((a, b), after)
          Err(err) => Err(err)
          Incomplete(needed) => Incomplete(needed)
        }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Run three parsers in sequence and produce their outputs as a triple.
pub fn[I, A, B, C] tuple3(
  p1 : Parser[I, A],
  p2 : Parser[I, B],
  p3 : Parser[I, C],
) -> Parser[I, (A, B, C)] {
  fn(input) {
    match p1(input) {
      Ok(a, r1) =>
        match p2(r1) {
          Ok(b, r2) =>
            match p3(r2) {
              Ok(c, r3) => Ok((a, b, c), r3)
              Err(err) => Err(err)
              Incomplete(needed) => Incomplete(needed)
            }
          Err(err) => Err(err)
          Incomplete(needed) => Incomplete(needed)
        }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Run four parsers in sequence and produce their outputs as a 4-tuple.
pub fn[I, A, B, C, D] tuple4(
  p1 : Parser[I, A],
  p2 : Parser[I, B],
  p3 : Parser[I, C],
  p4 : Parser[I, D],
) -> Parser[I, (A, B, C, D)] {
  fn(input) {
    match p1(input) {
      Ok(a, r1) =>
        match p2(r1) {
          Ok(b, r2) =>
            match p3(r2) {
              Ok(c, r3) =>
                match p4(r3) {
                  Ok(d, r4) => Ok((a, b, c, d), r4)
                  Err(err) => Err(err)
                  Incomplete(needed) => Incomplete(needed)
                }
              Err(err) => Err(err)
              Incomplete(needed) => Incomplete(needed)
            }
          Err(err) => Err(err)
          Incomplete(needed) => Incomplete(needed)
        }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Run `inner` between `open` and `close`, keeping only `inner`'s output.
/// This is the classic "delimited value" shape used by text grammars.
pub fn[I, O, X] delimited(
  open : Parser[I, X],
  inner : Parser[I, O],
  close : Parser[I, X],
) -> Parser[I, O] {
  fn(input) {
    match open(input) {
      Ok(_, r1) =>
        match inner(r1) {
          Ok(value, r2) =>
            match close(r2) {
              Ok(_, r3) => Ok(value, r3)
              Err(err) => Err(err)
              Incomplete(needed) => Incomplete(needed)
            }
          Err(err) => Err(err)
          Incomplete(needed) => Incomplete(needed)
        }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Run `left` then `right`, keeping only `right`'s output (`left` is typically
/// a separator or a prefix word).
pub fn[I, A, B] preceded(
  left : Parser[I, A],
  right : Parser[I, B],
) -> Parser[I, B] {
  fn(input) {
    match left(input) {
      Ok(_, rest) =>
        match right(rest) {
          Ok(b, after) => Ok(b, after)
          Err(err) => Err(err)
          Incomplete(needed) => Incomplete(needed)
        }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Run `left` then `right`, keeping only `left`'s output.
pub fn[I, A, B] terminated(
  left : Parser[I, A],
  right : Parser[I, B],
) -> Parser[I, A] {
  fn(input) {
    match left(input) {
      Ok(a, rest) =>
        match right(rest) {
          Ok(_, after) => Ok(a, after)
          Err(err) => Err(err)
          Incomplete(needed) => Incomplete(needed)
        }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}
