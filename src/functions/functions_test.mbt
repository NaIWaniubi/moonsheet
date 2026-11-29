test "functions compatibility package exposes the full registry" {
  let functions = @functions.registry()
  assert_eq(functions.length(), 204)
  for name in ["UNIQUE", "SORT", "FILTER", "SEQUENCE"] {
    assert_eq(functions.contains(name), false)
  }
}
