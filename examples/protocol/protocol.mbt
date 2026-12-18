// A worked example: parsing a small binary wire protocol with `mom`.
//
// The protocol imitates the shape of typical TCP message framing:
//
//   frame    := header body @mom.eof
//   header   := magic(4) version(@mom.u8) flags(@mom.u8) request_id(u32le)
//   body     := 0x01 ping
//             | 0x02 text   u16le length, payload
//             | 0x03 metric @mom.be_f32 value, u16le label length, label
//
// The example shows how the binary readers, sequencing, alternatives and
// `length_data` compose into a real protocol decoder.

///|
/// The four magic bytes that start every frame.
pub const MAGIC : String = "MOM1"

///|
/// The payload carried by a message.
#derive(Debug, Eq)
pub(all) enum MessageKind {
  /// Heartbeat, no payload.
  Ping
  /// A UTF-8/ASCII text body.
  Text(String)
  /// A measurement with a label.
  Metric(Double, String)
}

///|
/// A fully decoded frame.
#derive(Debug, Eq)
pub(all) struct Message {
  version : Int32
  flags : Int32
  request_id : UInt32
  kind : MessageKind
}

///|
pub impl Show for MessageKind with fn to_string(self : MessageKind) -> String {
  match self {
    Ping => "ping"
    Text(body) => "text(" + body + ")"
    Metric(value, label) => "metric(" + label + "=" + value.to_string() + ")"
  }
}

///|
pub impl Show for Message with fn to_string(self : Message) -> String {
  "v" +
  self.version.to_string() +
  " flags=" +
  self.flags.to_string() +
  " id=" +
  self.request_id.to_string() +
  " " +
  Show::to_string(self.kind)
}

///|
/// Build a `BytesView` from a string with one raw byte per character.
///
/// `String::to_bytes` yields UTF-16 code units, so wire payloads are built
/// character by character instead.
pub fn raw_view(text : String) -> BytesView {
  let raw : Array[Byte] = []
  for ch in text.to_array() {
    raw.push(ch.to_int().to_byte())
  }
  Bytes::from_array(raw).exact_view()
}

///|
/// Decode a byte slice whose contents are printable ASCII into a `String`.
pub fn decode_ascii(bytes : BytesView) -> String {
  let buf = StringBuilder()
  let mut i = 0
  while i < bytes.length() {
    buf.write_char(bytes.at(i).to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
/// Match the protocol magic.
pub fn magic() -> @mom.Parser[BytesView, Unit] {
  @mom.tag(raw_view(MAGIC))
}

///|
/// The fixed header after the magic: version, flags and request id.
pub fn header() -> @mom.Parser[BytesView, (Int32, Int32, UInt32)] {
  @mom.preceded(magic(), @mom.tuple3(@mom.u8(), @mom.u8(), @mom.le_u32()))
}

///|
/// A text body: a little-endian u16 byte length, then the payload.
pub fn text_body() -> @mom.Parser[BytesView, MessageKind] {
  @mom.map(@mom.length_data(@mom.le_u16()), fn(payload) {
    MessageKind::Text(decode_ascii(payload))
  })
}

///|
/// A metric body: a big-endian f32 value followed by a u16-prefixed label.
pub fn metric_body() -> @mom.Parser[BytesView, MessageKind] {
  @mom.map(@mom.pair(@mom.be_f32(), @mom.length_data(@mom.le_u16())), fn(
    parts,
  ) {
    let (value, label) = parts
    MessageKind::Metric(value, decode_ascii(label))
  })
}

///|
/// Decode one body according to its leading kind byte.
pub fn body() -> @mom.Parser[BytesView, MessageKind] {
  fn(input) {
    match @mom.u8()(input) {
      Ok(kind, rest) =>
        if kind == 0x01 {
          Ok(MessageKind::Ping, rest)
        } else if kind == 0x02 {
          text_body()(rest)
        } else if kind == 0x03 {
          metric_body()(rest)
        } else {
          Err(
            @mom.ParseError::new(
              @mom.Custom("protocol"),
              @mom.Input::input_position(input),
              "unknown message kind " + kind.to_string(),
            ),
          )
        }
      Err(err) => Err(err)
      Incomplete(needed) => Incomplete(needed)
    }
  }
}

///|
/// Parse a complete message: header followed by body.
pub fn message() -> @mom.Parser[BytesView, Message] {
  @mom.map(@mom.pair(header(), body()), fn(parts) {
    let (header_fields, kind) = parts
    let (version, flags, request_id) = header_fields
    { version, flags, request_id, kind, }
  })
}

///|
/// Parse a whole frame and require that nothing trails it.
pub fn frame() -> @mom.Parser[BytesView, Message] {
  @mom.terminated(message(), @mom.eof())
}

///|
/// Encode a text message as wire bytes.
///
/// Having an encoder makes the example self-contained: tests and demos can
/// build inputs without hand-written hex fixtures.
pub fn encode_text(request_id : UInt32, body : String) -> Bytes {
  let out : Array[Byte] = []
  for ch in MAGIC.to_array() {
    out.push(ch.to_int().to_byte())
  }
  // version 1, flags 0
  out.push((1 : Int32).to_byte())
  out.push((0 : Int32).to_byte())
  // little-endian request id
  out.push(request_id.land(0xFFU).reinterpret_as_int().to_byte())
  out.push((request_id >> 8).land(0xFFU).reinterpret_as_int().to_byte())
  out.push((request_id >> 16).land(0xFFU).reinterpret_as_int().to_byte())
  out.push((request_id >> 24).land(0xFFU).reinterpret_as_int().to_byte())
  // kind: text
  out.push((0x02 : Int32).to_byte())
  // little-endian payload length
  let len = body.to_array().length()
  out.push(len.land(0xFF).to_byte())
  out.push((len >> 8).land(0xFF).to_byte())
  for ch in body.to_array() {
    out.push(ch.to_int().to_byte())
  }
  Bytes::from_array(out)
}

///|
/// Encode a ping message.
pub fn encode_ping(request_id : UInt32) -> Bytes {
  let out : Array[Byte] = []
  for ch in MAGIC.to_array() {
    out.push(ch.to_int().to_byte())
  }
  out.push((1 : Int32).to_byte())
  out.push((0 : Int32).to_byte())
  out.push(request_id.land(0xFFU).reinterpret_as_int().to_byte())
  out.push((request_id >> 8).land(0xFFU).reinterpret_as_int().to_byte())
  out.push((request_id >> 16).land(0xFFU).reinterpret_as_int().to_byte())
  out.push((request_id >> 24).land(0xFFU).reinterpret_as_int().to_byte())
  out.push((0x01 : Int32).to_byte())
  Bytes::from_array(out)
}
