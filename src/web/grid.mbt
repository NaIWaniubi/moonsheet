pub(all) suberror GridError {
  Invalid(String)
}

pub impl Show for GridError with fn output(self : GridError, logger : &Logger) -> Unit {
  match self {
    Invalid(message) => logger.write_string(message)
  }
}

pub extend GridError with Show::{to_string, output}

struct GridCellInput {
  sheet : String
  addr : String
  formula : String?
  value : @core.CellValue
}

struct GridSheetInput {
  name : String
  cells : Array[GridCellInput]
}

struct RecalcMetrics {
  dirty_before : Int
  recalculated : Int
  dirty_after : Int
  errors : Int
  duration_ms : Int
}

fn json_field(value : Json, name : String) -> Json? {
  match value {
    Object(fields) => fields.get(name)
    _ => None
  }
}

fn json_string(value : Json) -> String? {
  match value { String(text) => Some(text); _ => None }
}

fn input_value(value : Json) -> @core.CellValue? {
  match value {
    Null => Some(@core.Blank)
    True => Some(@core.Bool(true))
    False => Some(@core.Bool(false))
    Number(number, ..) => Some(@core.Number(number))
    String(text) => {
      let parsed = match @core.SpreadsheetError::parse(text) { Some(error) => @core.Error(error); None => @core.Text(text) }
      Some(parsed)
    }
    _ => None
  }
}

fn parse_grid_cell(value : Json, default_sheet : String) -> GridCellInput raise GridError {
  let sheet = match json_field(value, "sheet") {
    Some(field) => match json_string(field) { Some(name) => name; None => raise GridError::Invalid("单元格 sheet 必须是字符串") }
    None => default_sheet
  }
  let addr = match json_field(value, "addr") {
    Some(field) => match json_string(field) { Some(addr) => addr; None => raise GridError::Invalid("单元格 addr 必须是字符串") }
    None => raise GridError::Invalid("单元格缺少 addr")
  }
  if @core.parse_addr(addr) is None { raise GridError::Invalid("无效单元格地址：" + addr) }
  let formula = match json_field(value, "formula") {
    Some(field) => match field { Null => None; String(text) => Some(text); _ => raise GridError::Invalid("单元格 formula 必须是字符串或 null") }
    None => None
  }
  let cell_value = match json_field(value, "value") {
    Some(field) => match input_value(field) { Some(cell_value) => cell_value; None => raise GridError::Invalid("单元格 value 类型无效") }
    None => @core.Blank
  }
  { sheet, addr, formula, value: cell_value }
}

fn parse_grid_cells(value : Json, sheet : String) -> Array[GridCellInput] raise GridError {
  let items = match value { Array(items) => items; _ => raise GridError::Invalid("cells 必须是数组") }
  let out : Array[GridCellInput] = []
  for item in items { out.push(parse_grid_cell(item, sheet)) }
  out
}

fn parse_grid(input : String) -> Array[GridSheetInput] raise GridError {
  let root = @json.parse(input) catch { _ => raise GridError::Invalid("无效 JSON") }
  match root {
    Object(_) => ()
    _ => raise GridError::Invalid("网格根节点必须是对象")
  }
  match json_field(root, "sheets") {
    Some(sheet_value) => {
      let items = match sheet_value { Array(items) => items; _ => raise GridError::Invalid("sheets 必须是数组") }
      if items.length() == 0 { raise GridError::Invalid("sheets 不能为空") }
      let sheets : Array[GridSheetInput] = []
      for item in items {
        let name = match json_field(item, "name") {
          Some(field) => match json_string(field) { Some(name) => name; None => raise GridError::Invalid("工作表 name 必须是字符串") }
          None => raise GridError::Invalid("工作表缺少 name")
        }
        let cells = match json_field(item, "cells") { Some(field) => parse_grid_cells(field, name); None => [] }
        sheets.push({ name, cells })
      }
      sheets
    }
    None => {
      let name = match json_field(root, "sheet") {
        Some(field) => match json_string(field) { Some(name) => name; None => raise GridError::Invalid("sheet 必须是字符串") }
        None => "Sheet1"
      }
      let cells = match json_field(root, "cells") { Some(field) => parse_grid_cells(field, name); None => [] }
      [{ name, cells }]
    }
  }
}

fn sheet_dimensions(cells : Array[GridCellInput]) -> (Int, Int) {
  let mut rows = 1
  let mut cols = 1
  for input in cells {
    match @core.parse_addr(input.addr) {
      Some(addr) => {
        rows = rows.max(addr.row + 1)
        cols = cols.max(addr.col + 1)
      }
      None => ()
    }
  }
  (rows.max(1000), cols.max(26))
}

fn workbook_from_grid(input : String) -> @core.Workbook raise GridError {
  let sheets = parse_grid(input)
  let book = @core.Workbook::new()
  book.reset()
  for sheet in sheets {
    let (rows, cols) = sheet_dimensions(sheet.cells)
    book.add_sheet(sheet.name, rows, cols) catch { error => raise GridError::Invalid(error.to_string()) }
    for input in sheet.cells {
      match input.formula {
        Some(formula) => book.set_formula(input.sheet, input.addr, formula) catch { error => raise GridError::Invalid(input.sheet + "!" + input.addr + ": " + error.to_string()) }
        None => book.set_value(input.sheet, input.addr, input.value) catch { error => raise GridError::Invalid(input.sheet + "!" + input.addr + ": " + error.to_string()) }
      }
    }
  }
  book
}

fn recalculate_with_metrics(book : @core.Workbook) -> RecalcMetrics {
  let dirty_before = book.dirty_cells().length()
  let start = @env.now()
  let _ = book.recalculate_all()
  let end = @env.now()
  let graph = book.dependency_graph()
  let mut error_count = 0
  for name in book.sheet_names() {
    let sheet = book.get_sheet(name) catch { _ => continue }
    for key in sheet.order {
      match sheet.cells.get(key) {
        Some(cell) => if cell.value.is_error() { error_count += 1 }
        None => ()
      }
    }
  }
  let duration_ms = if end >= start { (end - start).to_int() } else { 0 }
  {
    dirty_before,
    recalculated: graph.nodes.length(),
    dirty_after: book.dirty_cells().length(),
    errors: error_count,
    duration_ms,
  }
}

fn metrics_json(metrics : RecalcMetrics) -> Json {
  let fields : Map[String, Json] = Map([])
  fields["dirtyBefore"] = @json.to_json(metrics.dirty_before)
  fields["recalculated"] = @json.to_json(metrics.recalculated)
  fields["dirtyAfter"] = @json.to_json(metrics.dirty_after)
  fields["errors"] = @json.to_json(metrics.errors)
  fields["durationMs"] = @json.to_json(metrics.duration_ms)
  Json::object(fields)
}

fn display_key(key : String, current_sheet : String) -> String {
  match key.split_once("!") {
    Some((sheet, addr)) => if sheet == current_sheet { addr.to_owned() } else { key }
    None => key
  }
}

fn dependency_json(book : @core.Workbook, sheet : String, cell : String, dependents : Bool) -> Json {
  let keys = if dependents { book.dependents_of(sheet, cell) } else { book.dependencies_of(sheet, cell) }
  let displayed = keys.map(fn(key) { display_key(key, sheet) })
  displayed.sort()
  Json::array(displayed.map(fn(key) { Json::string(key) }))
}

fn cell_json(book : @core.Workbook, sheet_name : String, cell : @core.Cell, recalculated : Bool, dirty : Bool) -> Json {
  let fields : Map[String, Json] = Map([])
  fields["addr"] = Json::string(cell.addr.key())
  fields["formula"] = option_string_json(cell.formula)
  fields["value"] = match cell.value { @core.Error(_) => Json::null(); _ => value_json(cell.value) }
  fields["error"] = match cell.value { @core.Error(error) => Json::string(error.to_string()); _ => Json::null() }
  fields["dependencies"] = dependency_json(book, sheet_name, cell.addr.key(), false)
  fields["dependents"] = dependency_json(book, sheet_name, cell.addr.key(), true)
  fields["dirty"] = @json.to_json(dirty)
  fields["recalculated"] = @json.to_json(recalculated)
  Json::object(fields)
}

fn workbook_json(book : @core.Workbook, metrics : RecalcMetrics) -> String {
  let graph = book.dependency_graph()
  let dirty = book.dirty_cells()
  let sheets : Array[Json] = []
  for name in book.sheet_names() {
    let sheet = book.get_sheet(name) catch { _ => continue }
    let cells : Array[Json] = []
    for key in sheet.order {
      let cell = match sheet.cells.get(key) { Some(cell) => cell; None => continue }
      let qualified = name + "!" + cell.addr.key()
      cells.push(cell_json(book, name, cell, graph.nodes.contains(qualified), dirty.contains(qualified)))
    }
    let sheet_fields : Map[String, Json] = Map([])
    sheet_fields["name"] = Json::string(name)
    sheet_fields["cells"] = Json::array(cells)
    sheets.push(Json::object(sheet_fields))
  }
  let root : Map[String, Json] = Map([])
  root["sheets"] = Json::array(sheets)
  root["metrics"] = metrics_json(metrics)
  Json::object(root).stringify(indent=2)
}

/// 无状态网格协议：构建工作簿、全量重算并返回依赖实验室快照。
pub fn grid_json(input : String) -> String {
  let book = workbook_from_grid(input) catch { error => return error_json(error.to_string()) }
  let metrics = recalculate_with_metrics(book)
  workbook_json(book, metrics)
}

/// xlsx 读取协议：字节解析、核心重算与网格投影均在 MoonBit 内完成。
pub fn xlsx_read_json(data : Bytes) -> String {
  let book = @xlsx.read_xlsx(data) catch { error => return error_json(error.to_string()) }
  let metrics = recalculate_with_metrics(book)
  workbook_json(book, metrics)
}

/// xlsx 写入协议：复用核心工作簿与写包器，返回宿主可保存的十六进制字节。
pub fn xlsx_write_json(input : String) -> String {
  let book = workbook_from_grid(input) catch { error => return error_json(error.to_string()) }
  let metrics = recalculate_with_metrics(book)
  let data = @xlsx.write_xlsx(book) catch { error => return error_json(error.to_string()) }
  let fields : Map[String, Json] = Map([])
  fields["xlsx"] = Json::string(encode_hex(data))
  fields["metrics"] = metrics_json(metrics)
  Json::object(fields).stringify()
}
