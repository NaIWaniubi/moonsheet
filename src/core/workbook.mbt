pub(all) suberror SheetError {
  Parse(ParseError)
  SheetNotFound(String)
  InvalidCell(String)
} derive(Eq, Debug)

pub impl Show for SheetError with fn output(self : SheetError, logger : &Logger) -> Unit {
  match self {
    Parse(error) => logger.write_string(error.to_string())
    SheetNotFound(name) => { logger.write_string("sheet not found: "); logger.write_string(name) }
    InvalidCell(cell) => { logger.write_string("invalid cell: "); logger.write_string(cell) }
  }
}

pub(all) struct Graph {
  nodes : Array[String]
  edges : Array[(String, String)]
} derive(Eq, Debug)

pub(all) struct Workbook {
  mut sheets : @hashmap.HashMap[String, Sheet]
  mut sheet_order : Array[String]
  active_sheet : String
  mut dependencies : @hashmap.HashMap[String, Array[String]]
  mut dependents : @hashmap.HashMap[String, Array[String]]
  mut dirty : Array[String]
  mut dirty_set : @hashmap.HashMap[String, Bool]
  mut visiting : Array[String]
  functions : @hashmap.HashMap[String, FunctionSpec]
} derive(Debug)

fn cell_key(sheet : String, addr : CellAddr) -> String {
  sheet + "!" + addr.key()
}

fn split_key(key : String) -> (String, CellAddr)? {
  match key.split_once("!") {
    Some((sheet, addr)) => {
      match parse_addr(addr.to_owned()) {
        Some(addr) => Some((sheet.to_owned(), addr))
        None => None
      }
    }
    None => None
  }
}

fn add_unique(values : Array[String], value : String) -> Unit {
  if !values.contains(value) { values.push(value) }
}

fn range_refs(expr : Expr, current_sheet : String) -> Array[String] raise SpreadsheetError {
  let refs : Array[String] = []
  fn walk(expr : Expr, current_sheet : String, refs : Array[String]) -> Unit raise SpreadsheetError {
    match expr {
      Ref(reference) => refs.push(cell_key(match reference.sheet { Some(sheet) => sheet; None => current_sheet }, { col: reference.col, row: reference.row }))
      Unary(_, inner) => walk(inner, current_sheet, refs)
      Binary(_, left, right) => { walk(left, current_sheet, refs); walk(right, current_sheet, refs) }
      Call(_, args) => for arg in args { walk(arg, current_sheet, refs) }
      Range(left, right) => {
        match (left, right) {
          (Ref(first), Ref(last)) => {
            let first_sheet = match first.sheet { Some(sheet) => sheet; None => current_sheet }
            let last_sheet = match last.sheet { Some(sheet) => sheet; None => current_sheet }
            if first_sheet != last_sheet { raise Ref }
            let col_start = first.col.min(last.col)
            let col_end = first.col.max(last.col)
            let row_start = first.row.min(last.row)
            let row_end = first.row.max(last.row)
            let count = (col_end - col_start + 1) * (row_end - row_start + 1)
            if count > 100_000 { raise Ref }
            for row in row_start..=(row_end) {
              for col in col_start..=(col_end) {
                refs.push(cell_key(first_sheet, { col, row }))
              }
            }
          }
          _ => raise Value
        }
      }
      Literal(_) => ()
    }
  }
  walk(expr, current_sheet, refs)
  refs
}

pub fn Workbook::new() -> Workbook {
  let sheet = Sheet::new("Sheet1", 1000, 26)
  let sheets : @hashmap.HashMap[String, Sheet] = @hashmap.HashMap([])
  sheets.set(sheet.name, sheet)
  {
    sheets,
    sheet_order: [sheet.name],
    active_sheet: sheet.name,
    dependencies: @hashmap.HashMap([]),
    dependents: @hashmap.HashMap([]),
    dirty: [],
    dirty_set: @hashmap.HashMap([]),
    visiting: [],
    functions: registry(),
  }
}

pub fn Workbook::reset(self : Workbook) -> Unit {
  self.sheets.clear()
  self.sheet_order = []
  self.dependencies.clear()
  self.dependents.clear()
  self.dirty = []
  self.dirty_set.clear()
  self.visiting = []
}

pub fn Workbook::add_sheet(self : Workbook, name : String, rows : Int, cols : Int) -> Unit raise SheetError {
  if name == "" { raise SheetError::InvalidCell(name) }
  if self.sheets.get(name) is Some(_) { raise SheetError::SheetNotFound(name) }
  let sheet = Sheet::new(name, rows, cols)
  self.sheets.set(name, sheet)
  self.sheet_order.push(name)
}

pub fn Workbook::sheet_names(self : Workbook) -> Array[String] {
  self.sheet_order
}

pub fn Workbook::get_sheet(self : Workbook, name : String) -> Sheet raise SheetError {
  match self.sheets.get(name) {
    Some(sheet) => sheet
    None => raise SheetError::SheetNotFound(name)
  }
}

fn Workbook::remove_dependencies(self : Workbook, key : String) -> Unit {
  match self.dependencies.get(key) {
    Some(old) => {
      for precedent in old {
        match self.dependents.get(precedent) {
          Some(users) => {
            let next : Array[String] = []
            for user in users { if user != key { next.push(user) } }
            self.dependents.set(precedent, next)
          }
          None => ()
        }
      }
    }
    None => ()
  }
  self.dependencies.remove(key)
}

fn Workbook::mark_dirty(self : Workbook, key : String) -> Unit {
  let queue : Array[String] = [key]
  let seen : Array[String] = []
  let mut index = 0
  while index < queue.length() {
    let current = queue[index]
    index += 1
    if seen.contains(current) { continue }
    seen.push(current)
    if !self.dirty_set.contains(current) {
      self.dirty_set.set(current, true)
      self.dirty.push(current)
    }
    match self.dependents.get(current) {
      Some(users) => for user in users { queue.push(user) }
      None => ()
    }
  }
}

pub fn Workbook::set_formula(
  self : Workbook,
  sheet_name : String,
  cell : String,
  formula : String,
) -> Unit raise SheetError {
  let sheet = self.get_sheet(sheet_name)
  let addr = match parse_addr(cell) { Some(addr) => addr; None => raise SheetError::InvalidCell(cell) }
  let expr = parse_formula(formula) catch { error => raise SheetError::Parse(error) }
  let key = cell_key(sheet_name, addr)
  let refs = range_refs(expr, sheet_name) catch { error => raise SheetError::Parse(ParseError::Failure(error.to_string(), 0)) }
  sheet.set(addr, Some(if formula.has_prefix("=") { formula } else { "=" + formula }), Blank) catch { error => raise SheetError::Parse(ParseError::Failure(error.to_string(), 0)) }
  self.remove_dependencies(key)
  self.dependencies.set(key, refs)
  for precedent in refs {
    let users = match self.dependents.get(precedent) { Some(users) => users; None => { let users : Array[String] = []; users } }
    add_unique(users, key)
    self.dependents.set(precedent, users)
  }
  self.mark_dirty(key)
}

pub fn Workbook::set_value(
  self : Workbook,
  sheet_name : String,
  cell : String,
  value : CellValue,
) -> Unit raise SheetError {
  let sheet = self.get_sheet(sheet_name)
  let addr = match parse_addr(cell) { Some(addr) => addr; None => raise SheetError::InvalidCell(cell) }
  let key = cell_key(sheet_name, addr)
  sheet.set(addr, None, value) catch { error => raise SheetError::Parse(ParseError::Failure(error.to_string(), 0)) }
  self.remove_dependencies(key)
  self.mark_dirty(key)
}

pub fn Workbook::set_number(self : Workbook, sheet : String, cell : String, value : Double) -> Unit raise SheetError {
  self.set_value(sheet, cell, Number(value))
}

pub fn Workbook::set_text(self : Workbook, sheet : String, cell : String, value : String) -> Unit raise SheetError {
  self.set_value(sheet, cell, Text(value))
}

pub fn Workbook::set_bool(self : Workbook, sheet : String, cell : String, value : Bool) -> Unit raise SheetError {
  self.set_value(sheet, cell, Bool(value))
}

fn Workbook::resolve_ref(self : Workbook, current_sheet : String, reference : RefExpr) -> CellValue {
  let sheet_name = match reference.sheet { Some(sheet) => sheet; None => current_sheet }
  let sheet = match self.sheets.get(sheet_name) { Some(sheet) => sheet; None => return Error(Ref) }
  if reference.row < 0 || reference.col < 0 || reference.row >= sheet.rows || reference.col >= sheet.cols {
    return Error(Ref)
  }
  self.eval_cell(cell_key(sheet_name, { col: reference.col, row: reference.row }))
}

fn finite(value : Double) -> Bool {
  let bits = value.reinterpret_as_uint64()
  (bits & 0x7FF0000000000000UL) != 0x7FF0000000000000UL
}

fn number_result(value : Double) -> CellValue raise SpreadsheetError {
  if !finite(value) { raise Num }
  Number(value)
}

fn compare_values(left : CellValue, right : CellValue) -> Int raise SpreadsheetError {
  if left.is_error() { raise match left { Error(error) => error; _ => Value } }
  if right.is_error() { raise match right { Error(error) => error; _ => Value } }
  match (left, right) {
    (Blank, Blank) => 0
    (Blank, _) => -1
    (_, Blank) => 1
    (Number(a), Number(b)) => {
      if !finite(a) || !finite(b) { raise Num }
      if a < b { -1 } else if a > b { 1 } else { 0 }
    }
    (Text(a), Text(b)) => {
      let a = a.to_lower()
      let b = b.to_lower()
      if a < b { -1 } else if a > b { 1 } else { 0 }
    }
    (Bool(a), Bool(b)) => if a == b { 0 } else if a { 1 } else { -1 }
    (Number(_), _) => -1
    (_, Number(_)) => 1
    (Text(_), _) => -1
    (_, Text(_)) => 1
    _ => 0
  }
}

fn Workbook::eval_expr(self : Workbook, current_sheet : String, expr : Expr) -> CellValue raise SpreadsheetError {
  match expr {
    Literal(value) => value
    Ref(reference) => self.resolve_ref(current_sheet, reference)
    Range(_, _) => raise Value
    Unary(op, inner) => {
      let value = self.eval_expr(current_sheet, inner)
      match op {
        Plus => value
        Neg => number_result(-value.to_number())
        Percent => number_result(value.to_number() / 100.0)
      }
    }
    Binary(op, left, right) => {
      let left = self.eval_expr(current_sheet, left)
      let right = self.eval_expr(current_sheet, right)
      match op {
        Add => {
          let a = left.to_number()
          let b = right.to_number()
          number_result(a + b)
        }
        Sub => {
          let a = left.to_number()
          let b = right.to_number()
          number_result(a - b)
        }
        Mul => {
          let a = left.to_number()
          let b = right.to_number()
          number_result(a * b)
        }
        Div => {
          let a = left.to_number()
          let divisor = right.to_number()
          if divisor == 0 { raise Div0 }
          number_result(a / divisor)
        }
        Pow => {
          let a = left.to_number()
          let b = right.to_number()
          number_result(@math.pow(a, b))
        }
        Concat => Text(left.to_text() + right.to_text())
        Eq | Ne | Lt | Le | Gt | Ge => {
          let order = compare_values(left, right)
          Bool(match op { Eq => order == 0; Ne => order != 0; Lt => order < 0; Le => order <= 0; Gt => order > 0; Ge => order >= 0; _ => false })
        }
      }
    }
    Call(name, args) => self.eval_call(current_sheet, name, args)
  }
}

fn Workbook::eval_range_arg(self : Workbook, current_sheet : String, expr : Expr) -> FunctionArg raise SpreadsheetError {
  match expr {
    Range(left, right) => {
      match (left, right) {
        (Ref(first), Ref(last)) => {
          let sheet_name = match first.sheet { Some(sheet) => sheet; None => current_sheet }
          let other_sheet = match last.sheet { Some(sheet) => sheet; None => current_sheet }
          if sheet_name != other_sheet { raise Ref }
          let sheet = match self.sheets.get(sheet_name) { Some(sheet) => sheet; None => raise Ref }
          let col_start = first.col.min(last.col)
          let col_end = first.col.max(last.col)
          let row_start = first.row.min(last.row)
          let row_end = first.row.max(last.row)
          if col_start < 0 || row_start < 0 || col_end >= sheet.cols || row_end >= sheet.rows { raise Ref }
          let values : Array[CellValue] = []
          for row in row_start..=(row_end) {
            for col in col_start..=(col_end) {
              values.push(self.resolve_ref(current_sheet, RefExpr::{ sheet: Some(sheet_name), col, row }))
            }
          }
          FunctionArg::{ values, rows: row_end - row_start + 1, cols: col_end - col_start + 1 }
        }
        _ => raise Value
      }
    }
    _ => {
      let value = self.eval_expr(current_sheet, expr)
      FunctionArg::{ values: [value], rows: 1, cols: 1 }
    }
  }
}

fn Workbook::eval_call(self : Workbook, current_sheet : String, name : String, args : Array[Expr]) -> CellValue raise SpreadsheetError {
  if name == "IF" {
    if args.length() < 2 { raise Value }
    let condition_value = self.eval_expr(current_sheet, args[0])
    let condition = condition_value.to_bool()
    if condition {
      self.eval_expr(current_sheet, args[1])
    } else if args.length() >= 3 {
      self.eval_expr(current_sheet, args[2])
    } else {
      Bool(false)
    }
  } else if name == "IFERROR" {
    if args.length() < 2 { raise Value }
    let first = self.eval_expr(current_sheet, args[0]) catch { _ => Error(Value) }
    if first.is_error() { self.eval_expr(current_sheet, args[1]) } else { first }
  } else {
    let spec = match self.functions.get(name) { Some(spec) => spec; None => raise Name }
    if args.length() < spec.min_args || (spec.max_args >= 0 && args.length() > spec.max_args) { raise Value }
    let values : Array[FunctionArg] = []
    for arg in args {
      let value = self.eval_range_arg(current_sheet, arg)
      values.push(value)
    }
    let result = (spec.eval)(values)
    match result {
      Number(value) if !finite(value) => Error(Num)
      _ => result
    }
  }
}

pub fn Workbook::eval_cell(self : Workbook, key : String) -> CellValue {
  if self.visiting.contains(key) { return Error(CircularRef) }
  let (sheet_name, addr) = match split_key(key) {
    Some(parts) => parts
    None => { self.dirty_set.remove(key); return Error(Ref) }
  }
  let sheet = match self.sheets.get(sheet_name) {
    Some(sheet) => sheet
    None => { self.dirty_set.remove(key); return Error(Ref) }
  }
  let cell = match sheet.cells.get(addr.key()) {
    Some(cell) => cell
    None => { self.dirty_set.remove(key); return Blank }
  }
  match cell.formula {
    None => {
      self.dirty_set.remove(key)
      cell.value
    }
    Some(formula) => {
      if !self.dirty_set.contains(key) { return cell.value }
      let expr = parse_formula(formula) catch { _ =>
        {
          sheet.set(addr, Some(formula), Error(Name)) catch { _ => () }
          self.dirty_set.remove(key)
          return Error(Name)
        }
      }
      self.visiting.push(key)
      let value = self.eval_expr(sheet_name, expr) catch { error => Error(error) }
      let _ = self.visiting.pop()
      sheet.set(addr, Some(formula), value) catch { _ => () }
      self.dirty_set.remove(key)
      value
    }
  }
}

pub fn Workbook::recalculate(self : Workbook, dirty : Array[String]) -> Array[CellValue] {
  for key in dirty {
    if !self.dirty_set.contains(key) {
      self.dirty_set.set(key, true)
      self.dirty.push(key)
    }
  }
  let evaluated : Array[String] = []
  let mut index = 0
  while index < self.dirty.length() {
    let key = self.dirty[index]
    index += 1
    if self.dirty_set.contains(key) {
      evaluated.push(key)
      let _ = self.eval_cell(key)
    }
  }
  self.dirty = self.dirty.filter(fn(key) { self.dirty_set.contains(key) })
  let errors : Array[CellValue] = []
  for key in evaluated {
    match split_key(key) {
      Some((sheet_name, addr)) => {
        match self.sheets.get(sheet_name) {
          Some(sheet) => {
            let value = sheet.get(addr)
            if value.is_error() { errors.push(value) }
          }
          None => ()
        }
      }
      None => ()
    }
  }
  errors
}

pub fn Workbook::recalculate_all(self : Workbook) -> Array[CellValue] {
  let keys = self.dependencies.keys().to_array()
  self.recalculate(keys)
}

pub fn Workbook::get(self : Workbook, sheet : String, cell : String) -> CellValue {
  let addr = match parse_addr(cell) { Some(addr) => addr; None => return Error(Ref) }
  self.eval_cell(cell_key(sheet, addr))
}

pub fn Workbook::dependency_graph(self : Workbook) -> Graph {
  let nodes = self.dependencies.keys().to_array()
  let edges : Array[(String, String)] = []
  for key in nodes {
    match self.dependencies.get(key) {
      Some(precedents) => for precedent in precedents { edges.push((key, precedent)) }
      None => ()
    }
  }
  Graph::{ nodes, edges }
}

/// 返回当前仍被标记为脏的单元格键快照，供协议层报告真实重算状态。
pub fn Workbook::dirty_cells(self : Workbook) -> Array[String] {
  let out : Array[String] = []
  for key in self.dirty {
    if self.dirty_set.contains(key) { out.push(key) }
  }
  out
}

/// 返回指定单元格的直接前驱引用快照。
pub fn Workbook::dependencies_of(self : Workbook, sheet : String, cell : String) -> Array[String] {
  let addr = match parse_addr(cell) { Some(addr) => addr; None => return [] }
  let key = cell_key(sheet, addr)
  let out : Array[String] = []
  match self.dependencies.get(key) {
    Some(refs) => for reference in refs { out.push(reference) }
    None => ()
  }
  out
}

/// 返回指定单元格的直接被依赖者快照。
pub fn Workbook::dependents_of(self : Workbook, sheet : String, cell : String) -> Array[String] {
  let addr = match parse_addr(cell) { Some(addr) => addr; None => return [] }
  let key = cell_key(sheet, addr)
  let out : Array[String] = []
  match self.dependents.get(key) {
    Some(users) => for user in users { out.push(user) }
    None => ()
  }
  out
}

pub fn Workbook::cell_formula(self : Workbook, sheet : String, cell : String) -> String? {
  let addr = match parse_addr(cell) { Some(addr) => addr; None => return None }
  let sheet = match self.sheets.get(sheet) { Some(sheet) => sheet; None => return None }
  match sheet.cells.get(addr.key()) { Some(cell) => cell.formula; None => None }
}

pub extend SheetError with Eq::{equal, not_equal}
pub extend SheetError with @debug.Debug::{to_repr}
pub extend SheetError with Show::{to_string, output}
pub extend Graph with Eq::{equal, not_equal}
pub extend Graph with @debug.Debug::{to_repr}
pub extend Workbook with @debug.Debug::{to_repr}
