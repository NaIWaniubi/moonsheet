from __future__ import annotations

import json
import time
from pathlib import Path

from playwright.sync_api import sync_playwright


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "submission" / "evidence"
OUT.mkdir(parents=True, exist_ok=True)


def wait_for_text(page, selector: str, expected: str) -> str:
    deadline = time.monotonic() + 60
    text = ""
    while time.monotonic() < deadline:
        text = page.locator(selector).inner_text().strip()
        if expected in text:
            return text
        page.wait_for_timeout(100)
    raise AssertionError(f"{selector} did not contain {expected!r}; got {text!r}")


with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)
    page = browser.new_page(viewport={"width": 1440, "height": 1000}, device_scale_factor=1)
    console_errors: list[str] = []
    page_errors: list[str] = []
    page.on("console", lambda message: console_errors.append(message.text) if message.type == "error" else None)
    page.on("pageerror", lambda error: page_errors.append(str(error)))

    page.goto("http://127.0.0.1:8884", wait_until="networkidle")
    wait_for_text(page, "#core-status-text", "核心在线")
    wait_for_text(page, "#metric-recalc", "7")
    assert page.locator("#metric-errors").inner_text().strip() == "0"
    page.locator('button[data-addr="B8"]').click()
    assert page.locator("#lens-value").inner_text().strip() == "255,000"
    dependencies = page.locator("#dependency-list").inner_text()
    assert "B6" in dependencies and "B7" in dependencies, dependencies

    page.locator('[data-preset="stats"]').click()
    wait_for_text(page, "#toast", "重算完成")
    page.locator('button[data-addr="F2"]').click()
    assert page.locator("#lens-value").inner_text().strip() == "147"
    assert page.locator("#metric-errors").inner_text().strip() == "0"

    page.screenshot(path=str(OUT / "dependency-lab-desktop.png"), full_page=True)
    page.set_viewport_size({"width": 390, "height": 844})
    page.wait_for_timeout(250)
    overflow = page.evaluate("document.documentElement.scrollWidth - window.innerWidth")
    assert overflow <= 1, f"mobile horizontal overflow: {overflow}"
    page.screenshot(path=str(OUT / "dependency-lab-mobile.png"), full_page=True)

    assert not console_errors, console_errors
    assert not page_errors, page_errors
    result = {
        "finance_net_profit": "255000",
        "finance_dependencies": ["B6", "B7"],
        "stats_average": "147",
        "formula_errors": 0,
        "mobile_overflow_px": overflow,
        "console_errors": console_errors,
        "page_errors": page_errors,
        "screenshots": [
            "submission/evidence/dependency-lab-desktop.png",
            "submission/evidence/dependency-lab-mobile.png",
        ],
    }
    (OUT / "dependency-lab-browser.json").write_text(
        json.dumps(result, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(json.dumps(result, ensure_ascii=False, indent=2))
    browser.close()
