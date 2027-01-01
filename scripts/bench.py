#!/usr/bin/env python3

"""Run the MoonSheet 100k-cell benchmark and print reproducible statistics."""
from __future__ import annotations

import sys as _sys
try:
    _sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    _sys.stderr.reconfigure(encoding="utf-8", errors="replace")
except Exception:
    pass

import json
import statistics
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

def _native_bin() -> Path:
    base = ROOT / "_build/native/release/build/cmd/main"
    exe = base / "main.exe"
    return exe if exe.exists() else base / "main"
CLI = _native_bin()


def main() -> None:
    if not CLI.exists():
        raise SystemExit("native CLI not found; run moon build --target native --release cmd/main")
    samples = [json.loads(subprocess.check_output([str(CLI), "bench", "--cells", "100000"], text=True)) for _ in range(5)]
    result = {
        "cells": 100000,
        "runs": len(samples),
        "median_elapsed_us": statistics.median(sample["elapsed_us"] for sample in samples),
        "median_cells_per_second": statistics.median(sample["cells_per_second"] for sample in samples),
        "samples": samples,
    }
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
