# Project guide

`mom` is a MoonBit port of the nom parser combinator library. This file
summarises the conventions that keep the codebase consistent.

## Layout

| Path | Contents |
| --- | --- |
| `core.mbt` | `IResult`, `ParseError`, `ErrorKind` |
| `input.mbt` | the `Input` trait and its `BytesView` / `StringView` impls |
| `basic.mbt` | atomic recognisers (`tag`, `take`, `satisfy`, ...) |
| `sequence.mbt` | sequencing (`pair`, `delimited`, ...) |
| `branch.mbt` | alternatives and transformations (`alt`, `map`, `opt`, ...) |
| `repeat.mbt` | repetition (`many0`, `separated_list0`, `fold_many0`, ...) |
| `binary.mbt` | endian-aware integer and float readers, `eof` |
| `stream.mbt` | `PartialView`, `StreamParser`, `run_stream` |
| `examples/` | binary protocol, expression grammar, INI config and README snippet demos |
| `cmd/mom/` | runnable command-line demo |
| `README.md` | Chinese usage guide; `README.mbt.md` is the English literate doc |
| `LICENSE` | MIT license with nom attribution |
| `plan.md` | project proposal and development direction |
| `.github/workflows/stable_check.yml` | CI checks across Linux, macOS and Windows |

Each source file has a matching `*_wbtest.mbt` with whitebox tests.

## Conventions

* MoonBit blocks are separated by `///|`.
* Every parser is `(I) -> IResult[I, O]`; combinators are plain functions that
  take and return parsers, so a parser can be a bare closure.
* `Input` trait methods are prefixed `input_` and called explicitly
  (`Input::input_len(x)`): `extend` cannot promote methods for types defined in
  another package.
* Run `moon fmt`, then `moon check --deny-warn`, then `moon test --target all`
  before committing. `moon info` refreshes the `.mbti` interfaces.
* Test helper functions that build inputs live next to their tests; see the
  `bytes_view` / `decode` helpers in `basic_wbtest.mbt` for the pattern.
