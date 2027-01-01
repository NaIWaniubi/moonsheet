pub(all) struct XmlNode {
  name : String
  attrs : @hashmap.HashMap[String, String]
  children : Array[XmlNode]
  text : String
} derive(Debug)

pub(all) suberror XmlError {
  Truncated
  InvalidTag
  InvalidAttribute
  MismatchedTag
} derive(Eq, Debug)

pub impl Show for XmlError with fn output(self : XmlError, logger : &Logger) -> Unit {
  match self {
    Truncated => logger.write_string("truncated XML")
    InvalidTag => logger.write_string("invalid XML tag")
    InvalidAttribute => logger.write_string("invalid XML attribute")
    MismatchedTag => logger.write_string("mismatched XML tag")
  }
}

pub(all) struct XmlParser {
  chars : Array[Char]
  mut pos : Int
}

fn XmlParser::peek(self : XmlParser) -> Char {
  if self.pos < self.chars.length() { self.chars[self.pos] } else { '\u{0}' }
}

fn XmlParser::starts(self : XmlParser, text : String) -> Bool {
  let expected = text.to_array()
  if self.pos + expected.length() > self.chars.length() { return false }
  for i in 0..<expected.length() { if self.chars[self.pos + i] != expected[i] { return false } }
  true
}

fn XmlParser::skip_ws(self : XmlParser) -> Unit {
  while self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    if c == ' ' || c == '\t' || c == '\r' || c == '\n' { self.pos += 1 } else { break }
  }
}

fn name_char(c : Char) -> Bool {
  let value = c.to_int()
  (value >= 65 && value <= 90) || (value >= 97 && value <= 122) ||
  (value >= 48 && value <= 57) || c == '_' || c == ':' || c == '-' || c == '.'
}

fn XmlParser::read_name(self : XmlParser) -> String raise XmlError {
  let out : Array[Char] = []
  while self.pos < self.chars.length() && name_char(self.chars[self.pos]) { out.push(self.chars[self.pos]); self.pos += 1 }
  if out.length() == 0 { raise XmlError::InvalidTag }
  @core.chars_to_string(out)
}

fn decode_entities(text : String) -> String {
  text.replace(old="&lt;", new="<")
    .replace(old="&gt;", new=">")
    .replace(old="&quot;", new="\"")
    .replace(old="&apos;", new="'")
    .replace(old="&amp;", new="&")
}

fn XmlParser::read_text(self : XmlParser, stop : String) -> String raise XmlError {
  let out : Array[Char] = []
  while self.pos < self.chars.length() && !self.starts(stop) {
    if self.starts("<!--") {
      self.pos += 4
      while self.pos < self.chars.length() && !self.starts("-->") { self.pos += 1 }
      if self.pos >= self.chars.length() { raise XmlError::Truncated }
      self.pos += 3
    } else if self.starts("<![CDATA[") {
      self.pos += 9
      while self.pos < self.chars.length() && !self.starts("]]>") { out.push(self.chars[self.pos]); self.pos += 1 }
      if self.pos >= self.chars.length() { raise XmlError::Truncated }
      self.pos += 3
    } else {
      out.push(self.chars[self.pos])
      self.pos += 1
    }
  }
  decode_entities(@core.chars_to_string(out))
}

fn XmlParser::parse_attrs(self : XmlParser) -> @hashmap.HashMap[String, String] raise XmlError {
  let attrs : @hashmap.HashMap[String, String] = @hashmap.HashMap([])
  while true {
    self.skip_ws()
    if self.peek() == '>' || self.starts("/>") { return attrs }
    let name = self.read_name()
    self.skip_ws()
    if self.take() != '=' { raise XmlError::InvalidAttribute }
    self.skip_ws()
    let quote = self.take()
    if quote != '"' && quote != '\'' { raise XmlError::InvalidAttribute }
    let out : Array[Char] = []
    while self.pos < self.chars.length() && self.peek() != quote {
      out.push(self.chars[self.pos])
      self.pos += 1
    }
    if self.peek() != quote { raise XmlError::Truncated }
    self.pos += 1
    attrs.set(name, decode_entities(@core.chars_to_string(out)))
  }
  raise XmlError::InvalidAttribute
}

fn XmlParser::take(self : XmlParser) -> Char {
  let c = self.peek()
  if self.pos < self.chars.length() { self.pos += 1 }
  c
}

fn XmlParser::parse_node(self : XmlParser, depth : Int) -> XmlNode raise XmlError {
  if depth > 256 { raise XmlError::InvalidTag }
  if self.take() != '<' { raise XmlError::InvalidTag }
  if self.starts("!") || self.starts("?") {
    while self.pos < self.chars.length() && self.peek() != '>' { self.pos += 1 }
    if self.pos >= self.chars.length() { raise XmlError::Truncated }
    self.pos += 1
    return self.parse_node(depth)
  }
  let name = self.read_name()
  let attrs = self.parse_attrs()
  if self.starts("/>") {
    self.pos += 2
    return XmlNode::{ name, attrs, children: [], text: "" }
  }
  if self.take() != '>' { raise XmlError::InvalidTag }
  let children : Array[XmlNode] = []
  let text = StringBuilder::StringBuilder()
  while true {
    if self.pos >= self.chars.length() { raise XmlError::Truncated }
    if self.starts("</") {
      self.pos += 2
      let close = self.read_name()
      self.skip_ws()
      if self.take() != '>' { raise XmlError::InvalidTag }
      if close != name { raise XmlError::MismatchedTag }
      return XmlNode::{ name, attrs, children, text: text.to_string() }
    }
    if self.peek() == '<' {
      children.push(self.parse_node(depth + 1))
    } else {
      let stop = "</" + name
      let part = self.read_text(stop)
      text.write_string(part)
    }
  }
  raise XmlError::Truncated
}

pub fn parse_xml(text : String) -> XmlNode raise XmlError {
  let parser = XmlParser::{ chars: text.to_array(), pos: 0 }
  parser.skip_ws()
  while parser.starts("<?") || parser.starts("<!--") {
    if parser.starts("<!--") {
      parser.pos += 4
      while parser.pos < parser.chars.length() && !parser.starts("-->") { parser.pos += 1 }
      parser.pos += 3
    } else {
      while parser.pos < parser.chars.length() && parser.peek() != '>' { parser.pos += 1 }
      parser.pos += 1
    }
    parser.skip_ws()
  }
  let root = parser.parse_node(1)
  parser.skip_ws()
  while parser.starts("<?") || parser.starts("<!--") {
    if parser.starts("<!--") {
      parser.pos += 4
      while parser.pos < parser.chars.length() && !parser.starts("-->") { parser.pos += 1 }
      if parser.pos + 3 > parser.chars.length() { raise XmlError::Truncated }
      parser.pos += 3
    } else {
      while parser.pos < parser.chars.length() && parser.peek() != '>' { parser.pos += 1 }
      if parser.pos >= parser.chars.length() { raise XmlError::Truncated }
      parser.pos += 1
    }
    parser.skip_ws()
  }
  if parser.pos != parser.chars.length() { raise XmlError::InvalidTag }
  root
}

pub fn XmlNode::child(self : XmlNode, name : String) -> XmlNode? {
  for child in self.children { if child.name == name { return Some(child) } }
  None
}

pub fn XmlNode::children_named(self : XmlNode, name : String) -> Array[XmlNode] {
  let out : Array[XmlNode] = []
  for child in self.children { if child.name == name { out.push(child) } }
  out
}

pub fn XmlNode::attr(self : XmlNode, name : String) -> String? {
  self.attrs.get(name)
}

pub fn XmlNode::text_content(self : XmlNode) -> String {
  let out = StringBuilder::StringBuilder()
  out.write_string(self.text)
  for child in self.children { out.write_string(child.text_content()) }
  out.to_string()
}

pub fn xml_escape(text : String) -> String {
  text.replace(old="&", new="&amp;")
    .replace(old="<", new="&lt;")
    .replace(old=">", new="&gt;")
    .replace(old="\"", new="&quot;")
    .replace(old="'", new="&apos;")
}

pub extend XmlError with Eq::{equal, not_equal}
pub extend XmlError with @debug.Debug::{to_repr}
pub extend XmlError with Show::{to_string, output}
pub extend XmlNode with @debug.Debug::{to_repr}
