// A worked example: a small expression language parsed with `mom`.
//
// Grammar (whitespace between tokens is skipped by the `token` wrapper):
//
//   expr   := term (('+' | '-') term)*
//   term   := factor (('*' | '/') factor)*
//   factor := number | '(' expr ')' | '-' factor
//   number := [0-9]+ ('.' [0-9]+)?
//
// This is the classic recursive-descent shape: precedence is encoded by
// layering the grammar, and left associativity comes from folding the repeated
// `(operator, operand)` pairs.
//
// The example doubles as the text-parsing demonstration: inputs are
// `StringView`s, so the very same combinators used for bytes also handle prose
// and source code.

///|
/// The abstract syntax tree produced by the parser.
#derive(Debug, Eq)
pub(all) enum Expr {
  Num(Double)
  Neg(Expr)
  Bin(Op, Expr, Expr)
}

///|
/// Binary operators.
#derive(Debug, Eq)
pub(all) enum Op {
  Add
  Sub
  Mul
  Div
}

///|
pub impl Show for Op with fn to_string(self : Op) -> String {
  match self {
    Add => "+"
    Sub => "-"
    Mul => "*"
    Div => "/"
  }
}

///|
/// Evaluate the AST.
pub fn Expr::eval(self : Expr) -> Double {
  match self {
    Num(value) => value
    Neg(inner) => 0.0 - inner.eval()
    Bin(op, lhs, rhs) => {
      let l = lhs.eval()
      let r = rhs.eval()
      match op {
        Add => l + r
        Sub => l - r
        Mul => l * r
        Div => if r == 0.0 { 0.0 } else { l / r }
      }
    }
  }
}

///|
pub impl Show for Expr with fn to_string(self : Expr) -> String {
  match self {
    Num(value) =>
      if value == value.floor() && value.abs() < 1.0e15 {
        value.to_int().to_string()
      } else {
        value.to_string()
      }
    Neg(inner) => "-" + Show::to_string(inner)
    Bin(op, lhs, rhs) =>
      "(" +
      Show::to_string(lhs) +
      " " +
      Show::to_string(op) +
      " " +
      Show::to_string(rhs) +
      ")"
  }
}

///|
/// `true` for ASCII digits.
fn is_digit(code : Int32) -> Bool {
  code >= 0x30 && code <= 0x39
}

///|
/// `true` for the whitespace characters accepted between tokens.
fn is_space(code : Int32) -> Bool {
  code == 0x20 || code == 0x09 || code == 0x0a || code == 0x0d
}

///|
/// Skip inline whitespace.
pub fn ws() -> @mom.Parser[StringView, Unit] {
  @mom.ignore(@mom.take_while(is_space))
}

///|
/// Run `inner` with surrounding whitespace skipped.
pub fn[O] token(
  inner : @mom.Parser[StringView, O],
) -> @mom.Parser[StringView, O] {
  @mom.terminated(@mom.preceded(ws(), inner), ws())
}

///|
/// Match the literal text `literal`, ignoring surrounding whitespace.
pub fn keyword(literal : String) -> @mom.Parser[StringView, Unit] {
  token(@mom.tag(literal.exact_view()))
}

///|
/// Convert a run of ASCII digits into a `Double`.
pub fn parse_digits(text : String) -> Double {
  let mut value : Double = 0.0
  for ch in text.to_array() {
    value = value * 10.0 + (ch.to_int() - 0x30).to_double()
  }
  value
}

///|
/// `10^n` as a `Double`.
fn pow10(n : Int32) -> Double {
  let mut result : Double = 1.0
  let mut i = 0
  while i < n {
    result = result * 10.0
    i = i + 1
  }
  result
}

///|
/// `number := [0-9]+ ('.' [0-9]+)?`
///
/// The integer part is committed before the fraction is attempted, so a lone
/// trailing "." still yields the integer value.
pub fn number() -> @mom.Parser[StringView, Expr] {
  fn(input) {
    match @mom.take_while1(is_digit, "expected a number")(input) {
      @mom.Ok(whole, rest) => {
        let int_value = parse_digits(whole.to_owned())
        match fraction()(rest) {
          @mom.Ok(fraction_value, after) =>
            @mom.Ok(Expr::Num(int_value + fraction_value), after)
          @mom.Err(_) =>
            // No usable fraction: the integer alone is a number.
            @mom.Ok(Expr::Num(int_value), rest)
          @mom.Incomplete(needed) => @mom.Incomplete(needed)
        }
      }
      @mom.Err(err) => @mom.Err(err)
      @mom.Incomplete(needed) => @mom.Incomplete(needed)
    }
  }
}

///|
/// The optional fractional part of a number, as a value in `[0, 1)`.
fn fraction() -> @mom.Parser[StringView, Double] {
  fn(input) {
    match @mom.tag(".".exact_view())(input) {
      @mom.Ok(_, after_dot) =>
        match
          @mom.take_while1(is_digit, "expected fractional digits")(after_dot) {
          @mom.Ok(digits, after) => {
            let text = digits.to_owned()
            @mom.Ok(parse_digits(text) / pow10(text.to_array().length()), after)
          }
          @mom.Err(err) => @mom.Err(err)
          @mom.Incomplete(needed) => @mom.Incomplete(needed)
        }
      @mom.Err(err) => @mom.Err(err)
      @mom.Incomplete(needed) => @mom.Incomplete(needed)
    }
  }
}

///|
/// `factor := number | '(' expr ')' | '-' factor`
pub fn factor() -> @mom.Parser[StringView, Expr] {
  fn(input) {
    let parenthesised : @mom.Parser[StringView, Expr] = @mom.delimited(
      keyword("("),
      fn(inner) { expr()(inner) },
      keyword(")"),
    )
    let negated : @mom.Parser[StringView, Expr] = @mom.map(
      @mom.preceded(keyword("-"), factor()),
      fn(inner) { Expr::Neg(inner) },
    )
    @mom.alt(token(number()), @mom.alt(parenthesised, negated))(input)
  }
}

///|
/// `term := factor (('*' | '/') factor)*`
pub fn term() -> @mom.Parser[StringView, Expr] {
  fn(input) {
    let multiply : @mom.Parser[StringView, Op] = @mom.map(keyword("*"), fn(_u) {
      Op::Mul
    })
    let divide : @mom.Parser[StringView, Op] = @mom.map(keyword("/"), fn(_u) {
      Op::Div
    })
    let operator : @mom.Parser[StringView, Op] = @mom.alt(multiply, divide)
    match factor()(input) {
      @mom.Ok(first, rest) =>
        fold_binary(@mom.pair(operator, factor()), first, rest)
      @mom.Err(err) => @mom.Err(err)
      @mom.Incomplete(needed) => @mom.Incomplete(needed)
    }
  }
}

///|
/// `expr := term (('+' | '-') term)*`
pub fn expr() -> @mom.Parser[StringView, Expr] {
  fn(input) {
    let add : @mom.Parser[StringView, Op] = @mom.map(keyword("+"), fn(_u) {
      Op::Add
    })
    let subtract : @mom.Parser[StringView, Op] = @mom.map(keyword("-"), fn(_u) {
      Op::Sub
    })
    let operator : @mom.Parser[StringView, Op] = @mom.alt(add, subtract)
    match term()(input) {
      @mom.Ok(first, rest) =>
        fold_binary(@mom.pair(operator, term()), first, rest)
      @mom.Err(err) => @mom.Err(err)
      @mom.Incomplete(needed) => @mom.Incomplete(needed)
    }
  }
}

///|
/// Fold `(operator, operand)` repetitions left-associatively onto `lhs`.
fn fold_binary(
  step : @mom.Parser[StringView, (Op, Expr)],
  lhs : Expr,
  input : StringView,
) -> @mom.IResult[StringView, Expr] {
  @mom.fold_many0(step, lhs, fn(acc, pair) {
    let (op, rhs) = pair
    Expr::Bin(op, acc, rhs)
  })(input)
}

///|
/// The complete expression parser, requiring that all input is consumed.
pub fn expression() -> @mom.Parser[StringView, Expr] {
  @mom.terminated(expr(), @mom.eof())
}

///|
/// Parse and evaluate a source string.
pub fn evaluate(source : String) -> Result[Double, String] {
  match expression()(source) {
    @mom.Ok(value, _rest) => Result::Ok(value.eval())
    @mom.Err(err) => Result::Err(Show::to_string(err))
    @mom.Incomplete(needed) =>
      Result::Err(
        "incomplete input: needed " + needed.to_string() + " more unit(s)",
      )
  }
}
