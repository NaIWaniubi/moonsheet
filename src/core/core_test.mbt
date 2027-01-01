test "cell addresses roundtrip across column boundaries" {
  assert_eq(@core.CellAddr::{ col: 0, row: 0 }.key(), "A1")
  assert_eq(@core.CellAddr::{ col: 25, row: 25 }.key(), "Z26")
  assert_eq(@core.CellAddr::{ col: 26, row: 26 }.key(), "AA27")
  assert_eq(@core.parse_addr("$AA$27"), Some(@core.CellAddr::{ col: 26, row: 26 }))
  assert_eq(@core.parse_addr("A0"), None)
}

test "formula parser honors precedence and absolute references" {
  let expr = @core.parse_formula("=1+2*3")
  assert_eq(@core.format_formula(expr), "(1+(2*3))")
  let parsed_again = @core.parse_formula(@core.format_formula(expr))
  assert_eq(parsed_again, expr)
  let refs = @core.collect_refs(@core.parse_formula("=Sheet1!$A$1+B2"))
  assert_eq(refs.length(), 2)
  assert_eq(refs[0].sheet, Some("Sheet1"))
  assert_eq(refs[0].col, 0)
  assert_eq(refs[1].col, 1)
  assert_eq(refs[1].row, 1)
}

test "formula parser supports quoted sheets, ranges, and strings" {
  let expr = @core.parse_formula("='Sheet 1'!A1:A2&\"x\"")
  assert_eq(@core.collect_refs(expr).length(), 2)
  assert_eq(@core.format_formula(@core.parse_formula("=\"a\"\"b\"")), "\"a\"\"b\"")
}

test "workbook recalculates formulas and incremental dependents" {
  let book = @core.Workbook::new()
  book.set_number("Sheet1", "A1", 2)
  book.set_formula("Sheet1", "A2", "=A1*3")
  book.set_formula("Sheet1", "A3", "=A2+1")
  let _ = book.recalculate_all()
  assert_eq(book.get("Sheet1", "A2"), @core.Number(6.0))
  assert_eq(book.get("Sheet1", "A3"), @core.Number(7.0))
  book.set_number("Sheet1", "A1", 4)
  let _ = book.recalculate_all()
  assert_eq(book.get("Sheet1", "A2"), @core.Number(12.0))
  assert_eq(book.get("Sheet1", "A3"), @core.Number(13.0))
}

test "workbook detects cycles and division by zero" {
  let book = @core.Workbook::new()
  book.set_formula("Sheet1", "A1", "=B1")
  book.set_formula("Sheet1", "B1", "=A1")
  let errors = book.recalculate_all()
  assert_eq(errors.length() >= 1, true)
  assert_eq(book.get("Sheet1", "A1"), @core.Error(@core.CircularRef))
  assert_eq(book.get("Sheet1", "B1"), @core.Error(@core.CircularRef))
  book.set_formula("Sheet1", "C1", "=1/0")
  let _ = book.recalculate_all()
  assert_eq(book.get("Sheet1", "C1"), @core.Error(@core.Div0))
}

test "workbook evaluates ranges, lazy IF, and text functions" {
  let book = @core.Workbook::new()
  book.set_number("Sheet1", "A1", 1)
  book.set_number("Sheet1", "A2", 2)
  book.set_number("Sheet1", "A3", 3)
  book.set_formula("Sheet1", "B1", "=SUM(A1:A3)")
  book.set_formula("Sheet1", "B2", "=IF(FALSE,1/0,42)")
  book.set_formula("Sheet1", "B3", "=UPPER(\"moon\")")
  book.set_formula("Sheet1", "B4", "=IFERROR(1/0,7)")
  let _ = book.recalculate_all()
  assert_eq(book.get("Sheet1", "B1"), @core.Number(6.0))
  assert_eq(book.get("Sheet1", "B2"), @core.Number(42.0))
  assert_eq(book.get("Sheet1", "B3"), @core.Text("MOON"))
  assert_eq(book.get("Sheet1", "B4"), @core.Number(7.0))
}

test "dependency graph records formula precedents" {
  let book = @core.Workbook::new()
  book.set_number("Sheet1", "A1", 1)
  book.set_formula("Sheet1", "B1", "=A1+1")
  let graph = book.dependency_graph()
  assert_eq(graph.nodes.length(), 1)
  assert_eq(graph.edges.length(), 1)
  assert_eq(graph.edges[0].0, "Sheet1!B1")
  assert_eq(graph.edges[0].1, "Sheet1!A1")
}

test "failed formula updates do not mutate the dependency graph" {
  let book = @core.Workbook::new()
  book.set_number("Sheet1", "A1", 1)
  book.set_formula("Sheet1", "B1", "=A1+1")
  let before = book.dependency_graph()
  let _ = book.set_formula("Sheet1", "A1001", "=A1") catch { _ => () }
  assert_eq(book.dependency_graph(), before)
}

test "arithmetic overflow becomes a spreadsheet numeric error" {
  let book = @core.Workbook::new()
  book.set_formula("Sheet1", "A1", "=1E308*1E308")
  let _ = book.recalculate_all()
  assert_eq(book.get("Sheet1", "A1"), @core.Error(@core.Num))
}

test "function and unary overflow become spreadsheet numeric errors" {
  let book = @core.Workbook::new()
  book.set_formula("Sheet1", "A1", "=POW(10,1000)")
  book.set_formula("Sheet1", "A2", "=SUM(1E308,1E308)")
  let _ = book.recalculate_all()
  assert_eq(book.get("Sheet1", "A1"), @core.Error(@core.Num))
  assert_eq(book.get("Sheet1", "A2"), @core.Error(@core.Num))
}

test "invalid formulas report an offset" {
  let _ = @core.parse_formula("=1+") catch { error =>
    {
      assert_eq(error, @core.ParseError::Failure("expected expression", 2))
      return
    }
  }
  fail("invalid formula accepted")
}
