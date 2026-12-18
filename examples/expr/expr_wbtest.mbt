// Tests for the expression example.

///|
fn eval_ok(source : String) -> Double {
  match evaluate(source) {
    Result::Ok(value) => value
    Result::Err(err) => abort(err)
  }
}

///|
test "single number" {
  assert_eq(eval_ok("42"), 42.0)
}

///|
test "decimal number" {
  assert_eq(eval_ok("3.5"), 3.5)
}

///|
test "addition is left associative" {
  // 1 + 2 + 3 parses as ((1 + 2) + 3).
  assert_eq(eval_ok("1 + 2 + 3"), 6.0)
}

///|
test "multiplication binds tighter than addition" {
  assert_eq(eval_ok("2 + 3 * 4"), 14.0)
}

///|
test "parentheses override precedence" {
  assert_eq(eval_ok("(2 + 3) * 4"), 20.0)
}

///|
test "subtraction and division" {
  assert_eq(eval_ok("10 - 2 - 3"), 5.0)
  assert_eq(eval_ok("24 / 4 / 2"), 3.0)
}

///|
test "unary minus" {
  assert_eq(eval_ok("-5"), 0.0 - 5.0)
  assert_eq(eval_ok("-(2 + 3)"), 0.0 - 5.0)
}

///|
test "whitespace is insignificant" {
  assert_eq(eval_ok("  1+2 *3  "), 7.0)
}

///|
test "deeply nested expressions" {
  assert_eq(eval_ok("((((1 + 2))))"), 3.0)
}

///|
test "the AST is inspectable" {
  match expression()("1 + 2 * 3") {
    @mom.Ok(ast, rest) => {
      assert_eq(rest.length(), 0)
      // Shape check: the root must be an addition whose right operand is a
      // multiplication.
      match ast {
        Bin(Add, Num(1.0), rhs) =>
          match rhs {
            Bin(Mul, Num(2.0), Num(3.0)) => ()
            _ => abort("expected 2 * 3 on the right")
          }
        _ => abort("expected a top-level addition")
      }
    }
    @mom.Err(err) => abort(Show::to_string(err))
    @mom.Incomplete(needed) =>
      abort("unexpected incomplete " + needed.to_string())
  }
}

///|
test "trailing garbage is rejected" {
  match evaluate("1 + 2 x") {
    Result::Err(err) => assert_true(err.contains("eof"))
    Result::Ok(_) => abort("expected a rejection")
  }
}

///|
test "missing operand reports a position" {
  // `fold_many0` does not backtrack a separator it already consumed, so "1 +"
  // leaves the "+" unconsumed and the trailing `eof` rejects it at offset 2.
  match expression()("1 +") {
    @mom.Err(err) => {
      assert_eq(err.kind, @mom.Eof)
      assert_eq(err.position, 2)
    }
    _ => abort("expected an error")
  }
}

///|
test "empty input fails" {
  match evaluate("") {
    Result::Err(_) => ()
    Result::Ok(_) => abort("expected a rejection")
  }
}

///|
test "the AST prints back in fully parenthesised form" {
  match evaluate("1 + 2 * 3") {
    Result::Ok(value) => assert_eq(value, 7.0)
    Result::Err(err) => abort(err)
  }
  match expression()("1 + 2 * 3") {
    @mom.Ok(ast, _) => {
      let text = Show::to_string(ast)
      assert_eq(text, "(1 + (2 * 3))")
    }
    _ => abort("expected an AST")
  }
}
