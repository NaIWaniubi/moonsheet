# MoonSheet 申报书底稿

## 项目名称

MoonSheet — 纯 MoonBit 电子表格引擎与公式工作台

## 痛点

MoonBit 生态缺少可嵌入、可编 WASM 的电子表格计算核心。现有方案往往依赖大型桌面软件、平台绑定或外部进程，难以在 native CLI、浏览器和自动化流水线之间复用同一套公式与依赖语义。

## 方案

实现单元格值模型、公式词法/AST、依赖图与增量重算、204 个函数、xlsx ZIP/OOXML 子集，并提供 native CLI 与 WASM 公式工作台。计算语义全部位于 MoonBit 核心，浏览器只负责网格与公式栏。

## 生态增量

- 一份核心同时构建 native 与 WASM，便于嵌入工具、教育和自动化场景。
- 204 个唯一函数按数学、统计、文本、逻辑、信息、查找、日期、金融分类，注册表测试防重复凑数。
- 增量重算基于依赖图与脏标记，支持循环引用和 Excel 错误值。
- xlsx 读写使用纯 MoonBit ZIP/DEFLATE 与 OOXML 子集，可被 openpyxl 独立读取。
- CLI 输出稳定 JSON，适合脚本、CI 和抓包式调试。

## 验证

- 40/40 MoonBit 测试通过。
- openpyxl 双向对拍：压缩 xlsx 读取、公式与缓存值写出均通过。
- GCD/MEDIAN/STDEV/CORREL/TEXTJOIN/PMT/DATE/EDATE/VLOOKUP 等外部公式对拍通过。
- 120 组公式与 80 组 xlsx 随机字节变异无 panic。
- native、WASM、Node smoke、真实浏览器演示与 clean clone 通过。
- 100,000 单元格基准保留 5 次原始样本。

## 演示

`eval` 直接计算公式；`json2xlsx`/`recalc`/`xlsx2json` 展示完整文件链路；WASM 页面编辑 D1 公式并即时显示 132 等计算结果。

## 边界

v1 是文档化的电子表格子集，不实现宏、加密、外部链接、ZIP64、共享公式、样式、图表或完整 Excel 引擎；当前环境无 LibreOffice，使用 openpyxl 作为独立格式对拍工具。
