# MoonSheet 实施计划

## 目标

纯 MoonBit 电子表格引擎：公式 AST、依赖图、增量重算、200+ 函数、xlsx 读写 round-trip、WASM 网格编辑器。对标 HyperFormula、Excel、LibreOffice；v1 只承诺文档化公式子集，不宣称完整 Excel 兼容。

## 切片

1. **S0 契约**：包边界、错误模型、CLI/WASM 协议、CI。
2. **S1 单元格与值语义**：Number/Text/Bool/Blank/Error；A1 引用；公式词法/AST；黄金测试。
3. **S2 依赖图**：拓扑排序、环检测、脏标记、增量重算；10 万单元格基准。
4. **S3 函数库**：数学、统计、逻辑、文本、日期、查找、信息类 200+ 函数；参数/错误语义对拍。
5. **S4 xlsx**：ZIP/OOXML 子集，workbook/sheet/sharedStrings/styles； round-trip 保持公式与缓存值。
6. **S5 CLI**：`eval`、`recalc`、`xlsx2json`、`json2xlsx`、`bench`。
7. **S6 WASM**：可编辑网格、公式栏、依赖高亮、错误显示。
8. **S7 验收**：LibreOffice 同 xlsx 逐单元格对拍、负例、mutation、clean clone、review。

## 验收断言

| ID | 断言 |
|---|---|
| SH-A1 | `moon check --deny-warn` 0 warning |
| SH-A2 | `moon test -j 1` 全绿 |
| SH-A3 | 依赖图环检测与增量重算正确 |
| SH-A4 | 200+ 函数有公开清单和测试，不用空实现凑数 |
| SH-A5 | xlsx round-trip 单元格值/公式一致 |
| SH-A6 | LibreOffice 对拍脚本可复现，差异为 0 或明确白名单 |
| SH-A7 | 100,000 单元格 benchmark 有原始输出 |
| SH-A8 | native + WASM + clean clone 通过 |

## 风险与回滚

- OOXML 格式面广：v1 支持无宏 `.xlsx` 的常用子集，明确拒绝加密、VBA、外部链接。
- 函数语义差异必须记录来源；不能同时模仿 Excel 和 LibreOffice 的矛盾行为。
- 格式变更升版本；旧 fixture 永久保留。
