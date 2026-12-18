# mom — a nom-style parser combinator library for MoonBit

`mom` is a MoonBit re-implementation of the design behind
[nom](https://github.com/rust-bakery/nom): parsing is expressed by composing
small parser functions rather than by writing a bespoke tokenizer. The same
combinators work over binary data (`BytesView`), text (`StringView`) and
incremental streams, so protocol decoders, file-format readers and small DSLs
share one vocabulary.

```moonbit nocheck
// Parsers are plain functions, so combinators just take and return them.
///|
let word : @mom.Parser[StringView, StringView] = @mom.take_while1(
  is_letter, "expected a word",
)

// Sequencing keeps the left value and enforces end of input.

///|
let line : @mom.Parser[StringView, StringView] = @mom.terminated(
  word,
  @mom.eof(),
)
```

```moonbit nocheck
// Binary framing: a u16 little-endian length followed by that many bytes,
// decoded into a record.
///|
let record : @mom.Parser[BytesView, (Int32, BytesView)] = @mom.pair(
  @mom.u8(),
  @mom.length_data(@mom.le_u16()),
)
```

## Design

A parser is just a function:

```moonbit nocheck
///|
pub type Parser[I, O] = (I) -> IResult[I, O]
```

`IResult` has three cases, mirroring nom's semantics:

| Result | Meaning |
| --- | --- |
| `Ok(out, rest)` | The parser consumed a prefix and produced `out`; `rest` is the unconsumed tail. |
| `Err(err)` | A recoverable failure. `alt` may backtrack and try another branch. |
| `Incomplete(needed)` | The input was insufficient. `needed` is how many more units are required (`0` means unknown). |

Recoverable errors carry a `ParseError` with an `ErrorKind`, an absolute
`position` and a `message`, so failures stay inspectable instead of collapsing
into strings.

Inputs implement the `Input` trait, which is defined in terms of *units*: a byte
for `BytesView`, a UTF-16 code unit for `StringView`. That keeps unit indices,
slice offsets and error positions consistent across both input types, and lets
`PartialView[I]` wrap either one for streaming.

## Combinators

### Atomic `mom/basic`

| Combinator | Description |
| --- | --- |
| `tag(literal)` | Match and consume a literal, producing `()`. |
| `tag_value(literal)` | Match a literal and return the matched slice. |
| `take(n)` | Consume exactly `n` units and return them. |
| `rest()` | Consume everything and return it. |
| `any_unit()`, `satisfy(pred, msg)`, `unit(code, msg)`, `one_of(set, msg)` | Single-unit recognisers. |
| `take_while(pred)`, `take_while1(pred, msg)` | Consume a run of units. |
| `take_until(literal)` | Consume up to (not including) a literal. |
| `ignore(p)` | Run `p` and discard its output. |

### Sequencing `mom/sequence`

| Combinator | Description |
| --- | --- |
| `pair(p1, p2)`, `tuple3`, `tuple4` | Run parsers in order, collecting outputs. |
| `delimited(open, inner, close)` | Keep only the inner value of a bracketed construct. |
| `preceded(left, right)`, `terminated(left, right)` | Keep one side of a pair. |

### Branching `mom/branch`

| Combinator | Description |
| --- | --- |
| `alt(p1, p2)`, `alt3`, `alt_choice(array)` | Ordered choice with backtracking. |
| `map(p, f)` | Transform the output, possibly changing its type. |
| `verify(p, pred)` | Reject an output that fails a predicate. |
| `opt(p)`, `cond(bool, p, default)` | Optional and conditionally enabled parsers. |
| `to_std_result(p)`, `nothing(kind, msg)` | Bridge to `Result` and to explicit failure. |

`alt` retries each branch against the *original* input, and an `Incomplete`
result from a branch stops the search instead of falling through: the missing
input might still decide that branch.

### Repetition `mom/repeat`

| Combinator | Description |
| --- | --- |
| `many0(p)`, `many1(p)` | Zero-or-more and one-or-more repetition. |
| `count(n, p)` | Exactly `n` matches. |
| `separated_list0(sep, p)`, `separated_list1(sep, p)` | Delimited lists. |
| `fold_many0(p, init, f)`, `fold_many1(p, init, f)` | Accumulate while matching. |

Every repetition checks that the inner parser actually consumed input; a
zero-width success stops the loop, so `many0(take(0))` terminates instead of
spinning forever.

### Binary data `mom/binary`

Fixed-width readers for `BytesView` (generic over any `Input`):

| Combinator | Description |
| --- | --- |
| `u8()` | One unsigned byte. |
| `be_u16`/`le_u16`, `be_u24`/`le_u24`, `be_u32`/`le_u32`, `be_u64`/`le_u64` | Unsigned integers. |
| `be_i16`/`le_i16`, `be_i24`, `be_i32`/`le_i32`, `be_i64` | Signed integers, sign-extended. |
| `be_f32`/`le_f32`, `be_f64`/`le_f64` | IEEE-754 floats and doubles. |
| `length_data(len_parser)`, `length_prefixed()` | Length-delimited payloads. |
| `skip(n)`, `eof()` | Padding and stream termination. |

Multi-byte readers accumulate in `UInt64`, so wide values never depend on
intermediate signed arithmetic, and `f32` decoding unpacks sign, exponent and
mantissa explicitly — subnormals, infinities and NaN included.

### Incremental parsing `mom/stream`

Streaming parsers are written as `Parser[PartialView[I], O]`; because
`PartialView[I]` implements `Input`, every combinator above accepts them
unchanged.

```moonbit nocheck
let parser : @mom.Parser[@mom.PartialView[BytesView], Unit] = ...
let stream = @mom.StreamParser::new(parser, empty_view)
match stream.feed(Some(chunk)) {
  @mom.Done(value) => ... // finished
  @mom.Need(n) => ...     // needs at least n more units
  @mom.Failed(err) => ... // failed for good
}
```

`StreamParser` buffers the unconsumed tail, so a partially parsed document never
restarts. Declaring `complete=true` clears the partial flag, at which point
parsers report their own precise error rather than asking for more input.
`run_stream(parser, initial, chunks)` drives this over a chunk array.

## Examples

* `examples/protocol` — a framed binary wire protocol (magic, version, flags,
  request id, then `ping` / `text` / `metric` bodies), with encoders so tests
  build wire bytes instead of hand-written hex.
* `examples/expr` — an arithmetic expression language with precedence,
  parentheses, unary minus and decimals, parsed over `StringView` and evaluated.

## Build and test

```bash
moon check --deny-warn
moon fmt
moon test --target all
```

The library is backend-agnostic: the test suite runs on `wasm`, `wasm-gc`, `js`
and `native`.

## License

MIT. `mom` is a re-implementation of the design of
[nom](https://github.com/rust-bakery/nom), which is likewise MIT licensed.
