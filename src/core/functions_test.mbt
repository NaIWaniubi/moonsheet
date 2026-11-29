test "function registry exposes at least 200 unique implementations" {
  let functions = @core.registry()
  assert_eq(functions.length(), 208)
  assert_eq(functions.keys().to_array().length(), functions.length())
  for name in ["SUM", "GCD", "MEDIAN", "TEXTJOIN", "XLOOKUP", "DATE", "PMT"] {
    assert_eq(functions.contains(name), true)
  }
}

test "extended math, text, lookup, date, and financial functions evaluate" {
  let book = @core.Workbook::new()
  book.set_formula("Sheet1", "A1", "=GCD(12,18)")
  book.set_formula("Sheet1", "A2", "=DEC2HEX(255)")
  book.set_formula("Sheet1", "A3", "=ROMAN(4)")
  book.set_formula("Sheet1", "A4", "=MEDIAN(1,2,3)")
  book.set_formula("Sheet1", "A5", "=STDEV(1,2,3)")
  book.set_number("Sheet1", "D1", 1)
  book.set_number("Sheet1", "D2", 2)
  book.set_number("Sheet1", "D3", 3)
  book.set_number("Sheet1", "E1", 2)
  book.set_number("Sheet1", "E2", 4)
  book.set_number("Sheet1", "E3", 6)
  book.set_formula("Sheet1", "A6", "=CORREL(D1:D3,E1:E3)")
  book.set_formula("Sheet1", "A7", "=TEXTJOIN(\"-\",TRUE,\"a\",\"b\")")
  book.set_formula("Sheet1", "A8", "=PMT(0,10,1000)")
  book.set_formula("Sheet1", "A9", "=DATE(2024,1,31)")
  book.set_formula("Sheet1", "A10", "=EDATE(A9,1)")
  let _ = book.recalculate_all()
  assert_eq(book.get("Sheet1", "A1"), @core.Number(6.0))
  assert_eq(book.get("Sheet1", "A2"), @core.Text("FF"))
  assert_eq(book.get("Sheet1", "A3"), @core.Text("IV"))
  assert_eq(book.get("Sheet1", "A4"), @core.Number(2.0))
  assert_eq(book.get("Sheet1", "A5"), @core.Number(1.0))
  assert_eq(book.get("Sheet1", "A6"), @core.Number(1.0))
  assert_eq(book.get("Sheet1", "A7"), @core.Text("a-b"))
  assert_eq(book.get("Sheet1", "A8"), @core.Number(-100.0))
  assert_eq(book.get("Sheet1", "A9"), @core.Number(45322.0))
  assert_eq(book.get("Sheet1", "A10"), @core.Number(45351.0))
}

test "lookup functions consume two-dimensional ranges" {
  let book = @core.Workbook::new()
  book.set_number("Sheet1", "A1", 1)
  book.set_number("Sheet1", "A2", 2)
  book.set_number("Sheet1", "A3", 3)
  book.set_number("Sheet1", "B1", 10)
  book.set_number("Sheet1", "B2", 20)
  book.set_number("Sheet1", "B3", 40)
  book.set_formula("Sheet1", "C1", "=VLOOKUP(2,A1:B3,2,FALSE)")
  book.set_formula("Sheet1", "C2", "=XLOOKUP(3,A1:A3,B1:B3)")
  let _ = book.recalculate_all()
  assert_eq(book.get("Sheet1", "C1"), @core.Number(20.0))
  assert_eq(book.get("Sheet1", "C2"), @core.Number(40.0))
}
