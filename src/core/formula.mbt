pub(all) struct RefExpr {
  sheet : String?
  col : Int
  row : Int
} derive(Eq, Debug)

pub(all) enum UnaryOp {
  Plus
  Neg
  Percent
} derive(Eq, Debug)

pub(all) enum BinaryOp {
  Add
  Sub
  Mul
  Div
  Pow
  Concat
  Eq
  Ne
  Lt
  Le
  Gt
  Ge
} derive(Eq, Debug)

pub(all) enum Expr {
  Literal(CellValue)
  Ref(RefExpr)
  Unary(UnaryOp, Expr)
  Binary(BinaryOp, Expr, Expr)
  Call(String, Array[Expr])
  Range(Expr, Expr)
} derive(Eq, Debug)

pub(all) suberror ParseError {
  Failure(String, Int)
} derive(Eq, Debug)

pub impl Show for ParseError with fn output(self : ParseError, logger : &Logger) -> Unit {
  match self {
    Failure(message, offset) => {
      logger.write_string(message)
      logger.write_string(" at offset ")
      logger.write_string(offset.to_string())
    }
  }
}

pub(all) struct Parser {
  chars : Array[Char]
  mut pos : Int
  mut depth : Int
}

let max_formula_chars = 8192
let max_formula_depth = 256

fn Parser::peek(self : Parser) -> Char {
  if self.pos < self.chars.length() { self.chars[self.pos] } else { '\u{0}' }
}

fn Parser::starts(self : Parser, text : String) -> Bool {
  let expected = text.to_array()
  if self.pos + expected.length() > self.chars.length() { return false }
  for i in 0..<expected.length() {
    if self.chars[self.pos + i] != expected[i] { return false }
  }
  true
}

fn Parser::skip_ws(self : Parser) -> Unit {
  while self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    if c == ' ' || c == '\t' || c == '\r' || c == '\n' { self.pos += 1 } else { break }
  }
}

fn Parser::take(self : Parser) -> Char {
  let c = self.peek()
  if self.pos < self.chars.length() { self.pos += 1 }
  c
}

fn Parser::error(self : Parser, message : String) -> ParseError {
  ParseError::Failure(message, self.pos)
}

fn Parser::push_depth(self : Parser) -> Unit raise ParseError {
  if self.depth >= max_formula_depth { raise self.error("formula nesting too deep") }
  self.depth += 1
}

fn Parser::pop_depth(self : Parser) -> Unit {
  self.depth -= 1
}

fn word_char(c : Char) -> Bool {
  let value = c.to_int()
  (value >= 65 && value <= 90) ||
  (value >= 97 && value <= 122) ||
  (value >= 48 && value <= 57) ||
  c == '_' || c == '.' || c == '$'
}

fn Parser::read_word(self : Parser) -> String {
  let out : Array[Char] = []
  while self.pos < self.chars.length() && word_char(self.chars[self.pos]) {
    out.push(self.take())
  }
  chars_to_string(out)
}

fn Parser::read_number(self : Parser) -> Double raise ParseError {
  let start = self.pos
  let mut seen_dot = false
  let mut seen_exp = false
  while self.pos < self.chars.length() {
    let c = self.chars[self.pos]
    if c >= '0' && c <= '9' {
      self.pos += 1
    } else if c == '.' && !seen_dot && !seen_exp {
      seen_dot = true
      self.pos += 1
    } else if (c == 'e' || c == 'E') && !seen_exp {
      seen_exp = true
      self.pos += 1
      if self.peek() == '+' || self.peek() == '-' { self.pos += 1 }
    } else {
      break
    }
  }
  let text = chars_to_string(self.chars[start:self.pos])
  @string.parse_double(text) catch { _ => raise self.error("invalid number") }
}

fn Parser::read_string(self : Parser) -> String raise ParseError {
  if self.take() != '"' { raise self.error("expected string") }
  let out : Array[Char] = []
  while self.pos < self.chars.length() {
    let c = self.take()
    if c == '"' {
      if self.peek() == '"' {
        out.push('"')
        self.pos += 1
      } else {
        return chars_to_string(out)
      }
    } else {
      out.push(c)
    }
  }
  raise self.error("unterminated string")
}

fn Parser::read_sheet_name(self : Parser) -> String raise ParseError {
  if self.take() != '\'' { raise self.error("expected sheet name") }
  let out : Array[Char] = []
  while self.pos < self.chars.length() {
    let c = self.take()
    if c == '\'' {
      if self.peek() == '\'' {
        out.push('\'')
        self.pos += 1
      } else {
        return chars_to_string(out)
      }
    } else {
      out.push(c)
    }
  }
  raise self.error("unterminated sheet name")
}

fn ref_from_word(word : String, sheet : String?) -> RefExpr raise ParseError {
  let normalized = word.replace(old="$", new="")
  match parse_addr(normalized) {
    Some(addr) => RefExpr::{ sheet, col: addr.col, row: addr.row }
    None => raise ParseError::Failure("invalid cell reference", 0)
  }
}

fn Parser::parse_primary(self : Parser) -> Expr raise ParseError {
  self.skip_ws()
  let c = self.peek()
  if c == '"' {
    return Literal(Text(self.read_string()))
  }
  if c == '(' {
    self.push_depth()
    self.pos += 1
    let expr = self.parse_expr()
    self.pop_depth()
    self.skip_ws()
    if self.take() != ')' { raise self.error("expected )") }
    return expr
  }
  if c == '+' || c == '-' {
    return self.parse_unary()
  }
  if (c >= '0' && c <= '9') || (c == '.' && self.pos + 1 < self.chars.length() && self.chars[self.pos + 1] >= '0' && self.chars[self.pos + 1] <= '9') {
    return Literal(Number(self.read_number()))
  }
  if c == '\'' {
    let sheet = self.read_sheet_name()
    self.skip_ws()
    if self.take() != '!' { raise self.error("expected ! after sheet name") }
    self.skip_ws()
    let word = self.read_word()
    if word == "" { raise self.error("expected cell reference") }
    return Ref(ref_from_word(word, Some(sheet)))
  }
  if c == '#' {
    let start = self.pos
    while self.pos < self.chars.length() {
      let current = self.chars[self.pos]
      if word_char(current) || current == '?' || current == '!' || current == '/' { self.pos += 1 } else { break }
    }
    let text = chars_to_string(self.chars[start:self.pos])
    match SpreadsheetError::parse(text) {
      Some(error) => return Literal(Error(error))
      None => raise self.error("invalid error literal")
    }
  }
  let word = self.read_word()
  if word == "" { raise self.error("expected expression") }
  self.skip_ws()
  if self.peek() == '(' {
    self.pos += 1
    self.push_depth()
    let args : Array[Expr] = []
    self.skip_ws()
    if self.peek() != ')' {
      while true {
        args.push(self.parse_expr())
        self.skip_ws()
        if self.peek() == ',' { self.pos += 1; continue }
        break
      }
    }
    if self.take() != ')' { raise self.error("expected ) after arguments") }
    self.pop_depth()
    return Call(word.to_upper(), args)
  }
  if self.peek() == '!' {
    self.pos += 1
    self.skip_ws()
    let address = self.read_word()
    if address == "" { raise self.error("expected cell reference") }
    return Ref(ref_from_word(address, Some(word)))
  }
  match word.to_upper() {
    "TRUE" => Literal(Bool(true))
    "FALSE" => Literal(Bool(false))
    _ => Ref(ref_from_word(word, None))
  }
}

fn Parser::parse_postfix(self : Parser) -> Expr raise ParseError {
  let mut expr = self.parse_primary()
  self.skip_ws()
  if self.peek() == ':' {
    self.pos += 1
    let end = self.parse_primary()
    expr = Range(expr, end)
    self.skip_ws()
  }
  while self.peek() == '%' {
    self.pos += 1
    expr = Unary(Percent, expr)
    self.skip_ws()
  }
  expr
}

fn Parser::parse_unary(self : Parser) -> Expr raise ParseError {
  self.skip_ws()
  if self.peek() == '+' {
    self.push_depth()
    self.pos += 1
    let inner = self.parse_unary()
    self.pop_depth()
    Unary(Plus, inner)
  } else if self.peek() == '-' {
    self.push_depth()
    self.pos += 1
    let inner = self.parse_unary()
    self.pop_depth()
    Unary(Neg, inner)
  } else {
    self.parse_postfix()
  }
}

fn Parser::parse_power(self : Parser) -> Expr raise ParseError {
  let left = self.parse_unary()
  self.skip_ws()
  if self.peek() == '^' {
    self.push_depth()
    self.pos += 1
    let right = self.parse_power()
    self.pop_depth()
    Binary(Pow, left, right)
  } else {
    left
  }
}

fn Parser::parse_mul(self : Parser) -> Expr raise ParseError {
  let mut expr = self.parse_power()
  while true {
    self.skip_ws()
    if self.peek() == '*' {
      self.pos += 1
      expr = Binary(Mul, expr, self.parse_power())
    } else if self.peek() == '/' {
      self.pos += 1
      expr = Binary(Div, expr, self.parse_power())
    } else {
      return expr
    }
  }
  raise self.error("unreachable")
}

fn Parser::parse_add(self : Parser) -> Expr raise ParseError {
  let mut expr = self.parse_mul()
  while true {
    self.skip_ws()
    if self.peek() == '+' {
      self.pos += 1
      expr = Binary(Add, expr, self.parse_mul())
    } else if self.peek() == '-' {
      self.pos += 1
      expr = Binary(Sub, expr, self.parse_mul())
    } else {
      return expr
    }
  }
  raise self.error("unreachable")
}

fn Parser::parse_concat(self : Parser) -> Expr raise ParseError {
  let mut expr = self.parse_add()
  while true {
    self.skip_ws()
    if self.peek() == '&' {
      self.pos += 1
      expr = Binary(Concat, expr, self.parse_add())
    } else {
      return expr
    }
  }
  raise self.error("unreachable")
}

fn Parser::parse_compare(self : Parser) -> Expr raise ParseError {
  let expr = self.parse_concat()
  self.skip_ws()
  let op = if self.starts("<=") {
    self.pos += 2
    Some(Le)
  } else if self.starts(">=") {
    self.pos += 2
    Some(Ge)
  } else if self.starts("<>") {
    self.pos += 2
    Some(Ne)
  } else if self.peek() == '=' {
    self.pos += 1
    Some(Eq)
  } else if self.peek() == '<' {
    self.pos += 1
    Some(Lt)
  } else if self.peek() == '>' {
    self.pos += 1
    Some(Gt)
  } else {
    None
  }
  match op {
    Some(op) => {
      self.push_depth()
      let right = self.parse_compare()
      self.pop_depth()
      Binary(op, expr, right)
    }
    None => expr
  }
}

fn Parser::parse_expr(self : Parser) -> Expr raise ParseError {
  self.parse_compare()
}

fn validate_ast_depth(expr : Expr, offset : Int) -> Unit raise ParseError {
  let stack : Array[(Expr, Int)] = [(expr, 1)]
  while true {
    match stack.pop() {
      None => return
      Some((current, depth)) => {
        if depth > max_formula_depth { raise ParseError::Failure("formula AST too deep", offset) }
        match current {
          Literal(_) => ()
          Ref(_) => ()
          Unary(_, inner) => stack.push((inner, depth + 1))
          Binary(_, left, right) => {
            stack.push((left, depth + 1))
            stack.push((right, depth + 1))
          }
          Call(_, args) => for arg in args { stack.push((arg, depth + 1)) }
          Range(left, right) => {
            stack.push((left, depth + 1))
            stack.push((right, depth + 1))
          }
        }
      }
    }
  }
}

pub fn parse_formula(input : String) -> Expr raise ParseError {
  let input_chars = input.to_array()
  if input_chars.length() > max_formula_chars {
    raise ParseError::Failure("formula too long", max_formula_chars)
  }
  let text = if input.has_prefix("=") { input[1:] } else { input }
  let parser = Parser::{ chars: text.to_array(), pos: 0, depth: 0 }
  let expr = parser.parse_expr()
  parser.skip_ws()
  if parser.pos != parser.chars.length() { raise parser.error("unexpected token") }
  validate_ast_depth(expr, input_chars.length())
  expr
}

pub fn collect_refs(expr : Expr) -> Array[RefExpr] {
  let refs : Array[RefExpr] = []
  fn walk(expr : Expr, refs : Array[RefExpr]) -> Unit {
    match expr {
      Ref(reference) => refs.push(reference)
      Unary(_, inner) => walk(inner, refs)
      Binary(_, left, right) => { walk(left, refs); walk(right, refs) }
      Call(_, args) => for arg in args { walk(arg, refs) }
      Range(left, right) => { walk(left, refs); walk(right, refs) }
      Literal(_) => ()
    }
  }
  walk(expr, refs)
  refs
}

pub fn format_formula(expr : Expr) -> String {
  let out = StringBuilder::StringBuilder()
  fn write(expr : Expr, out : StringBuilder) -> Unit {
    match expr {
      Literal(Blank) => out.write_string("BLANK")
      Literal(Number(value)) => out.write_string(value.to_string())
      Literal(Text(value)) => { out.write_char('"'); out.write_string(value.replace(old="\"", new="\"\"")); out.write_char('"') }
      Literal(Bool(value)) => out.write_string(if value { "TRUE" } else { "FALSE" })
      Literal(Error(error)) => out.write_string(error.to_string())
      Ref(reference) => {
        match reference.sheet {
          Some(sheet) => { out.write_char('\''); out.write_string(sheet); out.write_string("'!") }
          None => ()
        }
        out.write_string(CellAddr::{ col: reference.col, row: reference.row }.key())
      }
      Unary(op, inner) => {
        out.write_char(match op { Plus => '+'; Neg => '-'; Percent => '%' })
        write(inner, out)
      }
      Binary(op, left, right) => {
        out.write_char('(')
        write(left, out)
        out.write_char(match op {
          Add => '+'
          Sub => '-'
          Mul => '*'
          Div => '/'
          Pow => '^'
          Concat => '&'
          Eq => '='
          Ne => '<'
          Lt => '<'
          Le => '<'
          Gt => '>'
          Ge => '>'
        })
        if op == Ne || op == Le || op == Ge { out.write_char(match op { Ne => '>'; Le => '='; Ge => '='; _ => '?' }) }
        write(right, out)
        out.write_char(')')
      }
      Call(name, args) => {
        out.write_string(name)
        out.write_char('(')
        for i in 0..<args.length() {
          if i > 0 { out.write_char(',') }
          write(args[i], out)
        }
        out.write_char(')')
      }
      Range(left, right) => { write(left, out); out.write_char(':'); write(right, out) }
    }
  }
  write(expr, out)
  out.to_string()
}

pub extend RefExpr with Eq::{equal, not_equal}
pub extend RefExpr with @debug.Debug::{to_repr}
pub extend UnaryOp with Eq::{equal, not_equal}
pub extend UnaryOp with @debug.Debug::{to_repr}
pub extend BinaryOp with Eq::{equal, not_equal}
pub extend BinaryOp with @debug.Debug::{to_repr}
pub extend Expr with Eq::{equal, not_equal}
pub extend Expr with @debug.Debug::{to_repr}
pub extend ParseError with Eq::{equal, not_equal}
pub extend ParseError with @debug.Debug::{to_repr}
pub extend ParseError with Show::{to_string, output}
