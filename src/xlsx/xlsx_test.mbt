test "xlsx roundtrip preserves sheets, values, formulas, and errors" {
  let book = @core.Workbook::new()
  book.set_text("Sheet1", "A1", "hello & <world>")
  book.set_number("Sheet1", "A2", 42)
  book.set_bool("Sheet1", "A3", true)
  book.set_formula("Sheet1", "A4", "=A2*2")
  book.set_value("Sheet1", "A5", @core.Error(@core.Div0))
  book.add_sheet("Second", 10, 10)
  book.set_text("Second", "B2", "second")
  let _ = book.recalculate_all()
  let bytes = @xlsx.write_xlsx(book)
  let restored = @xlsx.read_xlsx(bytes)
  assert_eq(restored.get("Sheet1", "A1"), @core.Text("hello & <world>"))
  assert_eq(restored.get("Sheet1", "A2"), @core.Number(42.0))
  assert_eq(restored.get("Sheet1", "A3"), @core.Bool(true))
  assert_eq(restored.get("Sheet1", "A4"), @core.Number(84.0))
  assert_eq(restored.cell_formula("Sheet1", "A4"), Some("=A2*2"))
  assert_eq(restored.get("Sheet1", "A5"), @core.Error(@core.Div0))
  assert_eq(restored.get("Second", "B2"), @core.Text("second"))
}

test "zip writer and reader roundtrip stored entries" {
  let entries : Array[(String, Bytes)] = [("a.txt", b"alpha"), ("b.bin", b"\x00\x01\x02")]
  let archive = @xlsx.write_zip(entries)
  let files = @xlsx.parse_zip(archive)
  assert_eq(files.get("a.txt").unwrap().to_array(), b"alpha".to_array())
  assert_eq(files.get("b.bin").unwrap().to_array(), b"\x00\x01\x02".to_array())
}

test "xml parser decodes attributes, entities, and nested text" {
  let root = @xlsx.parse_xml("<root a=\"x&amp;y\"><child>hello &lt;world&gt;</child></root>")
  assert_eq(root.attr("a"), Some("x&y"))
  let child = root.child("child").unwrap()
  assert_eq(child.text_content(), "hello <world>")
}
