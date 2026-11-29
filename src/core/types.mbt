pub(all) suberror SpreadsheetError {
  Null
  Div0
  Value
  Ref
  Name
  Num
  NA
  GettingData
  CircularRef
} derive(Eq, Debug)

pub(all) enum CellValue {
  Blank
  Number(Double)
  Text(String)
  Bool(Bool)
  Error(SpreadsheetError)
} derive(Eq, Debug)

pub(all) struct CellAddr {
  col : Int
  row : Int
} derive(Eq, Debug)

pub(all) struct Cell {
  addr : CellAddr
  formula : String?
  value : CellValue
} derive(Eq, Debug)

pub(all) struct Sheet {
  name : String
  rows : Int
  cols : Int
  mut cells : @hashmap.HashMap[String, Cell]
  mut order : Array[String]
} derive(Debug)

pub impl Show for SpreadsheetError with fn output(self : SpreadsheetError, logger : &Logger) -> Unit {
  let text = match self {
    Null => "#NULL!"
    Div0 => "#DIV/0!"
    Value => "#VALUE!"
    Ref => "#REF!"
    Name => "#NAME?"
    Num => "#NUM!"
    NA => "#N/A"
    GettingData => "#GETTING_DATA"
    CircularRef => "#CIRC!"
  }
  logger.write_string(text)
}

pub fn SpreadsheetError::parse(text : String) -> SpreadsheetError? {
  match text {
    "#NULL!" => Some(Null)
    "#DIV/0!" => Some(Div0)
    "#VALUE!" => Some(Value)
    "#REF!" => Some(Ref)
    "#NAME?" => Some(Name)
    "#NUM!" => Some(Num)
    "#N/A" => Some(NA)
    "#GETTING_DATA" => Some(GettingData)
    "#CIRC!" => Some(CircularRef)
    _ => None
  }
}

pub fn CellValue::to_number(self : CellValue) -> Double raise SpreadsheetError {
  match self {
    Blank => 0.0
    Number(value) => value
    Bool(true) => 1.0
    Bool(false) => 0.0
    Text(text) => @string.parse_double(text) catch { _ => raise Value }
    Error(error) => raise error
  }
}

pub fn CellValue::to_text(self : CellValue) -> String {
  match self {
    Blank => ""
    Number(value) => value.to_string()
    Text(text) => text
    Bool(value) => if value { "TRUE" } else { "FALSE" }
    Error(error) => error.to_string()
  }
}

pub fn CellValue::to_bool(self : CellValue) -> Bool raise SpreadsheetError {
  match self {
    Blank => false
    Number(value) => value != 0.0
    Bool(value) => value
    Text("TRUE") => true
    Text("FALSE") => false
    Text(_) => raise Value
    Error(error) => raise error
  }
}

pub fn CellValue::is_error(self : CellValue) -> Bool {
  match self { Error(_) => true; _ => false }
}

pub fn CellAddr::key(self : CellAddr) -> String {
  col_name(self.col) + (self.row + 1).to_string()
}

pub fn chars_to_string(chars : ArrayView[Char]) -> String {
  let out = StringBuilder::StringBuilder()
  out.write_iter(chars.iter())
  out.to_string()
}

pub fn col_name(col : Int) -> String {
  if col < 0 { return "" }
  let mut value = col + 1
  let out : Array[Char] = []
  while value > 0 {
    let index = (value - 1) % 26
    out.push((65 + index).to_char().unwrap())
    value = (value - 1) / 26
  }
  chars_to_string(out.rev())
}

pub fn parse_addr(text : String) -> CellAddr? {
  let chars : Array[Char] = []
  for c in text.to_array() { if c != '$' { chars.push(c) } }
  if chars.length() == 0 { return None }
  let mut col = 0
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    if c >= 'A' && c <= 'Z' {
      col = col * 26 + c.to_int() - 64
      i += 1
    } else if c >= 'a' && c <= 'z' {
      col = col * 26 + c.to_int() - 96
      i += 1
    } else {
      break
    }
  }
  if i == 0 || i == chars.length() || col <= 0 { return None }
  let row_text = chars_to_string(chars[i:])
  let row = @string.parse_int(row_text) catch { _ => return None }
  if row <= 0 { return None }
  Some({ col: col - 1, row: row - 1 })
}

pub fn Sheet::new(name : String, rows : Int, cols : Int) -> Sheet {
  { name, rows: rows.max(1), cols: cols.max(1), cells: @hashmap.HashMap([]), order: [] }
}

pub fn Sheet::get(self : Sheet, addr : CellAddr) -> CellValue {
  match self.cells.get(addr.key()) {
    Some(cell) => cell.value
    None => Blank
  }
}

pub fn Sheet::set(self : Sheet, addr : CellAddr, formula : String?, value : CellValue) -> Unit raise SpreadsheetError {
  if addr.row < 0 || addr.col < 0 || addr.row >= self.rows || addr.col >= self.cols { raise Ref }
  let key = addr.key()
  if self.cells.get(key) is None { self.order.push(key) }
  self.cells.set(key, { addr, formula, value })
}

pub fn Sheet::clear(self : Sheet) -> Unit {
  self.cells.clear()
  self.order = []
}

pub extend SpreadsheetError with Eq::{equal, not_equal}
pub extend SpreadsheetError with @debug.Debug::{to_repr}
pub extend SpreadsheetError with Show::{to_string, output}
pub extend CellValue with Eq::{equal, not_equal}
pub extend CellValue with @debug.Debug::{to_repr}
pub extend CellAddr with Eq::{equal, not_equal}
pub extend CellAddr with @debug.Debug::{to_repr}
pub extend Cell with Eq::{equal, not_equal}
pub extend Cell with @debug.Debug::{to_repr}
pub extend Sheet with @debug.Debug::{to_repr}
