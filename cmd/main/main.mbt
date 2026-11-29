fn[T] fail(message : String) -> T {
  let fields : Map[String, Json] = Map([])
  fields["error"] = Json::string(message)
  println(Json::object(fields).stringify())
  @sys.exit(2)
  abort("unreachable")
}

fn option(args : Array[String], name : String) -> String? {
  for i in 0..<args.length() {
    if args[i] == name && i + 1 < args.length() { return Some(args[i + 1]) }
  }
  None
}

fn field(map : Map[String, Json], name : String) -> Json {
  match map.get(name) { Some(value) => value; None => fail("missing field: " + name) }
}

fn value_json(value : @core.CellValue) -> Json {
  match value {
    @core.Blank => Json::null()
    @core.Number(number) => @json.to_json(number)
    @core.Text(text) => Json::string(text)
    @core.Bool(bool) => @json.to_json(bool)
    @core.Error(error) => {
      let fields : Map[String, Json] = Map([])
      fields["error"] = Json::string(error.to_string())
      Json::object(fields)
    }
  }
}

fn parse_value(json : Json) -> @core.CellValue {
  match json {
    Null => @core.Blank
    Number(value, ..) => @core.Number(value)
    String(value) => @core.Text(value)
    True => @core.Bool(true)
    False => @core.Bool(false)
    Object(fields) => match fields.get("error") {
      Some(String(text)) => match @core.SpreadsheetError::parse(text) { Some(error) => @core.Error(error); None => fail("unknown spreadsheet error") }
      _ => fail("invalid error value")
    }
    _ => fail("invalid cell value")
  }
}

fn workbook_json(book : @core.Workbook) -> Json {
  let sheets : Array[Json] = []
  for name in book.sheet_names() {
    let sheet = book.get_sheet(name) catch { error => { fail(error.to_string()); return Json::null() } }
    let cells : Array[Json] = []
    for key in sheet.order {
      let cell = match sheet.cells.get(key) { Some(cell) => cell; None => continue }
      let fields : Map[String, Json] = Map([])
      fields["cell"] = Json::string(cell.addr.key())
      fields["value"] = value_json(cell.value)
      match cell.formula { Some(formula) => fields["formula"] = Json::string(formula); None => () }
      cells.push(Json::object(fields))
    }
    let sheet_fields : Map[String, Json] = Map([])
    sheet_fields["name"] = Json::string(name)
    sheet_fields["cells"] = Json::array(cells)
    sheets.push(Json::object(sheet_fields))
  }
  let root : Map[String, Json] = Map([])
  root["sheets"] = Json::array(sheets)
  Json::object(root)
}

fn parse_workbook(json : String) -> @core.Workbook {
  let parsed = @json.parse(json) catch { _ => fail("invalid workbook JSON") }
  let root = match parsed { Object(root) => root; _ => fail("workbook JSON must be an object") }
  let sheets = match field(root, "sheets") { Array(sheets) => sheets; _ => fail("sheets must be an array") }
  let book = @core.Workbook::new()
  book.reset()
  for sheet_json in sheets {
    let sheet_fields = match sheet_json { Object(fields) => fields; _ => fail("sheet must be an object") }
    let name = match field(sheet_fields, "name") { String(name) => name; _ => fail("sheet name must be a string") }
    book.add_sheet(name, 1_048_576, 16_384) catch { error => fail(error.to_string()) }
    let cells = match field(sheet_fields, "cells") { Array(cells) => cells; _ => fail("cells must be an array") }
    for cell_json in cells {
      let cell_fields = match cell_json { Object(fields) => fields; _ => fail("cell must be an object") }
      let address = match field(cell_fields, "cell") { String(address) => address; _ => fail("cell address must be a string") }
      let value = parse_value(field(cell_fields, "value"))
      match cell_fields.get("formula") {
        Some(String(formula)) => book.set_formula(name, address, formula) catch { error => fail(error.to_string()) }
        Some(Null) => book.set_value(name, address, value) catch { error => fail(error.to_string()) }
        Some(_) => fail("formula must be a string or null")
        None => book.set_value(name, address, value) catch { error => fail(error.to_string()) }
      }
    }
  }
  book
}

fn command_xlsx2json(args : Array[String]) -> Unit {
  let input = match option(args, "--in") { Some(path) => path; None => fail("--in is required") }
  let data = @fs.read_file_to_bytes(input) catch { _ => fail("cannot read xlsx") }
  let book = @xlsx.read_xlsx(data) catch { error => { fail(error.to_string()); return } }
  let json = workbook_json(book).stringify(indent=2)
  match option(args, "--out") {
    Some(path) => @fs.write_string_to_file(path, json) catch { _ => fail("cannot write JSON") }
    None => println(json)
  }
}

fn command_json2xlsx(args : Array[String]) -> Unit {
  let input = match option(args, "--in") { Some(path) => path; None => fail("--in is required") }
  let output = match option(args, "--out") { Some(path) => path; None => fail("--out is required") }
  let json = @fs.read_file_to_string(input) catch { _ => fail("cannot read JSON") }
  let book = parse_workbook(json)
  let data = @xlsx.write_xlsx(book) catch { error => { fail(error.to_string()); return } }
  @fs.write_bytes_to_file(output, data) catch { _ => fail("cannot write xlsx") }
  println("{\"output\":\"" + output + "\"}")
}

fn command_recalc(args : Array[String]) -> Unit {
  let input = match option(args, "--in") { Some(path) => path; None => fail("--in is required") }
  let output = match option(args, "--out") { Some(path) => path; None => fail("--out is required") }
  let data = @fs.read_file_to_bytes(input) catch { _ => fail("cannot read xlsx") }
  let book = @xlsx.read_xlsx(data) catch { error => { fail(error.to_string()); return } }
  let errors = book.recalculate_all()
  let saved = @xlsx.write_xlsx(book) catch { error => { fail(error.to_string()); return } }
  @fs.write_bytes_to_file(output, saved) catch { _ => fail("cannot write xlsx") }
  let fields : Map[String, Json] = Map([])
  fields["output"] = Json::string(output)
  fields["errors"] = Json::array(errors.map(value_json))
  println(Json::object(fields).stringify(indent=2))
}

fn command_eval(args : Array[String]) -> Unit {
  let input = match option(args, "--file") { Some(path) => path; None => fail("--file is required") }
  let sheet = match option(args, "--sheet") { Some(value) => value; None => "Sheet1" }
  let cell = match option(args, "--cell") { Some(value) => value; None => fail("--cell is required") }
  let json = @fs.read_file_to_string(input) catch { _ => fail("cannot read workbook JSON") }
  let book = parse_workbook(json)
  let _ = book.recalculate_all()
  let fields : Map[String, Json] = Map([])
  fields["sheet"] = Json::string(sheet)
  fields["cell"] = Json::string(cell)
  fields["value"] = value_json(book.get(sheet, cell))
  println(Json::object(fields).stringify(indent=2))
}

fn command_bench(args : Array[String]) -> Unit {
  let text = match option(args, "--cells") { Some(value) => value; None => "100000" }
  let cells = @string.parse_int(text) catch { _ => fail("--cells must be an integer") }
  if cells <= 0 { fail("--cells must be positive") }
  let book = @core.Workbook::new()
  book.reset()
  book.add_sheet("Sheet1", cells + 1, 1) catch { error => fail(error.to_string()) }
  let clock = @bench.monotonic_clock_start()
  for i in 0..<cells {
    let address = @core.col_name(0) + (i + 1).to_string()
    book.set_formula("Sheet1", address, "=" + (i + 1).to_string() + "*2") catch { error => fail(error.to_string()) }
  }
  let errors = book.recalculate_all()
  let elapsed_us = @bench.monotonic_clock_end(clock)
  let fields : Map[String, Json] = Map([])
  fields["cells"] = @json.to_json(cells.to_double())
  fields["errors"] = @json.to_json(errors.length().to_double())
  fields["elapsed_us"] = @json.to_json(elapsed_us)
  fields["cells_per_second"] = @json.to_json(if elapsed_us > 0 { cells.to_double() * 1_000_000.0 / elapsed_us } else { 0.0 })
  println(Json::object(fields).stringify(indent=2))
}

fn command_functions(_args : Array[String]) -> Unit {
  let names = @core.registry().keys().to_array()
  names.sort()
  println(Json::array(names.map(Json::string)).stringify(indent=2))
}

fn main {
  let args = @env.args()
  if args.length() < 2 { fail("usage: moonsheet eval|recalc|xlsx2json|json2xlsx|bench|functions ..."); return }
  match args[1] {
    "xlsx2json" => command_xlsx2json(args)
    "json2xlsx" => command_json2xlsx(args)
    "recalc" => command_recalc(args)
    "eval" => command_eval(args)
    "bench" => command_bench(args)
    "functions" => command_functions(args)
    "--help" | "-h" => println("moonsheet eval|recalc|xlsx2json|json2xlsx|bench|functions")
    _ => fail("unknown command: " + args[1])
  }
}
