// Tests for the INI-style configuration example.

///|
fn sample() -> String {
  "; server settings\n" +
  "host = \"127.0.0.1\" ; quoted value\n" +
  "[server]\n" +
  "port = 8080\n" +
  "debug = true\n" +
  "rate = 1.5 # inline comment\n" +
  "\n" +
  "[limits]\n" +
  "label = hello world\n" +
  "note = \"a # b ; c\"\n"
}

///|
test "parse a document with sections, comments and typed values" {
  match parse(sample()) {
    Result::Ok(cfg) => {
      assert_eq(cfg.entries.length(), 6)
      match cfg.get("", "host") {
        Some(ConfigValue::Text(text)) => assert_eq(text, "127.0.0.1")
        _ => abort("expected the host string")
      }
      match cfg.get("server", "port") {
        Some(ConfigValue::Int(n)) => assert_eq(n, 8080)
        _ => abort("expected the port integer")
      }
      match cfg.get("server", "debug") {
        Some(ConfigValue::Bool(flag)) => assert_true(flag)
        _ => abort("expected the debug boolean")
      }
      match cfg.get("server", "rate") {
        Some(ConfigValue::Float(value)) => assert_eq(value, 1.5)
        _ => abort("expected the rate float")
      }
      match cfg.get("limits", "label") {
        Some(ConfigValue::Text(text)) => assert_eq(text, "hello world")
        _ => abort("expected the label text")
      }
      match cfg.get("limits", "note") {
        Some(ConfigValue::Text(text)) => assert_eq(text, "a # b ; c")
        _ => abort("expected the quoted note")
      }
      assert_true(cfg.get("server", "label") is None)
    }
    Result::Err(err) => abort("unexpected parse error: " + Show::to_string(err))
  }
}

///|
test "Config::get returns the last assignment of a key" {
  let source = "mode = one\n[app]\nmode = two\nmode = three\n"
  match parse(source) {
    Result::Ok(cfg) =>
      match cfg.get("app", "mode") {
        Some(ConfigValue::Text(text)) => assert_eq(text, "three")
        _ => abort("expected the final value")
      }
    Result::Err(err) => abort("unexpected parse error: " + Show::to_string(err))
  }
}

///|
test "empty and comment-only documents produce no entries" {
  match parse("") {
    Result::Ok(cfg) => assert_eq(cfg.entries.length(), 0)
    Result::Err(err) => abort("unexpected parse error: " + Show::to_string(err))
  }
  match parse("# nothing\n\n; still nothing\n") {
    Result::Ok(cfg) => assert_eq(cfg.entries.length(), 0)
    Result::Err(err) => abort("unexpected parse error: " + Show::to_string(err))
  }
}

///|
test "CRLF line endings and negative decimals are accepted" {
  let source = "[t]\r\nvalue = -2.25\r\ncount = -7\r\n"
  match parse(source) {
    Result::Ok(cfg) => {
      match cfg.get("t", "value") {
        Some(ConfigValue::Float(value)) => assert_eq(value, -2.25)
        _ => abort("expected a negative decimal")
      }
      match cfg.get("t", "count") {
        Some(ConfigValue::Int(n)) => assert_eq(n, -7)
        _ => abort("expected a negative integer")
      }
    }
    Result::Err(err) => abort("unexpected parse error: " + Show::to_string(err))
  }
}

///|
test "malformed lines report absolute offsets" {
  // The missing '=' is at offset 14 in the whole document.
  let source = "; header\nport 8080\n"
  match parse(source) {
    Result::Err(err) => {
      assert_eq(err.position, 14)
      assert_true(err.message.contains("'='"))
    }
    Result::Ok(_) => abort("expected a syntax error")
  }
}

///|
test "an unterminated quoted value is rejected" {
  match parse("key = \"unfinished\n") {
    Result::Err(err) => assert_true(err.message.contains("closing"))
    Result::Ok(_) => abort("expected a syntax error")
  }
}

///|
test "stream_parse handles arbitrary chunk boundaries" {
  let source = sample()
  let whole = parse(source)
  let one_byte_chunks : Array[String] = []
  let chars = source.to_array()
  for ch in chars {
    one_byte_chunks.push(Show::to_string(ch))
  }
  match (whole, stream_parse(one_byte_chunks)) {
    (Result::Ok(a), Result::Ok(b)) => assert_eq(a.entries, b.entries)
    _ => abort("streamed parse should match whole-buffer parse")
  }
}

///|
test "stream_parse fails when a final chunk is missing" {
  // `take_until` needs either a newline or a completed stream to settle.
  match stream_parse(["[server]\nport = 80"]) {
    Result::Ok(_) => ()
    Result::Err(err) =>
      abort(
        "complete flag should settle the last line: " + Show::to_string(err),
      )
  }
  match stream_parse(["[server]\n[bad"]) {
    Result::Ok(_) => abort("expected a section syntax error")
    Result::Err(err) => assert_true(err.position > 0)
  }
}
