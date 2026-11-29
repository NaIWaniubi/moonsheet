pub using @core {
  type Expr,
  type RefExpr,
  type UnaryOp,
  type BinaryOp,
  type ParseError,
}

pub fn parse_formula(input : String) -> @core.Expr raise @core.ParseError {
  @core.parse_formula(input)
}

pub fn collect_refs(expr : @core.Expr) -> Array[@core.RefExpr] {
  @core.collect_refs(expr)
}

pub fn format_formula(expr : @core.Expr) -> String {
  @core.format_formula(expr)
}
