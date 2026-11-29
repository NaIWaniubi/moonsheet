/// 协议层共用错误信封。
pub fn error_json(message : String) -> String {
  let fields : Map[String, Json] = Map([])
  fields["error"] = Json::string(message)
  Json::object(fields).stringify()
}

fn nibble(char : Char) -> Int? {
  let value = char.to_int()
  if value >= 48 && value <= 57 { Some(value - 48) } else if value >= 97 && value <= 102 {
    Some(value - 87)
  } else if value >= 65 && value <= 70 {
    Some(value - 55)
  } else {
    None
  }
}

/// 将宿主传入的十六进制字节串解码为核心 Bytes。
pub fn decode_hex(text : String) -> Bytes? {
  let chars = text.to_array()
  if chars.length() % 2 != 0 { return None }
  let out : Array[Byte] = []
  let mut i = 0
  while i < chars.length() {
    match (nibble(chars[i]), nibble(chars[i + 1])) {
      (Some(high), Some(low)) => out.push(((high << 4) | low).to_byte())
      _ => return None
    }
    i += 2
  }
  Some(Bytes::from_array(out[:]))
}

/// 将核心 Bytes 编码为宿主可下载的十六进制串。
pub fn encode_hex(data : Bytes) -> String {
  let out = StringBuilder::StringBuilder()
  for byte in data.iter() {
    let value = byte.to_int()
    let high = (value >> 4) & 0x0F
    let low = value & 0x0F
    out.write_char(if high < 10 { (48 + high).to_char().unwrap() } else { (87 + high).to_char().unwrap() })
    out.write_char(if low < 10 { (48 + low).to_char().unwrap() } else { (87 + low).to_char().unwrap() })
  }
  out.to_string()
}

/// 统一把核心单元格值投影为 JSON，保持旧 eval/xlsx 协议的错误值字符串语义。
pub fn value_json(value : @core.CellValue) -> Json {
  match value {
    @core.Blank => Json::null()
    @core.Number(number) => @json.to_json(number)
    @core.Text(text) => Json::string(text)
    @core.Bool(bool) => @json.to_json(bool)
    @core.Error(error) => Json::string(error.to_string())
  }
}

pub fn option_string_json(value : String?) -> Json {
  match value { Some(text) => Json::string(text); None => Json::null() }
}
