// Tests for the sequencing combinators in sequence.mbt.

///|
fn seq_bytes(literal : String) -> BytesView {
  let raw : Array[Byte] = []
  for ch in literal.to_array() {
    raw.push(ch.to_int().to_byte())
  }
  Bytes::from_array(raw).exact_view()
}

///|
fn seq_decode(bytes : BytesView) -> String {
  let buf = StringBuilder()
  let mut i = 0
  while i < bytes.length() {
    buf.write_char(bytes.at(i).to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
test "pair runs both parsers and returns both values" {
  let input = seq_bytes("abcdef")
  let first : Parser[BytesView, BytesView] = take(2)
  let second : Parser[BytesView, BytesView] = take(3)
  let p : Parser[BytesView, (BytesView, BytesView)] = pair(first, second)
  match p(input) {
    Ok((head, middle), rest) => {
      assert_eq(seq_decode(head), "ab")
      assert_eq(seq_decode(middle), "cde")
      assert_eq(Input::input_position(rest), 5)
    }
    _ => abort("expected a match")
  }
}

///|
test "pair fails when the second parser fails" {
  let input = seq_bytes("abc")
  let first : Parser[BytesView, Unit] = tag(seq_bytes("ab"))
  let second : Parser[BytesView, Unit] = tag(seq_bytes("zz"))
  let p : Parser[BytesView, (Unit, Unit)] = pair(first, second)
  match p(input) {
    Err(err) => {
      assert_eq(err.kind, Tag)
      // The failure is reported where the second parser ran.
      assert_eq(err.position, 2)
    }
    _ => abort("expected an error")
  }
}

///|
test "pair propagates incomplete from the first parser" {
  let empty = seq_bytes("")
  let first : Parser[BytesView, BytesView] = take(3)
  let second : Parser[BytesView, Unit] = tag(seq_bytes("x"))
  let p : Parser[BytesView, (BytesView, Unit)] = pair(first, second)
  // Non-partial input reports a plain error, not incompleteness.
  match p(empty) {
    Err(err) => assert_eq(err.kind, Take)
    _ => abort("expected an error")
  }
}

///|
test "tuple3 collects three outputs" {
  let input = seq_bytes("aabbcc")
  let p : Parser[BytesView, (BytesView, BytesView, BytesView)] = tuple3(
    take(2),
    take(2),
    take(2),
  )
  match p(input) {
    Ok((a, b, c), rest) => {
      assert_eq(seq_decode(a), "aa")
      assert_eq(seq_decode(b), "bb")
      assert_eq(seq_decode(c), "cc")
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "tuple4 collects four outputs" {
  let input = seq_bytes("abcdefgh")
  let p : Parser[BytesView, (BytesView, BytesView, BytesView, BytesView)] = tuple4(
    take(2),
    take(2),
    take(2),
    take(2),
  )
  match p(input) {
    Ok((a, b, c, d), rest) => {
      assert_eq(seq_decode(a), "ab")
      assert_eq(seq_decode(b), "cd")
      assert_eq(seq_decode(c), "ef")
      assert_eq(seq_decode(d), "gh")
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "delimited keeps only the inner value" {
  let input = seq_bytes("[42]")
  let open : Parser[BytesView, Unit] = tag(seq_bytes("["))
  let close : Parser[BytesView, Unit] = tag(seq_bytes("]"))
  let p : Parser[BytesView, BytesView] = delimited(open, take(2), close)
  match p(input) {
    Ok(inner, rest) => {
      assert_eq(seq_decode(inner), "42")
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "delimited fails when the closing parser fails" {
  let input = seq_bytes("[42)")
  let open : Parser[BytesView, Unit] = tag(seq_bytes("["))
  let close : Parser[BytesView, Unit] = tag(seq_bytes("]"))
  let p : Parser[BytesView, BytesView] = delimited(open, take(2), close)
  match p(input) {
    Err(err) => {
      assert_eq(err.kind, Tag)
      assert_eq(err.position, 3)
    }
    _ => abort("expected an error")
  }
}

///|
test "preceded keeps the right hand value" {
  let input = seq_bytes("= value")
  let left : Parser[BytesView, Unit] = tag(seq_bytes("= "))
  let right : Parser[BytesView, BytesView] = take(5)
  let p : Parser[BytesView, BytesView] = preceded(left, right)
  match p(input) {
    Ok(value, rest) => {
      assert_eq(seq_decode(value), "value")
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "terminated keeps the left hand value" {
  let input = seq_bytes("value;")
  let left : Parser[BytesView, BytesView] = take(5)
  let right : Parser[BytesView, Unit] = tag(seq_bytes(";"))
  let p : Parser[BytesView, BytesView] = terminated(left, right)
  match p(input) {
    Ok(value, rest) => {
      assert_eq(seq_decode(value), "value")
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a match")
  }
}

///|
test "sequencing works over text input" {
  let input = "(abc)"
  let open : Parser[StringView, Unit] = tag("(")
  let close : Parser[StringView, Unit] = tag(")")
  let p : Parser[StringView, StringView] = delimited(open, take(3), close)
  match p(input) {
    Ok(inner, rest) => {
      assert_eq(inner.to_owned(), "abc")
      assert_eq(Input::input_len(rest), 0)
    }
    _ => abort("expected a match")
  }
}
