// A small command line demo for `mom`.
//
// Run from the repository root:
//
//   moon run cmd/mom -- "1 + 2 * 3"
//   moon run cmd/mom
//
// With an argument it evaluates the expression; without one it runs the
// expression, binary protocol and configuration demos.

///|
fn main {
  let args = @env.args()
  // `args[0]` is the program name; anything after it is user input.
  if args.length() > 1 {
    let source = join_tail(args, 1)
    match @expr.evaluate(source) {
      Result::Ok(value) => println(source + " = " + value.to_string())
      Result::Err(err) => println("failed to parse \"" + source + "\": " + err)
    }
  } else {
    demo_expression()
    demo_protocol()
    demo_config()
  }
}

///|
/// Join the arguments from `start` onwards with single spaces, so an expression
/// can be passed unquoted.
fn join_tail(args : Array[String], start : Int32) -> String {
  let buf = StringBuilder()
  let mut i = start
  while i < args.length() {
    if i > start {
      buf.write_char(' ')
    }
    buf.write_string(args[i])
    i = i + 1
  }
  buf.to_string()
}

///|
/// Evaluate a handful of expressions and print the results.
fn demo_expression() -> Unit {
  println("== expression grammar ==")
  for source in ["1 + 2 * 3", "(1 + 2) * 3", "2.5 * 4", "-(3 + 4) / 2"] {
    match @expr.evaluate(source) {
      Result::Ok(value) => println("  " + source + " = " + value.to_string())
      Result::Err(err) => println("  " + source + " -> " + err)
    }
  }
}

///|
/// Decode the frames produced by the protocol example's encoders.
fn demo_protocol() -> Unit {
  println("== binary protocol ==")
  let text_frame = @protocol.encode_text(7U, "hello mom")
  match @protocol.frame()(text_frame.exact_view()) {
    @lib.Ok(message, _) =>
      println("  text   frame -> " + Show::to_string(message))
    @lib.Err(err) => println("  text   frame -> " + Show::to_string(err))
    @lib.Incomplete(needed) =>
      println("  text frame needs " + needed.to_string())
  }
  let ping_frame = @protocol.encode_ping(9U)
  match @protocol.frame()(ping_frame.exact_view()) {
    @lib.Ok(message, _) =>
      println("  ping   frame -> " + Show::to_string(message))
    @lib.Err(err) => println("  ping   frame -> " + Show::to_string(err))
    @lib.Incomplete(needed) =>
      println("  ping frame needs " + needed.to_string())
  }
  // A frame missing its payload shows how structured errors look.
  let truncated = text_frame
    .exact_view()
    .exact_view(end=text_frame.length() - 2)
  match @protocol.frame()(truncated) {
    @lib.Ok(message, _) =>
      println("  short  frame -> " + Show::to_string(message))
    @lib.Err(err) => println("  short  frame -> " + Show::to_string(err))
    @lib.Incomplete(needed) =>
      println("  short frame needs " + needed.to_string())
  }
}

///|
/// Parse a small INI-style document delivered in chunks.
fn demo_config() -> Unit {
  println("== config file ==")
  let source = "; demo settings\n[server]\nport = 8080\nname = \"mom\"\n"
  match @config.stream_parse([source]) {
    Result::Ok(cfg) =>
      match cfg.get("server", "port") {
        Some(@config.ConfigValue::Int(port)) =>
          println("  port = " + port.to_string())
        _ => println("  port missing")
      }
    Result::Err(err) => println("  config -> " + Show::to_string(err))
  }
}
