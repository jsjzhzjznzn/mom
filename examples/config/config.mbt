// A worked example: an INI-style configuration file parser built from `mom`
// combinators.
//
// Grammar (one line at a time, split on '\n'):
//
//   line    := blank | comment | section | entry
//   blank   := hspace*
//   comment := (';' | '#') anything
//   section := '[' name ']' trailing
//   entry   := key '=' value trailing
//   trailing := hspace* ((';' | '#') anything)?
//
// The stream-level parser first splits the input into lines with `take_until`,
// then parses each complete line with ordinary `StringView` combinators. That
// keeps incremental parsing simple: a partial line simply asks for another
// chunk, and a parse error on a line is rebased to its absolute offset in the
// whole document.

///|
/// A typed configuration value.
#derive(Debug, Eq)
pub(all) enum ConfigValue {
  Text(String)
  Int(Int32)
  Float(Double)
  Bool(Bool)
}

///|
/// One key/value pair together with the section it belongs to.
#derive(Debug, Eq)
pub struct Entry {
  section : String
  key : String
  value : ConfigValue
}

///|
/// A parsed configuration document.
#derive(Debug, Eq)
pub struct Config {
  entries : Array[Entry]
}

///|
/// Look up the last value assigned to `key` under `section`.
/// An empty `section` refers to keys declared before any section header.
pub fn Config::get(
  self : Config,
  section : String,
  key : String,
) -> ConfigValue? {
  let mut found : ConfigValue? = None
  for entry in self.entries {
    if entry.section == section && entry.key == key {
      found = Some(entry.value)
    }
  }
  found
}

///|
/// A parsed line, before it is folded into a `Config`.
priv enum Line {
  Blank
  Section(String)
  Entry(String, ConfigValue)
}

///|
/// `true` for horizontal whitespace.
fn is_hspace(code : Int32) -> Bool {
  code == 0x20 || code == 0x09 || code == 0x0d
}

///|
/// `true` for the first character of a key or section name.
fn is_name_start(code : Int32) -> Bool {
  (code >= 0x41 && code <= 0x5a) ||
  (code >= 0x61 && code <= 0x7a) ||
  code == 0x5f
}

///|
/// `true` for characters allowed inside a key or section name.
fn is_name_char(code : Int32) -> Bool {
  is_name_start(code) ||
  (code >= 0x30 && code <= 0x39) ||
  code == 0x2d ||
  code == 0x2e
}

///|
/// The text of a section name or a key.
fn name() -> @mom.Parser[StringView, String] {
  @mom.map(
    @mom.recognize(
      @mom.pair(
        @mom.satisfy(is_name_start, "expected a letter or underscore"),
        @mom.ignore(@mom.take_while(is_name_char)),
      ),
    ),
    fn(view) { view.to_owned() },
  )
}

///|
/// Consume a comment marker and everything to the end of the line.
fn comment_tail() -> @mom.Parser[StringView, Unit] {
  @mom.ignore(
    @mom.pair(
      @mom.one_of([0x3b, 0x23], "expected ';' or '#'"),
      @mom.take_while(fn(_code) { true }),
    ),
  )
}

///|
/// Consume optional trailing horizontal whitespace and an optional comment.
fn trailing() -> @mom.Parser[StringView, Unit] {
  @mom.terminated(
    @mom.ignore(@mom.take_while(is_hspace)),
    @mom.opt(comment_tail()),
  )
}

///|
/// `[section]`, ignoring trailing whitespace or a comment.
fn section_line() -> @mom.Parser[StringView, String] {
  @mom.terminated(
    @mom.delimited(
      @mom.value((), @mom.unit(0x5b, "expected '['")),
      name(),
      @mom.value((), @mom.unit(0x5d, "expected ']'")),
    ),
    trailing(),
  )
}

///|
/// A double-quoted value; quotes allow '#' and ';' inside the text.
fn quoted_value() -> @mom.Parser[StringView, String] {
  @mom.map(
    @mom.delimited(
      @mom.unit(0x22, "expected '\"'"),
      @mom.take_while(fn(code) { code != 0x22 }),
      @mom.unit(0x22, "expected closing '\"'"),
    ),
    fn(view) { view.to_owned() },
  )
}

///|
/// An unquoted value, stopping at a comment marker. Trailing whitespace is
/// trimmed by the caller.
fn plain_value() -> @mom.Parser[StringView, String] {
  @mom.map(
    @mom.take_while1(
      fn(code) { code != 0x3b && code != 0x23 },
      "expected a value",
    ),
    fn(view) { view.to_owned() },
  )
}

///|
/// Trim trailing horizontal whitespace from `text`.
fn trim_end(text : String) -> String {
  let chars = text.to_array()
  let mut end = chars.length()
  while end > 0 && is_hspace(chars[end - 1].to_int()) {
    end = end - 1
  }
  let buf = StringBuilder()
  let mut i = 0
  while i < end {
    buf.write_char(chars[i])
    i = i + 1
  }
  buf.to_string()
}

///|
/// Parse a `key = value` line and classify the value's text.
fn entry_line() -> @mom.Parser[StringView, (String, ConfigValue)] {
  @mom.terminated(
    @mom.pair(
      @mom.terminated(
        name(),
        @mom.terminated(
          @mom.ignore(@mom.take_while(is_hspace)),
          @mom.value((), @mom.unit(0x3d, "expected '='")),
        ),
      ),
      @mom.preceded(
        @mom.ignore(@mom.take_while(is_hspace)),
        @mom.flat_map(
          @mom.peek(@mom.satisfy(fn(_code) { true }, "expected a value")),
          fn(first) {
            if first == 0x22 {
              @mom.map(quoted_value(), classify_value)
            } else {
              @mom.map(plain_value(), fn(raw) { classify_value(trim_end(raw)) })
            }
          },
        ),
      ),
    ),
    trailing(),
  )
}

///|
/// Classify a value's text as a boolean, integer, decimal or plain string.
fn classify_value(text : String) -> ConfigValue {
  if text == "true" {
    ConfigValue::Bool(true)
  } else if text == "false" {
    ConfigValue::Bool(false)
  } else {
    match parse_int(text) {
      Some(n) => ConfigValue::Int(n)
      None =>
        match parse_decimal(text) {
          Some(d) => ConfigValue::Float(d)
          None => ConfigValue::Text(text)
        }
    }
  }
}

///|
/// Parse an optional leading '-' followed by one or more ASCII digits.
fn parse_int(text : String) -> Int32? {
  let chars = text.to_array()
  let mut i = 0
  let mut negative = false
  if chars.length() > 0 && chars[0] == '-' {
    negative = true
    i = 1
  }
  if i == chars.length() {
    None
  } else {
    let mut value : Int32 = 0
    let mut valid = true
    while i < chars.length() && valid {
      let code = chars[i].to_int()
      if code >= 0x30 && code <= 0x39 {
        value = value * 10 + (code - 0x30)
        i = i + 1
      } else {
        valid = false
      }
    }
    if valid {
      Some(if negative { 0 - value } else { value })
    } else {
      None
    }
  }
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
/// Parse a signed decimal with an optional fractional part.
fn parse_decimal(text : String) -> Double? {
  let chars = text.to_array()
  let mut i = 0
  let mut sign : Double = 1.0
  if chars.length() > 0 && chars[0] == '-' {
    sign = -1.0
    i = 1
  }
  let mut whole : Double = 0.0
  let mut digits = 0
  while i < chars.length() &&
        chars[i].to_int() >= 0x30 &&
        chars[i].to_int() <= 0x39 {
    whole = whole * 10.0 + (chars[i].to_int() - 0x30).to_double()
    digits = digits + 1
    i = i + 1
  }
  if digits == 0 {
    None
  } else if i == chars.length() {
    Some(sign * whole)
  } else if chars[i] == '.' {
    let mut frac : Double = 0.0
    let mut frac_digits = 0
    i = i + 1
    while i < chars.length() &&
          chars[i].to_int() >= 0x30 &&
          chars[i].to_int() <= 0x39 {
      frac = frac * 10.0 + (chars[i].to_int() - 0x30).to_double()
      frac_digits = frac_digits + 1
      i = i + 1
    }
    if frac_digits > 0 && i == chars.length() {
      Some(sign * (whole + frac / pow10(frac_digits)))
    } else {
      None
    }
  } else {
    None
  }
}

///|
/// Classify a single complete line, ignoring blank and comment lines.
fn classify_line() -> @mom.Parser[StringView, Line] {
  @mom.alt3(
    @mom.value(
      Line::Blank,
      @mom.alt(
        @mom.terminated(@mom.ignore(@mom.take_while(is_hspace)), @mom.eof()),
        @mom.terminated(comment_tail(), @mom.eof()),
      ),
    ),
    @mom.map(section_line(), fn(name) { Line::Section(name) }),
    @mom.map(entry_line(), fn(pair) { Line::Entry(pair.0, pair.1) }),
  )
}

///|
/// One newline-delimited raw line from a possibly partial input.
fn raw_line() -> @mom.Parser[
  @mom.PartialView[StringView],
  @mom.PartialView[StringView],
] {
  let newline : @mom.PartialView[StringView] = @mom.PartialView::new(
    "\n".exact_view(),
    false,
  )
  // On a partial input `take_until` asks for another chunk when there is no
  // newline yet; on a complete input `rest` accepts the final newline-less line.
  @mom.terminated(
    @mom.alt(@mom.take_until(newline), @mom.rest()),
    @mom.opt(@mom.tag(newline)),
  )
}

///|
/// Parse one complete line. Error offsets are already absolute because
/// `StringView::start_offset` tracks the position within the whole document.
fn line() -> @mom.Parser[@mom.PartialView[StringView], Line] {
  fn(input) {
    match raw_line()(input) {
      @mom.Ok(raw, rest) =>
        match classify_line()(@mom.PartialView::inner(raw)) {
          @mom.Ok(parsed, _) => @mom.Ok(parsed, rest)
          @mom.Err(err) => @mom.Err(err)
          @mom.Incomplete(needed) => @mom.Incomplete(needed)
        }
      @mom.Err(err) => @mom.Err(err)
      @mom.Incomplete(needed) => @mom.Incomplete(needed)
    }
  }
}

///|
/// Fold classified lines into a `Config`.
fn build_config(lines : Array[Line]) -> Config {
  let entries : Array[Entry] = []
  let mut section = ""
  for item in lines {
    match item {
      Line::Blank => ()
      Line::Section(name) => section = name
      Line::Entry(key, value) => entries.push({ section, key, value, })
    }
  }
  { entries, }
}

///|
/// Consume lines until the complete input is exhausted, propagating the first
/// line error instead of hiding it behind a generic `eof` failure.
fn lines() -> @mom.Parser[@mom.PartialView[StringView], Array[Line]] {
  fn(input) {
    if @mom.Input::input_len(input) == 0 && @mom.Input::input_is_partial(input) {
      // Nothing has arrived yet; an empty stream is not proof of an empty file.
      @mom.Incomplete(1)
    } else {
      let acc : Array[Line] = []
      let mut current = input
      let mut finished = false
      while !finished {
        match line()(current) {
          @mom.Ok(item, rest) =>
            if @mom.Input::input_len(rest) == @mom.Input::input_len(current) {
              finished = true
            } else {
              acc.push(item)
              current = rest
            }
          @mom.Err(err) => return @mom.Err(err)
          @mom.Incomplete(needed) => return @mom.Incomplete(needed)
        }
      }
      @mom.Ok(acc, current)
    }
  }
}

///|
/// The complete configuration parser, requiring that the whole input consists
/// of valid lines.
pub fn config() -> @mom.Parser[@mom.PartialView[StringView], Config] {
  @mom.map(lines(), build_config)
}

///|
/// Parse a whole configuration string.
pub fn parse(source : String) -> Result[Config, @mom.ParseError] {
  let input = @mom.PartialView::new(source.exact_view(), false)
  match config()(input) {
    @mom.Ok(cfg, _) => Result::Ok(cfg)
    @mom.Err(err) => Result::Err(err)
    @mom.Incomplete(needed) =>
      Result::Err(
        @mom.ParseError::new(
          @mom.Custom("config"),
          0,
          "incomplete input, needed " + needed.to_string() + " more unit(s)",
        ),
      )
  }
}

///|
/// Parse a configuration delivered as a sequence of string chunks.
pub fn stream_parse(chunks : Array[String]) -> Result[Config, @mom.ParseError] {
  let parts : Array[StringView] = []
  for chunk in chunks {
    parts.push(chunk.exact_view())
  }
  @mom.run_stream(config(), "".exact_view(), parts)
}
