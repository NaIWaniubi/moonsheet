# MoonSheet 接口契约（v1）

## 核心（`@moonsheet.core`）

```mbt
pub(all) suberror SpreadsheetError {
  Null, Div0, Value, Ref, Name, Num, NA, GettingData, CircularRef
}
pub(all) enum CellValue {
  Blank
  Number(Double)
  Text(String)
  Bool(Bool)
  Error(SpreadsheetError)
}
pub(all) struct CellAddr { col : Int, row : Int }
pub(all) struct Cell {
  addr : CellAddr
  formula : String?
  value : CellValue
}
pub(all) struct Sheet {
  name : String
  rows : Int
  cols : Int
  mut cells : HashMap[String, Cell]
  mut order : Array[String]
}
pub(all) struct Workbook { /* sheets, dependencies, dirty state, function registry */ }
```

地址为 0-based；`CellAddr::key()` 输出 A1 形式，`parse_addr` 支持 `$A$1`。

## 公式（`@moonsheet.core`）

```mbt
pub(all) struct RefExpr { sheet : String?, col : Int, row : Int }
pub(all) enum UnaryOp { Plus, Neg, Percent }
pub(all) enum BinaryOp {
  Add, Sub, Mul, Div, Pow, Concat,
  Eq, Ne, Lt, Le, Gt, Ge
}
pub(all) enum Expr {
  Literal(CellValue)
  Ref(RefExpr)
  Unary(UnaryOp, Expr)
  Binary(BinaryOp, Expr, Expr)
  Call(String, Array[Expr])
  Range(Expr, Expr)
}
pub fn parse_formula(input : String) -> Expr raise ParseError
pub fn collect_refs(expr : Expr) -> Array[RefExpr]
pub fn format_formula(expr : Expr) -> String
```

支持算术、幂、比较、`&`、百分比、括号、A1/`$A$1`/`Sheet!A1`/`'Sheet Name'!A1`、区域、函数调用与错误 offset。

## 工作簿（`@moonsheet.core`）

```mbt
pub fn Workbook::new() -> Workbook
pub fn Workbook::reset(self : Workbook) -> Unit
pub fn Workbook::add_sheet(self : Workbook, name : String, rows : Int, cols : Int) -> Unit raise SheetError
pub fn Workbook::set_formula(self : Workbook, sheet : String, cell : String, formula : String) -> Unit raise SheetError
pub fn Workbook::set_value(self : Workbook, sheet : String, cell : String, value : CellValue) -> Unit raise SheetError
pub fn Workbook::recalculate(self : Workbook, dirty : Array[String]) -> Array[CellValue]
pub fn Workbook::recalculate_all(self : Workbook) -> Array[CellValue]
pub fn Workbook::get(self : Workbook, sheet : String, cell : String) -> CellValue
pub fn Workbook::dependency_graph(self : Workbook) -> Graph
```

公式以 `=` 开头；环返回 `#CIRC!`，未知名返回 `#NAME?`，除零返回 `#DIV/0!`，越界返回 `#REF!`。重算只处理脏单元及其依赖者。

## 函数库（`@moonsheet.core`）

```mbt
pub(all) struct FunctionArg {
  values : Array[CellValue]
  rows : Int
  cols : Int
}
pub(all) struct FunctionSpec {
  name : String
  min_args : Int
  max_args : Int
  eval : (Array[FunctionArg]) -> CellValue
}
pub fn registry() -> HashMap[String, FunctionSpec]
```

注册表包含 204 个唯一实现，覆盖数学、统计、文本、逻辑、信息、查找、日期与金融。测试审计数量、唯一性和代表性语义。

## xlsx（`@moonsheet.xlsx`）

```mbt
pub fn read_xlsx(data : Bytes) -> Workbook raise XlsxError
pub fn write_xlsx(book : Workbook) -> Bytes raise XlsxError
pub fn parse_zip(data : Bytes) -> HashMap[String, Bytes] raise ZipError
pub fn write_zip(entries : Array[(String, Bytes)]) -> Bytes
```

v1 支持无宏 `.xlsx` 的 workbook/sheet/sharedStrings/styles 基础子集、inline string、公式与缓存值；支持 ZIP stored 与 raw DEFLATE。拒绝加密、VBA、外部链接、ZIP64 与 data descriptor。

## CLI

```text
moonsheet eval --file workbook.json --sheet Sheet1 --cell A1
moonsheet recalc --in input.xlsx --out output.xlsx
moonsheet xlsx2json --in input.xlsx --out output.json
moonsheet json2xlsx --in input.json --out output.xlsx
moonsheet bench --cells 100000
moonsheet functions
```

JSON 工作簿格式：

```json
{"sheets":[{"name":"Sheet1","cells":[{"cell":"A1","value":1},{"cell":"A2","formula":"=A1*2","value":null}]}]}
```

## WASM

`moonsheet-web eval FORMULA_HEX` 在固定 A1=3、B1=42 的工作簿中计算公式并输出 JSON；`moonsheet-web xlsx XLSX_HEX` 在 WASM 中读取 xlsx 并输出摘要。浏览器只负责公式栏与结果展示。

## 数组函数边界

`UNIQUE`、`SORT`、`FILTER`、`SEQUENCE` 需要数组值与 spill 语义，当前标量 v1 求值器不支持，已从注册表移除并返回 `#NAME?`。
