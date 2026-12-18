// Input abstraction.
//
// A parser is generic over the input it consumes. `Input` exposes exactly the
// operations the combinators need, so the same combinator code works over
// `BytesView`, `StringView` and the incremental `PartialInput` wrapper.
//
// Trait methods carry the `input_` prefix: `extend` cannot promote methods for
// types defined in another package, so combinators call the trait methods
// explicitly (`Input::input_len(x)`).

///|
/// Operations that every parser input must support.
///
/// The trait intentionally works in terms of *units*: for `BytesView` a unit is
/// a byte, for `StringView` a unit is a UTF-16 code unit. Offsets reported by
/// `input_position` therefore match the indices accepted by `input_at`.
pub trait Input {
  /// Number of units left in this input.
  fn input_len(Self) -> Int32
  /// Absolute offset of the first unit of this input inside the buffer it was
  /// sliced from. Used to report error positions.
  fn input_position(Self) -> Int32
  /// `true` if the input can still be extended by a future feed.
  fn input_is_partial(Self) -> Bool
  /// Drop the first `n` units.
  fn input_drop(Self, n : Int32) -> Self
  /// Keep the first `n` units.
  fn input_take(Self, n : Int32) -> Self
  /// Integer value of the unit at index `i`.
  fn input_at(Self, i : Int32) -> Int32
  /// Compare the whole of `self` against `other`. Used by `tag` to match a
  /// literal without copying.
  fn input_equal(Self, Self) -> Bool
  /// Concatenate two inputs into one. This copies and is only used when a
  /// streaming buffer has to grow.
  fn input_concat(Self, Self) -> Self
}

///|
pub impl Input for BytesView with fn input_len(self : BytesView) -> Int32 {
  self.length()
}

///|
pub impl Input for BytesView with fn input_position(self : BytesView) -> Int32 {
  self.start_offset()
}

///|
pub impl Input for BytesView with fn input_is_partial(_self : BytesView) -> Bool {
  false
}

///|
pub impl Input for BytesView with fn input_drop(self : BytesView, n : Int32) -> BytesView {
  self.exact_view(start=n)
}

///|
pub impl Input for BytesView with fn input_take(self : BytesView, n : Int32) -> BytesView {
  self.exact_view(end=n)
}

///|
pub impl Input for BytesView with fn input_at(self : BytesView, i : Int32) -> Int32 {
  self.at(i).to_int()
}

///|
pub impl Input for BytesView with fn input_equal(
  self : BytesView,
  other : BytesView,
) -> Bool {
  self.equal(other)
}

///|
pub impl Input for BytesView with fn input_concat(
  self : BytesView,
  other : BytesView,
) -> BytesView {
  Bytes::add(self.to_owned(), other.to_owned()).exact_view()
}

///|
pub impl Input for StringView with fn input_len(self : StringView) -> Int32 {
  // Count UTF-16 code units so that unit indices line up with `input_at`.
  self.code_units().length()
}

///|
pub impl Input for StringView with fn input_position(self : StringView) -> Int32 {
  self.start_offset()
}

///|
pub impl Input for StringView with fn input_is_partial(_self : StringView) -> Bool {
  false
}

///|
pub impl Input for StringView with fn input_drop(self : StringView, n : Int32) -> StringView {
  self.exact_view(start=n)
}

///|
pub impl Input for StringView with fn input_take(self : StringView, n : Int32) -> StringView {
  self.exact_view(end=n)
}

///|
pub impl Input for StringView with fn input_at(self : StringView, i : Int32) -> Int32 {
  self.at(i).to_int()
}

///|
pub impl Input for StringView with fn input_equal(
  self : StringView,
  other : StringView,
) -> Bool {
  self.equal(other)
}

///|
pub impl Input for StringView with fn input_concat(
  self : StringView,
  other : StringView,
) -> StringView {
  StringView::add(self, other)
}
