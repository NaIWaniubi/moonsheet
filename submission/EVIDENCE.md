# MoonSheet evidence

Date: 2026-11-29. Toolchain: MoonBit 0.1.20261023 (3778465), Windows 10.0.22631 x64, Node 24.22.1, openpyxl 3.1.5.

| Gate | Command | Result |
|---|---|---|
| Check | `moon check --deny-warn` | passed |
| Tests | `moon test -j 1` | 20/20 passed |
| Function registry | `moonsheet functions` / registry test | 208 unique implementations |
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
