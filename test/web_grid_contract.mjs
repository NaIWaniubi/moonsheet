import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createRuntime } from "../web/runtime.js";

const module = await WebAssembly.compile(await readFile(new URL("../web/main.wasm", import.meta.url)));
const runtime = createRuntime(module);
const hex = (text) => Buffer.from(text, "utf8").toString("hex");

function run(command, payload) {
  const result = runtime.run(["moonsheet-web", command, payload]);
  assert.equal(result.exitCode, null, `${command} 非零退出：${result.stderr}`);
  assert.equal(result.stderr, "", `${command} 不应写入 stderr`);
  return JSON.parse(result.stdout);
}

function grid(cells, extra = {}) {
  return run("grid", JSON.stringify({ cells, ...extra }));
}

function cell(sheet, addr) {
  const found = sheet.cells.find((item) => item.addr === addr);
  assert.ok(found, `缺少单元格 ${addr}`);
  return found;
}

let passed = 0;
let failed = 0;
async function test(name, body) {
  try {
    await body();
    passed += 1;
    console.log(`ok ${passed} - ${name}`);
  } catch (error) {
    failed += 1;
    console.error(`not ok - ${name}`);
    console.error(error.stack ?? error);
  }
}

await test("旧 eval 协议保持兼容", () => {
  const result = run("eval", hex("=A1*B1+SUM(1,2,3)"));
  assert.equal(result.value, 132);
  assert.equal(result.errors, 0);
});

await test("grid 返回公式值、双向依赖与重算指标", () => {
  const result = grid([
    { addr: "A1", value: 2 },
    { addr: "B1", value: 3 },
    { addr: "C1", formula: "=A1+B1" },
  ]);
  assert.equal(result.sheets[0].name, "Sheet1");
  assert.equal(cell(result.sheets[0], "C1").value, 5);
  assert.deepEqual(cell(result.sheets[0], "C1").dependencies, ["A1", "B1"]);
  assert.deepEqual(cell(result.sheets[0], "A1").dependents, ["C1"]);
  assert.equal(cell(result.sheets[0], "C1").recalculated, true);
  assert.equal(cell(result.sheets[0], "C1").dirty, false);
  assert.equal(result.metrics.dirtyBefore, 3);
  assert.equal(result.metrics.recalculated, 1);
  assert.equal(result.metrics.dirtyAfter, 0);
  assert.equal(result.metrics.errors, 0);
  assert.equal(typeof result.metrics.durationMs, "number");
  assert.ok(result.metrics.durationMs >= 0);
});

await test("grid 沿依赖链传播并识别区域引用", () => {
  const result = grid([
    { addr: "A1", value: 2 },
    { addr: "A2", value: 4 },
    { addr: "A3", value: 6 },
    { addr: "B1", formula: "=SUM(A1:A3)" },
    { addr: "C1", formula: "=B1*2" },
  ]);
  assert.equal(cell(result.sheets[0], "B1").value, 12);
  assert.equal(cell(result.sheets[0], "C1").value, 24);
  assert.deepEqual(cell(result.sheets[0], "B1").dependencies, ["A1", "A2", "A3"]);
  assert.deepEqual(cell(result.sheets[0], "B1").dependents, ["C1"]);
  assert.equal(result.metrics.recalculated, 2);
});

await test("grid 暴露循环引用与公式错误位置", () => {
  const result = grid([
    { addr: "A1", formula: "=B1+1" },
    { addr: "B1", formula: "=A1+1" },
    { addr: "C1", formula: "=1/0" },
  ]);
  assert.equal(cell(result.sheets[0], "A1").error, "#CIRC!");
  assert.equal(cell(result.sheets[0], "B1").error, "#CIRC!");
  assert.equal(cell(result.sheets[0], "C1").error, "#DIV/0!");
  assert.equal(result.metrics.errors, 3);
});

await test("grid 对无效输入返回协议错误", () => {
  const result = run("grid", "{not-json");
  assert.equal(typeof result.error, "string");
  assert.ok(result.error.length > 0);
});

await test("grid 对深括号公式返回受控解析错误", () => {
  const formula = `=${"(".repeat(300)}1${")".repeat(300)}`;
  const result = grid([{ addr: "A1", formula }]);
  assert.match(result.error, /formula nesting too deep/);
});

await test("eval 对长一元链返回受控解析错误", () => {
  const result = run("eval", hex(`=${"-".repeat(300)}1`));
  assert.match(result.error, /formula nesting too deep/);
});

await test("grid 对超长公式返回受控解析错误", () => {
  const formula = `=${"1+".repeat(4096)}1`;
  const result = grid([{ addr: "A1", formula }]);
  assert.match(result.error, /formula too long/);
});

console.log(`${passed} passed, ${failed} failed`);
if (failed > 0) process.exitCode = 1;
