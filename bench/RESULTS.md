# MoonSheet benchmark

Command:

```bash
moon build --target native --release cmd/main
_build/native/release/build/cmd/main/main.exe bench --cells 100000
```

The benchmark creates 100,000 independent formula cells, recalculates them through the dependency/dirty queue, and records five runs in `submission/evidence/bench.json`.

| Metric | Result |
|---|---:|
| Cells | 100,000 |
| Errors | 0 |
| Median elapsed | 1,484,102 µs |
| Median throughput | 67,380.8 cells/s |

The dirty queue uses a HashMap membership set plus an append-only array cursor, avoiding quadratic front-removal behavior.
