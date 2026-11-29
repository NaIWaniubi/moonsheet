# MoonSheet evidence

Date: 2026-11-29. Toolchain: MoonBit 0.1.20261023 (3778465), Windows 10.0.22631 x64, Node 24.22.1, openpyxl 3.1.5.

| Gate | Command | Result |
|---|---|---|
| Check | `moon check --deny-warn` | passed |
| Tests | `moon test -j 1` | 21/21 passed |
| Function registry | `moonsheet functions` / registry test | 204 unique implementations |
| Native | `moon build --target native --release cmd/main` | passed |
| WASM | `bash web/build.sh` | passed, 240,865 bytes |
| WASM smoke | `node test/web_node_check.mjs` | D1=126, SUM=6 |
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
