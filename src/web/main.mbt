fn eval_formula(formula : String) -> String {
  let book = @core.Workbook::new()
  book.set_number("Sheet1", "A1", 3) catch { error => return error_json(error.to_string()) }
  book.set_number("Sheet1", "B1", 42) catch { error => return error_json(error.to_string()) }
  book.set_formula("Sheet1", "D1", formula) catch { error => return error_json(error.to_string()) }
  let errors = book.recalculate_all()
  let fields : Map[String, Json] = Map([])
  fields["formula"] = Json::string(formula)
  fields["value"] = value_json(book.get("Sheet1", "D1"))
  fields["errors"] = @json.to_json(errors.length())
  Json::object(fields).stringify(indent=2)
}

fn xlsx_summary(data : Bytes) -> String {
  let book = @xlsx.read_xlsx(data) catch { error => return error_json(error.to_string()) }
  let sheets : Array[Json] = []
  for name in book.sheet_names() {
    let sheet = book.get_sheet(name) catch { error => return error_json(error.to_string()) }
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
  Json::object(root).stringify(indent=2)
}

fn usage() -> String {
  error_json("usage: moonsheet-web grid GRID_JSON | xlsx-read XLSX_HEX | xlsx-write GRID_JSON | eval FORMULA_HEX | xlsx XLSX_HEX")
}

fn main {
  let args = @env.args()
  if args.length() < 3 {
    println(usage())
    return
  }
  match args[1] {
    "grid" => println(grid_json(args[2]))
    "xlsx-write" => println(xlsx_write_json(args[2]))
    "eval" => {
      let data = match decode_hex(args[2]) { Some(data) => data; None => { println(error_json("invalid hex input")); return } }
      let formula = @utf8.decode(data) catch { _ => { println(error_json("formula is not UTF-8")); return } }
      println(eval_formula(formula))
    }
    "xlsx" => {
      let data = match decode_hex(args[2]) { Some(data) => data; None => { println(error_json("invalid hex input")); return } }
      println(xlsx_summary(data))
    }
    "xlsx-read" => {
      let data = match decode_hex(args[2]) { Some(data) => data; None => { println(error_json("invalid hex input")); return } }
      println(xlsx_read_json(data))
    }
    _ => println(usage())
  }
}
