# MoonSheet evidence

Date: 2026-11-29. Toolchain: MoonBit 0.1.20261023 (3778465), Windows 10.0.22631 x64, Node 24.22.1, openpyxl 3.1.5.

| Gate | Command | Result |
|---|---|---|
| Check | `moon check --deny-warn` | passed |
| Tests | `moon test -j 1` | 21/21 passed |
| Function registry | `moonsheet functions` / registry test | 204 unique implementations |
| Native | `moon build --target native --release cmd/main` | passed |
| WASM | `bash web/build.sh` | passed, 275,155 bytes |
| WASM smoke | `node test/web_node_check.mjs` | D1=126, SUM=6 |
| v2 grid/xlsx contracts | `node test/web_grid_contract.mjs test/web_xlsx_contract.mjs` | 5/5 + 5/5 passed |
| Browser dependency lab | `python -I test/web_ui_smoke.py` | finance 255000; stats 147; mobile overflow 0 |
| Browser demo | local HTTP + real browser click | D1=132 rendered; `web-demo.png` captured |
| Formula cross-check | Python expected values | GCD/MEDIAN/STDEV/CORREL/TEXTJOIN/PMT/DATE/EDATE/VLOOKUP passed |
| openpyxl → MoonSheet | compressed xlsx read | values and formulas passed |
| MoonSheet → openpyxl | formulas + cached values | A3=42, A4=63 passed |
| Mutation smoke | 120 formulas + 80 xlsx byte strings | no panic |
| Benchmark | 100,000 cells, 5 runs | median 1,484,102 µs; 67,380.8 cells/s |
| Clean clone | update-free cached dependency build, check/test/native/wasm/node/crosscheck | passed |

Raw logs are under `submission/evidence/`: `check.log`, `test.log`, `native.log`, `wasm.log`, `web-node.log`, `crosscheck.log`, `clean-clone.log`, and `bench.json`.

## Environment limitations recorded honestly

- LibreOffice is not installed in this environment. xlsx interoperability is independently checked with openpyxl 3.1.5 in both directions; no LibreOffice full-pass claim is made.
- The clean clone used the existing local `moonbitlang/x@0.5.6` cache because the mooncakes registry TLS endpoint was unavailable during the MoonHTTP clean-clone attempt. The clone had no `_build` directory and rebuilt every artifact.
- The xlsx implementation is a documented subset: no macros, encryption, external links, ZIP64, data descriptors, shared formulas, styles, charts, or pivot tables.

## 独立审查整改

- 移除 `UNIQUE`、`SORT`、`FILTER`、`SEQUENCE` 四个返回标量伪结果的实现；调用明确返回 `#NAME?`，不再冒充数组/spill 语义。
- 注册表从 208 调整为 204，仍满足 200+ 唯一实现要求。
- 回归：四个名字未注册且公式调用均为 `Error(Name)`，总测试 21/21。

## 最终总验收（2026-11-30）

- 审查修复后重新执行串行 `check --deny-warn`、`test -j 1`、native release、WASM 与 CLI help，全部通过。
- 外部对拍与专项回归重新执行通过。
- 使用新的 `git clone --no-hardlinks` 从最终提交重新构建，`moon update`、check、test、native、WASM 与 smoke 全部通过。
- 原始日志：`evidence/final-gates.log`、`evidence/final-external.log`、`evidence/final-clean-clone.log`。

## 公式依赖实验室 v2（2026-11-30）

### 已执行的真实证据

| 检查 | 命令 | 实际结果 |
|---|---|---|
| grid 契约红灯 | `node test/web_grid_contract.mjs` | `2 passed, 3 failed`；旧 eval 兼容与无效输入通过，grid 三项因旧 WASM 无 `sheets` 输出而失败 |
| xlsx 契约红灯 | `node test/web_xlsx_contract.mjs` | `2 passed, 3 failed`；旧 xlsx 兼容与无效 hex 通过，xlsx-read/xlsx-write 三项因旧 WASM 不支持新协议而失败 |
| Node 语法 | `node --check web/app.js` 等 4 个文件 | 全部通过 |
| UI 静态契约 | `grep` 检查中文 lang、三类预置、焦点、reduced-motion、移动端 clip | 全部命中 |
| 外部 CDN 扫描 | `grep -R 'https?://' web --include=*.html --include=*.css --include=*.js` | 无外部 URL |

完整红灯原文与断点说明见 `.team/board.md`。本轮遵守构建禁令，未运行 `moon check/test/build` 或 `bash web/build.sh`，因此没有 v2 绿灯声明。

### 主线程待执行

```bash
bash web/build.sh
node test/web_node_check.mjs
node test/web_grid_contract.mjs
node test/web_xlsx_contract.mjs
```

预期契约：grid 5 项、xlsx 5 项全部通过；旧 eval/xlsx 协议保持兼容。浏览器需在本地 HTTP 环境检查桌面与 375px 移动端无横向溢出、键盘焦点、错误定位与 xlsx 上传/下载。

### v2 风险边界

- 新 MoonBit 源码尚未在本轮编译，主线程构建可能暴露类型或接口细节问题。
- xlsx 仍是项目既有子集，不宣称 LibreOffice 全兼容。
- 浏览器 UI 尚未在本轮真实渲染验证；静态检查不能替代视觉与交互 smoke。

## 主线程最终验收（2026-11-30）

- `moon check --deny-warn` 通过；`moon test -j 1` 21/21 通过。
- native release 与 WASM 构建通过，staged `web/main.wasm` 275,155 字节。
- Node：旧 smoke、grid 5/5、xlsx 5/5 全部通过。
- 外部对拍：公式、openpyxl 双向与 mutation smoke 4/4 组通过。
- 真实浏览器：财务模型净利润 255,000，依赖 B6/B7；统计平均值 147；公式错误 0；移动端溢出 0，控制台错误 0。
- 修复：grid 指标改为统计工作簿全部错误单元格，循环引用不再只计重算根节点。
- 原始证据：`evidence/dependency-lab-browser.json`、`dependency-lab-desktop.png`、`dependency-lab-mobile.png`。
- 最终提交 clean clone：update/check/test 21/21/native/WASM/Node grid 5/5 + xlsx 5/5/crosscheck 4/4 全部通过。

## 最终 critic 整改（2026-11-30）

- ZIP 长度改为 checked 无符号运算，拒绝回绕、越界与恶意 entry 范围。
- 增加 64 MiB 文件、4,096 entry、16 MiB 单 entry、32 MiB 总解压预算；raw DEFLATE 输出上限 16 MiB。
- 浏览器上传在读取字节前校验 64 MiB 上限。
- 公式增加 8,192 字符、256 层解析深度与 256 层 AST 深度上限，覆盖括号、函数参数、一元、幂、比较链与迭代左结合 AST。
- 主线程串行复验：check 通过；MoonBit 33/33；native/WASM 277,569 字节；Node 19/19；openpyxl/公式/mutation 4/4。
- 原始日志：`evidence/review-fix-gates.log`。

## 2026-12-05 optimization

- Made workbook formula/value updates transactional so failed writes cannot corrupt dependency state.
- Converted non-finite arithmetic results and comparisons into `#NUM!`.
- Fixed ZIP EOCD discovery for archives with comments.
- Added XML nesting limits and rejected trailing content after the root.
- Added regressions for all five cases.
- `moon check --deny-warn`: passed; `moon test -j 1`: 38/38 passed.
- Native/WASM/Node smoke: passed; staged `web/main.wasm` 277,780 bytes.
- External formula/openpyxl/mutation cross-check: 4/4 groups passed.

## 2026-12-05 critic remediation

- Allowed legal trailing XML comments and processing instructions.
- Applied `#NUM!` consistently to unary and function-level non-finite results.
- Added regressions; MoonBit tests are now 40/40.
