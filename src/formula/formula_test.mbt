test "formula compatibility package parses and formats" {
  let expr = @formula.parse_formula("=A1+2")
  assert_eq(@formula.format_formula(expr), "(A1+2)")
  assert_eq(@formula.collect_refs(expr).length(), 1)
}
