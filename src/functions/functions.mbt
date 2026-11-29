pub using @core {
  type FunctionSpec,
  type FunctionArg,
}

pub fn registry() -> @hashmap.HashMap[String, @core.FunctionSpec] {
  @core.registry()
}
