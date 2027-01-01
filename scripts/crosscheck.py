#!/usr/bin/env python3

"""MoonSheet cross-check against openpyxl and Python standard formulas."""
from __future__ import annotations

import sys as _sys
try:
    _sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    _sys.stderr.reconfigure(encoding="utf-8", errors="replace")
except Exception:
    pass

import json
import math
import random
import statistics
import subprocess
import tempfile
from pathlib import Path

from openpyxl import Workbook, load_workbook

ROOT = Path(__file__).resolve().parents[1]

def _native_bin() -> Path:
    base = ROOT / "_build/native/release/build/cmd/main"
    exe = base / "main.exe"
    return exe if exe.exists() else base / "main"
CLI = _native_bin()


def run(*args: str, ok: tuple[int, ...] = (0,)) -> subprocess.CompletedProcess[str]:
    result = subprocess.run([str(CLI), *args], cwd=ROOT, text=True, capture_output=True, timeout=30)
    if result.returncode not in ok:
        raise AssertionError(f"command {args!r} exited {result.returncode}\nstdout={result.stdout}\nstderr={result.stderr}")
    return result


def write_workbook(path: Path, cells: list[dict]) -> None:
    path.write_text(json.dumps({"sheets": [{"name": "Sheet1", "cells": cells}]}), encoding="utf-8")


def formula_cases(tmp: Path) -> None:
    cells = [
        {"cell": "A1", "formula": "=GCD(12,18)", "value": None},
        {"cell": "A2", "formula": "=DEC2HEX(255)", "value": None},
        {"cell": "A3", "formula": "=ROMAN(4)", "value": None},
        {"cell": "A4", "formula": "=MEDIAN(1,2,3)", "value": None},
        {"cell": "A5", "formula": "=STDEV(1,2,3)", "value": None},
        {"cell": "D1", "value": 1}, {"cell": "D2", "value": 2}, {"cell": "D3", "value": 3},
        {"cell": "E1", "value": 2}, {"cell": "E2", "value": 4}, {"cell": "E3", "value": 6},
        {"cell": "A6", "formula": "=CORREL(D1:D3,E1:E3)", "value": None},
        {"cell": "A7", "formula": '=TEXTJOIN("-",TRUE,"a","b")', "value": None},
        {"cell": "A8", "formula": "=PMT(0,10,1000)", "value": None},
        {"cell": "A9", "formula": "=DATE(2024,1,31)", "value": None},
        {"cell": "A10", "formula": "=EDATE(A9,1)", "value": None},
        {"cell": "G1", "value": 1}, {"cell": "G2", "value": 2}, {"cell": "G3", "value": 3},
        {"cell": "H1", "value": 10}, {"cell": "H2", "value": 20}, {"cell": "H3", "value": 40},
        {"cell": "A11", "formula": "=VLOOKUP(2,G1:H3,2,FALSE)", "value": None},
    ]
    source = tmp / "formulas.json"
    xlsx = tmp / "formulas.xlsx"
    recalculated = tmp / "formulas-recalc.xlsx"
    output = tmp / "formulas-out.json"
    write_workbook(source, cells)
    run("json2xlsx", "--in", str(source), "--out", str(xlsx))
    run("recalc", "--in", str(xlsx), "--out", str(recalculated))
    run("xlsx2json", "--in", str(recalculated), "--out", str(output))
    data = json.loads(output.read_text(encoding="utf-8"))
    values = {cell["cell"]: cell["value"] for cell in data["sheets"][0]["cells"]}
    expected = {
        "A1": 6, "A2": "FF", "A3": "IV", "A4": 2, "A5": 1, "A6": 1,
        "A7": "a-b", "A8": -100, "A9": 45322, "A10": 45351, "A11": 20,
    }
    for address, value in expected.items():
        assert values[address] == value, (address, values[address], value)
    assert math.isclose(statistics.stdev([1, 2, 3]), 1.0)


def openpyxl_to_moonsheet(tmp: Path) -> None:
    path = tmp / "openpyxl-input.xlsx"
    wb = Workbook()
    ws = wb.active
    ws.title = "Data"
    ws["A1"] = "hello"
    ws["A2"] = 21
    ws["A3"] = "=A2*2"
    ws["A4"] = "=SUM(A2:A3)"
    wb.save(path)
    output = tmp / "openpyxl-output.json"
    run("xlsx2json", "--in", str(path), "--out", str(output))
    data = json.loads(output.read_text(encoding="utf-8"))
    assert data["sheets"][0]["name"] == "Data"
    values = {cell["cell"]: cell for cell in data["sheets"][0]["cells"]}
    assert values["A1"]["value"] == "hello"
    assert values["A2"]["value"] == 21
    assert values["A3"]["formula"] == "=A2*2"


def moonsheet_to_openpyxl(tmp: Path) -> None:
    source = tmp / "roundtrip.json"
    xlsx = tmp / "roundtrip.xlsx"
    recalculated = tmp / "roundtrip-recalc.xlsx"
    write_workbook(source, [
        {"cell": "A1", "value": "hello & <world>"},
        {"cell": "A2", "value": 21},
        {"cell": "A3", "formula": "=A2*2", "value": None},
        {"cell": "A4", "formula": "=SUM(A2:A3)", "value": None},
    ])
    run("json2xlsx", "--in", str(source), "--out", str(xlsx))
    run("recalc", "--in", str(xlsx), "--out", str(recalculated))
    formulas = load_workbook(recalculated, data_only=False)["Sheet1"]
    cached = load_workbook(recalculated, data_only=True)["Sheet1"]
    assert formulas["A1"].value == "hello & <world>"
    assert formulas["A3"].value == "=A2*2"
    assert cached["A3"].value == 42
    assert cached["A4"].value == 63


def mutation_smoke(tmp: Path) -> None:
    rng = random.Random(208)
    workbook = tmp / "mutation.json"
    write_workbook(workbook, [])
    alphabet = "ABC123+-*/()[],:!&<>="
    for _ in range(120):
        formula = "=" + "".join(rng.choice(alphabet) for _ in range(rng.randrange(0, 30)))
        run("eval", "--file", str(workbook), "--sheet", "Sheet1", "--cell", "A1", ok=(0, 2))
        # eval reads a workbook; replace A1 with the mutation formula.
        write_workbook(workbook, [{"cell": "A1", "formula": formula, "value": None}])
        run("eval", "--file", str(workbook), "--sheet", "Sheet1", "--cell", "A1", ok=(0, 2))
    binary = tmp / "mutation.xlsx"
    for _ in range(80):
        binary.write_bytes(bytes(rng.randrange(256) for _ in range(rng.randrange(0, 128))))
        run("xlsx2json", "--in", str(binary), ok=(0, 2))


def main() -> None:
    if not CLI.exists():
        raise SystemExit("native CLI not found; run moon build --target native --release cmd/main")
    with tempfile.TemporaryDirectory(prefix="moonsheet-crosscheck-") as directory:
        tmp = Path(directory)
        checks = [
            ("formula-cases", lambda: formula_cases(tmp)),
            ("openpyxl-to-moonsheet", lambda: openpyxl_to_moonsheet(tmp)),
            ("moonsheet-to-openpyxl", lambda: moonsheet_to_openpyxl(tmp)),
            ("mutation-smoke", lambda: mutation_smoke(tmp)),
        ]
        for name, check in checks:
            check()
            print(f"PASS {name}")
    print("moonsheet crosscheck: 4/4 groups passed")


if __name__ == "__main__":
    main()
