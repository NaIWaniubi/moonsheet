test "functions compatibility package exposes the full registry" {
  assert_eq(@functions.registry().length(), 208)
}
