test "formula parser survives deterministic mutation corpus" {
  let tokens = ["A1", "B2", "1", "2.5", "+", "-", "*", "/", "^", "&", "=", "<>", "(", ")", ",", "SUM", "IF", "TRUE", "\"x\""]
  let mut seed = 7541
  for _ in 0..<600 {
    let size = 1 + seed % 12
    let parts : Array[String] = []
    for _ in 0..<size {
      seed = (seed * 1_103_515_245 + 12_345) & 0x7FFF_FFFF
      parts.push(tokens[seed % tokens.length()])
    }
    let formula = "=" + parts.join("")
    let parsed = @core.parse_formula(formula) catch { _ => continue }
    let formatted = @core.format_formula(parsed)
    let reparsed = @core.parse_formula(formatted) catch { _ => fail("formatted formula did not parse") }
    assert_eq(reparsed, parsed)
  }
}

test "long dependency chain recalculates incrementally" {
  let book = @core.Workbook::new()
  book.set_number("Sheet1", "A1", 1)
  for row in 2..=200 {
    book.set_formula("Sheet1", "A" + row.to_string(), "=A" + (row - 1).to_string() + "+1")
  }
  let _ = book.recalculate_all()
  assert_eq(book.get("Sheet1", "A200"), @core.Number(200.0))
  book.set_number("Sheet1", "A1", 10)
  let _ = book.recalculate_all()
  assert_eq(book.get("Sheet1", "A200"), @core.Number(209.0))
}

test "cross-sheet references and ranges participate in the dependency graph" {
  let book = @core.Workbook::new()
  book.add_sheet("Data", 10, 10)
  book.set_number("Data", "A1", 7)
  book.set_formula("Sheet1", "B1", "=Data!A1*2")
  for i in 1..=10 { book.set_number("Sheet1", "D" + i.to_string(), i.to_double()) }
  book.set_formula("Sheet1", "B2", "=SUM(D1:D10)")
  let _ = book.recalculate_all()
  assert_eq(book.get("Sheet1", "B1"), @core.Number(14.0))
  assert_eq(book.get("Sheet1", "B2"), @core.Number(55.0))
  let graph = book.dependency_graph()
  assert_eq(graph.edges.length() >= 11, true)
}

test "spreadsheet errors propagate through arithmetic and aggregates" {
  let book = @core.Workbook::new()
  book.set_formula("Sheet1", "A1", "=1/0+1")
  book.set_formula("Sheet1", "A2", "=SUM(1,A1,2)")
  let _ = book.recalculate_all()
  assert_eq(book.get("Sheet1", "A1"), @core.Error(@core.Div0))
  assert_eq(book.get("Sheet1", "A2"), @core.Error(@core.Div0))
}
