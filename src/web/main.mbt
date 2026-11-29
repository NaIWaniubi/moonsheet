fn error_json(message : String) -> String {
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

fn decode_hex(text : String) -> Bytes? {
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

fn value_json(value : @core.CellValue) -> Json {
  match value {
    @core.Blank => Json::null()
    @core.Number(number) => @json.to_json(number)
    @core.Text(text) => Json::string(text)
    @core.Bool(bool) => @json.to_json(bool)
    @core.Error(error) => Json::string(error.to_string())
  }
}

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

fn main {
  let args = @env.args()
  if args.length() < 3 || (args[1] != "eval" && args[1] != "xlsx") {
    println(error_json("usage: moonsheet-web eval FORMULA_HEX | xlsx XLSX_HEX"))
    return
  }
  let data = match decode_hex(args[2]) { Some(data) => data; None => { println(error_json("invalid hex input")); return } }
  if args[1] == "xlsx" {
    println(xlsx_summary(data))
  } else {
    let formula = @utf8.decode(data) catch { _ => { println(error_json("formula is not UTF-8")); return } }
    println(eval_formula(formula))
  }
}
