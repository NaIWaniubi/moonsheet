# MoonSheet 接口契约（v1）

## 核心类型（`@moonsheet.core`）

```mbt
pub enum CellValue {
  Blank
  Number(Double)
  Text(String)
  Bool(Bool)
  Error(SpreadsheetError)
}
pub enum SpreadsheetError {
  Null, Div0, Value, Ref, Name, Num, NA, GettingData
}
pub struct CellAddr { col : Int, row : Int }
pub struct Cell {
  addr : CellAddr
  formula : String?
  value : CellValue
}
pub struct Sheet {
  name : String
  rows : Int
  cols : Int
  mut cells : HashMap[String, Cell]
}
pub struct Workbook { sheets : Array[Sheet] }
```

## 公式（`@moonsheet.formula`）

```mbt
pub enum Expr {
  Literal(CellValue)
  Ref(RefExpr)
  Unary(UnaryOp, Expr)
  Binary(BinaryOp, Expr, Expr)
  Call(String, Array[Expr])
  Range(Expr, Expr)
}
pub fn parse_formula(input : String) -> Result[Expr, ParseError] raise
pub fn collect_refs(expr : Expr) -> Array[RefExpr>
pub fn format_formula(expr : Expr) -> String
```

支持：算术、比较、文本连接 `&`、括号、A1/$A$1/Sheet!A1 引用、区域、函数调用。错误带 offset。

## 工作簿（`@moonsheet.core`）

```mbt
pub fn Workbook::new() -> Workbook
pub fn Workbook::set_formula(self : Workbook, sheet : String, cell : String, formula : String) -> Result[Unit, SheetError] raise
pub fn Workbook::set_value(self : Workbook, sheet : String, cell : String, value : CellValue) -> Unit
pub fn Workbook::recalculate(self : Workbook, dirty : Array[String]) -> Array[RecalcError]
pub fn Workbook::get(self : Workbook, sheet : String, cell : String) -> CellValue
pub fn Workbook::dependency_graph(self : Workbook) -> Graph
```

语义：公式以 `=` 开头；环返回 `CircularRef`；未知名返回 `#NAME?`；除零返回 `#DIV/0!`；引用越界返回 `#REF!`。

## 函数库（`@moonsheet.functions`）

```mbt
pub fn registry() -> HashMap[String, FunctionSpec]
pub struct FunctionSpec {
  name : String
  min_args : Int
  max_args : Int
  eval : fn(Array[CellValue]) -> CellValue
}
```

首批必须覆盖：SUM/AVERAGE/MIN/MAX/COUNT/COUNTA/IF/IFERROR/AND/OR/NOT/ROUND/ABS/SQRT/POW/MOD/INT/TRUNC/LEFT/RIGHT/MID/LEN/UPPER/LOWER/TRIM/CONCAT/TEXT/VLOOKUP/HLOOKUP/INDEX/MATCH/SUMIF/COUNTIF/AVERAGEIF/DATE/YEAR/MONTH/DAY/TODAY/NOW。200+ 目标通过公开函数清单和测试审计，禁止别名重复计数。

## xlsx（`@moonsheet.xlsx`）

```mbt
pub fn read_xlsx(data : Bytes) -> Result[Workbook, XlsxError] raise
pub fn write_xlsx(workbook : Workbook) -> Bytes raise XlsxError
```

v1 子集：无宏 `.xlsx`；`xl/workbook.xml`、`xl/worksheets/sheetN.xml`、`sharedStrings.xml`、`styles.xml` 的基础子集；公式与缓存值往返。拒绝加密、VBA、外部链接并返回明确错误。

## CLI

```text
moonsheet eval --file workbook.json --sheet Sheet1 --cell A1
moonsheet recalc --in input.xlsx --out output.xlsx
moonsheet xlsx2json --in input.xlsx --out output.json
moonsheet json2xlsx --in input.json --out output.xlsx
moonsheet bench --cells 100000
```

成功 stdout 为 JSON；错误退出码 2。

## WASM

导出 `create`、`set_cell`、`recalc`、`get_cell`、`load_xlsx`、`save_xlsx` 字符串协议；浏览器只负责网格和公式栏，不实现计算语义。
