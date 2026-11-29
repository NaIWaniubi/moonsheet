# MoonSheet

**纯 MoonBit 电子表格引擎：公式 AST、204 个函数、增量依赖重算、xlsx 子集、native CLI 与 WASM 公式工作台。**

MoonSheet 用同一套 MoonBit 核心完成单元格值语义、公式解析、依赖图、循环检测、增量重算、函数求值和 OOXML/ZIP 读写，可构建为 native 与 WASM。

## 快速开始

```bash
moon update
moon check --deny-warn
moon test -j 1
moon build --target native --release cmd/main

bin=_build/native/release/build/cmd/main/main.exe
$bin eval --file fixtures/workbook.json --sheet Sheet1 --cell A4
$bin json2xlsx --in fixtures/workbook.json --out /tmp/workbook.xlsx
$bin recalc --in /tmp/workbook.xlsx --out /tmp/recalc.xlsx
$bin xlsx2json --in /tmp/recalc.xlsx
$bin functions
$bin bench --cells 100000
```

成功输出 JSON；协议或文件错误退出码为 2。

## 已实现

- Number/Text/Bool/Blank/Error 单元格语义，A1/`$A$1`/`Sheet!A1`/带引号工作表引用。
- 公式词法与 AST：算术、幂、比较、`&`、百分比、括号、区域、函数调用、错误偏移。
- 依赖图、拓扑式脏标记、循环引用检测、增量重算、跨工作表引用。
- **204 个唯一函数**：数学、统计、文本、逻辑、信息、查找、日期、金融；注册表测试审计数量与唯一性。
- xlsx 常用子集：ZIP stored/deflate、workbook/worksheet/sharedStrings/styles、inline string、公式与缓存值。
- native CLI、WASM 公式工作台、Node smoke、openpyxl 双向对拍和随机输入变异测试。

## 浏览器演示

```bash
bash web/build.sh
cd web
python -m http.server 8080
```

打开 `http://127.0.0.1:8080`，编辑 D1 公式，MoonBit WASM 核心会重新解析并计算。页面展示 A1=3、B1=42 的固定输入与实时 JSON 结果。

```bash
node test/web_node_check.mjs
```

## 验证

| 检查 | 结果 |
|---|---|
| MoonBit 测试 | **21/21** |
| 函数注册表 | **204** 个唯一实现 |
| openpyxl → MoonSheet | 压缩 xlsx、公式、单元格读取通过 |
| MoonSheet → openpyxl | 公式与缓存值 42/63 读取通过 |
| 公式外部对拍 | GCD/MEDIAN/STDEV/CORREL/TEXTJOIN/PMT/DATE/EDATE/VLOOKUP 通过 |
| 变异测试 | 120 组公式 + 80 组 xlsx 随机字节，无 panic |
| native + WASM + Node + browser | 通过 |
| 100,000 单元格基准 | 原始样本见 `submission/evidence/bench.json` |

```bash
python3 -I scripts/crosscheck.py
node test/web_node_check.mjs
```

## 边界

- v1 不支持宏、加密、外部链接、ZIP64、data descriptor、共享公式、样式/图表/透视表和完整 Excel 计算引擎。
- 日期函数使用 Excel 1900 日期系统；`TODAY`/`NOW` 使用平台毫秒时钟。
- 文本 B 系列函数按 Unicode 字符而非字节实现；金融/统计函数实现文档化子集。
- 当前环境未安装 LibreOffice，因此 xlsx 外部对拍使用 openpyxl，不宣称 LibreOffice 全通过。

## 许可证

Apache-2.0。依赖 `moonbitlang/x` 0.5.6（Apache-2.0）提供文件、环境与进程辅助。

## 数组函数边界

`UNIQUE`、`SORT`、`FILTER`、`SEQUENCE` 需要数组值与 spill 语义，当前标量 v1 求值器不支持，已从注册表移除并返回 `#NAME?`。
