// Tests for the partial-input branches of the binary readers.
//
// The readers are generic over `Input`, so the same code paths that return
// `Incomplete` in streaming mode are exercised here with `PartialView` instead
// of waiting for a real socket.

///|
fn partial(raw : Array[Int32], still_growing : Bool) -> PartialView[BytesView] {
  let bytes : Array[Byte] = []
  for code in raw {
    bytes.push(code.to_byte())
  }
  PartialView::new(Bytes::from_array(bytes).exact_view(), still_growing)
}

///|
test "u8 asks for one more byte on a partial empty buffer" {
  match u8()(partial([], true)) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "be_u16 asks for the missing bytes" {
  match be_u16()(partial([0x12], true)) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "be_u24 asks for the missing bytes" {
  match be_u24()(partial([0x01, 0x02], true)) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "be_u32 asks for four bytes on an empty partial buffer" {
  match be_u32()(partial([], true)) {
    Incomplete(needed) => assert_eq(needed, 4)
    _ => abort("expected an incomplete result")
  }
}

///|
test "be_u64 asks for eight bytes on an empty partial buffer" {
  match be_u64()(partial([], true)) {
    Incomplete(needed) => assert_eq(needed, 8)
    _ => abort("expected an incomplete result")
  }
}

///|
test "le_u16 and le_u32 also report incompleteness" {
  match le_u16()(partial([], true)) {
    Incomplete(needed) => assert_eq(needed, 2)
    _ => abort("expected an incomplete result")
  }
  match le_u32()(partial([0x00], true)) {
    Incomplete(needed) => assert_eq(needed, 3)
    _ => abort("expected an incomplete result")
  }
}

///|
test "le_u24 and le_u64 cover their partial branches" {
  match le_u24()(partial([], true)) {
    Incomplete(needed) => assert_eq(needed, 3)
    _ => abort("expected an incomplete result")
  }
  match le_u64()(partial([0x00, 0x01], true)) {
    Incomplete(needed) => assert_eq(needed, 6)
    _ => abort("expected an incomplete result")
  }
}

///|
test "float readers report incompleteness" {
  match be_f32()(partial([], true)) {
    Incomplete(needed) => assert_eq(needed, 4)
    _ => abort("expected an incomplete result")
  }
  match be_f64()(partial([], true)) {
    Incomplete(needed) => assert_eq(needed, 8)
    _ => abort("expected an incomplete result")
  }
}

///|
test "length_data reports incompleteness for a short payload" {
  // A 16-bit length says 4 bytes, but only 2 arrive.
  match length_data(le_u16())(partial([0x04, 0x00, 0xaa, 0xbb], true)) {
    Incomplete(needed) => assert_eq(needed, 2)
    _ => abort("expected an incomplete result")
  }
}

///|
test "length_data rejects a negative length" {
  // A signed-style negative length is refused rather than slicing backwards.
  match
    length_data(map(le_u16(), fn(raw) { raw - 65536 }))(
      partial([0x01, 0x00], false),
    ) {
    Err(err) => assert_eq(err.kind, Length)
    _ => abort("expected a length error")
  }
}

///|
test "skip reports incompleteness" {
  match skip(5)(partial([0x00], true)) {
    Incomplete(needed) => assert_eq(needed, 4)
    _ => abort("expected an incomplete result")
  }
}

///|
test "eof asks for a feed when the buffer could still grow" {
  // An empty partial buffer is not proof that the stream ended.
  match eof()(partial([], true)) {
    Incomplete(needed) => assert_eq(needed, 1)
    _ => abort("expected an incomplete result")
  }
}

///|
test "length_prefixed reports incompleteness" {
  match length_prefixed()(partial([0x04, 0x00, 0x00, 0x00, 0xaa], true)) {
    Incomplete(needed) => assert_eq(needed, 3)
    _ => abort("expected an incomplete result")
  }
}
