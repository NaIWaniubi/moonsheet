pub(all) suberror XlsxError {
  Zip(ZipError)
  Xml(XmlError)
  Unsupported(String)
  Invalid(String)
} derive(Eq, Debug)

pub impl Show for XlsxError with fn output(self : XlsxError, logger : &Logger) -> Unit {
  match self {
    Zip(error) => logger.write_string(error.to_string())
    Xml(error) => logger.write_string(error.to_string())
    Unsupported(feature) => { logger.write_string("unsupported xlsx feature: "); logger.write_string(feature) }
    Invalid(message) => { logger.write_string("invalid xlsx: "); logger.write_string(message) }
  }
}

fn text_of(data : Bytes) -> String raise XlsxError {
  @utf8.decode(data) catch { _ => raise XlsxError::Invalid("invalid UTF-8 XML") }
}

fn parse_xml_bytes(data : Bytes) -> XmlNode raise XlsxError {
  let text = text_of(data)
  parse_xml(text) catch { error => raise XlsxError::Xml(error) }
}

fn xml_text(node : XmlNode) -> String raise XlsxError {
  text_of(@utf8.encode(node.text_content()))
}

fn normalize_target(target : String) -> String {
  if target.has_prefix("/") { target[1:].to_owned() } else { "xl/" + target }
}

fn shared_strings(files : @hashmap.HashMap[String, Bytes]) -> Array[String] raise XlsxError {
  match files.get("xl/sharedStrings.xml") {
    None => []
    Some(data) => {
      let root = parse_xml_bytes(data)
      let values : Array[String] = []
      for item in root.children_named("si") { values.push(xml_text(item)) }
      values
    }
  }
}

fn parse_cell(node : XmlNode, strings : Array[String], book : @core.Workbook, sheet_name : String) -> Unit raise XlsxError {
  let reference = match node.attr("r") { Some(value) => value; None => raise XlsxError::Invalid("cell missing r attribute") }
  let addr = match @core.parse_addr(reference) { Some(addr) => addr; None => raise XlsxError::Invalid("invalid cell reference") }
  let kind = match node.attr("t") { Some(value) => value; None => "n" }
  let formula = match node.child("f") {
    Some(formula) => {
      let text = xml_text(formula)
      Some(if text.has_prefix("=") { text } else { "=" + text })
    }
    None => None
  }
  let raw = match node.child("v") { Some(value) => xml_text(value); None => "" }
  let value : @core.CellValue = match kind {
    "inlineStr" => match node.child("is") { Some(is_node) => @core.Text(xml_text(is_node)); None => @core.Text("") }
    "s" => {
      let index = @string.parse_int(raw) catch { _ => raise XlsxError::Invalid("invalid shared string index") }
      if index < 0 || index >= strings.length() { raise XlsxError::Invalid("shared string index out of range") }
      @core.Text(strings[index])
    }
    "str" => @core.Text(raw)
    "b" => @core.Bool(raw == "1")
    "e" => match @core.SpreadsheetError::parse(raw) { Some(error) => @core.Error(error); None => raise XlsxError::Invalid("unknown spreadsheet error") }
    "n" => if raw == "" { @core.Blank } else { @core.Number(@string.parse_double(raw) catch { _ => raise XlsxError::Invalid("invalid number") }) }
    _ => raise XlsxError::Unsupported("cell type " + kind)
  }
  let sheet = book.get_sheet(sheet_name) catch { error => raise XlsxError::Invalid(error.to_string()) }
  match formula {
    Some(formula) => {
      book.set_formula(sheet_name, reference, formula) catch { error => raise XlsxError::Invalid(error.to_string()) }
      sheet.set(addr, Some(formula), value) catch { error => raise XlsxError::Invalid(error.to_string()) }
    }
    None => sheet.set(addr, None, value) catch { error => raise XlsxError::Invalid(error.to_string()) }
  }
}

pub fn read_xlsx(data : Bytes) -> @core.Workbook raise XlsxError {
  let files = parse_zip(data) catch { error => raise XlsxError::Zip(error) }
  for path in files.keys() {
    if path == "xl/vbaProject.bin" || path.has_prefix("xl/externalLinks/") || path == "EncryptedPackage" {
      raise XlsxError::Unsupported(path)
    }
  }
  let workbook_data = match files.get("xl/workbook.xml") { Some(data) => data; None => raise XlsxError::Invalid("missing workbook.xml") }
  let workbook_root = parse_xml_bytes(workbook_data)
  let sheets_node = match workbook_root.child("sheets") { Some(node) => node; None => raise XlsxError::Invalid("missing sheets") }
  let rels_data = match files.get("xl/_rels/workbook.xml.rels") { Some(data) => data; None => raise XlsxError::Invalid("missing workbook relationships") }
  let rels_root = parse_xml_bytes(rels_data)
  let targets : @hashmap.HashMap[String, String] = @hashmap.HashMap([])
  for rel in rels_root.children_named("Relationship") {
    let id = match rel.attr("Id") { Some(value) => value; None => raise XlsxError::Invalid("relationship missing Id") }
    let target = match rel.attr("Target") { Some(value) => value; None => raise XlsxError::Invalid("relationship missing Target") }
    targets.set(id, normalize_target(target))
  }
  let strings = shared_strings(files)
  let book = @core.Workbook::new()
  book.reset()
  for sheet_node in sheets_node.children_named("sheet") {
    let name = match sheet_node.attr("name") { Some(value) => value; None => raise XlsxError::Invalid("sheet missing name") }
    let rel_id = match sheet_node.attr("r:id") {
      Some(value) => value
      None => match sheet_node.attr("id") { Some(value) => value; None => raise XlsxError::Invalid("sheet missing relationship id") }
    }
    let path = match targets.get(rel_id) { Some(path) => path; None => raise XlsxError::Invalid("sheet relationship not found") }
    let sheet_data = match files.get(path) { Some(data) => data; None => raise XlsxError::Invalid("missing worksheet") }
    let root = parse_xml_bytes(sheet_data)
    let sheet_data_node = match root.child("sheetData") { Some(node) => node; None => raise XlsxError::Invalid("missing sheetData") }
    book.add_sheet(name, 1_048_576, 16_384) catch { error => raise XlsxError::Invalid(error.to_string()) }
    for row in sheet_data_node.children_named("row") {
      for cell in row.children_named("c") { parse_cell(cell, strings, book, name) }
    }
  }
  book
}

fn cell_xml(cell : @core.Cell) -> String {
  let reference = cell.addr.key()
  let formula = match cell.formula {
    Some(formula) => "<f>" + xml_escape(if formula.has_prefix("=") { formula[1:].to_owned() } else { formula }) + "</f>"
    None => ""
  }
  let body = match cell.value {
    @core.Blank => formula + "<v></v>"
    @core.Number(value) => formula + "<v>" + value.to_string() + "</v>"
    @core.Text(value) => {
      if cell.formula is Some(_) { formula + "<v>" + xml_escape(value) + "</v>" } else { "<is><t>" + xml_escape(value) + "</t></is>" }
    }
    @core.Bool(value) => formula + "<v>" + (if value { "1" } else { "0" }) + "</v>"
    @core.Error(error) => formula + "<v>" + error.to_string() + "</v>"
  }
  let kind = match cell.value {
    @core.Text(_) if cell.formula is None => " inlineStr"
    @core.Text(_) => " str"
    @core.Bool(_) => " b"
    @core.Error(_) => " e"
    _ => ""
  }
  let type_attr = if kind == "" { "" } else { " t=\"" + kind.trim().to_owned() + "\"" }
  "<c r=\"" + reference + "\"" + type_attr + ">" + body + "</c>"
}

fn sheet_xml(sheet : @core.Sheet) -> String {
  let out = StringBuilder::StringBuilder()
  out.write_string("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>")
  out.write_string("<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><sheetData>")
  let mut current_row = -1
  for key in sheet.order {
    let cell = match sheet.cells.get(key) { Some(cell) => cell; None => continue }
    if cell.addr.row != current_row {
      if current_row >= 0 { out.write_string("</row>") }
      current_row = cell.addr.row
      out.write_string("<row r=\"" + (current_row + 1).to_string() + "\">")
    }
    out.write_string(cell_xml(cell))
  }
  if current_row >= 0 { out.write_string("</row>") }
  out.write_string("</sheetData></worksheet>")
  out.to_string()
}

pub fn write_xlsx(book : @core.Workbook) -> Bytes raise XlsxError {
  let names = book.sheet_names()
  if names.length() == 0 { raise XlsxError::Invalid("workbook has no sheets") }
  let content_types = StringBuilder::StringBuilder()
  content_types.write_string("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>")
  content_types.write_string("<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/><Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/>")
  for i in 0..<names.length() {
    content_types.write_string("<Override PartName=\"/xl/worksheets/sheet" + (i + 1).to_string() + ".xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>")
  }
  content_types.write_string("</Types>")

  let root_rels = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>"
  let workbook = StringBuilder::StringBuilder()
  workbook.write_string("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><sheets>")
  for i in 0..<names.length() {
    workbook.write_string("<sheet name=\"" + xml_escape(names[i]) + "\" sheetId=\"" + (i + 1).to_string() + "\" r:id=\"rId" + (i + 1).to_string() + "\"/>")
  }
  workbook.write_string("</sheets></workbook>")
  let workbook_rels = StringBuilder::StringBuilder()
  workbook_rels.write_string("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">")
  for i in 0..<names.length() {
    workbook_rels.write_string("<Relationship Id=\"rId" + (i + 1).to_string() + "\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet" + (i + 1).to_string() + ".xml\"/>")
  }
  workbook_rels.write_string("<Relationship Id=\"rId" + (names.length() + 1).to_string() + "\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/></Relationships>")
  let styles = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><styleSheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><fonts count=\"1\"><font/></fonts><fills count=\"1\"><fill><patternFill patternType=\"none\"/></fill></fills><borders count=\"1\"><border/></borders><cellStyleXfs count=\"1\"><xf/></cellStyleXfs><cellXfs count=\"1\"><xf/></cellXfs></styleSheet>"

  let entries : Array[(String, Bytes)] = [
    ("[Content_Types].xml", @utf8.encode(content_types.to_string())),
    ("_rels/.rels", @utf8.encode(root_rels)),
    ("xl/workbook.xml", @utf8.encode(workbook.to_string())),
    ("xl/_rels/workbook.xml.rels", @utf8.encode(workbook_rels.to_string())),
    ("xl/styles.xml", @utf8.encode(styles)),
  ]
  for i in 0..<names.length() {
    let sheet = book.get_sheet(names[i]) catch { error => raise XlsxError::Invalid(error.to_string()) }
    entries.push(("xl/worksheets/sheet" + (i + 1).to_string() + ".xml", @utf8.encode(sheet_xml(sheet))))
  }
  write_zip(entries)
}

pub extend XlsxError with Eq::{equal, not_equal}
pub extend XlsxError with @debug.Debug::{to_repr}
pub extend XlsxError with Show::{to_string, output}
