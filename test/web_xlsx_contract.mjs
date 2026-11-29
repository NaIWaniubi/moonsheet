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

const fixture = (await readFile(new URL("./fixtures/grid-sample.xlsx", import.meta.url))).toString("hex");

await test("旧 xlsx 协议保持兼容", () => {
  const result = run("xlsx", fixture);
  assert.equal(result.sheets[0].name, "Sheet1");
  const oldCell = (addr) => result.sheets[0].cells.find((item) => item.cell === addr);
  assert.equal(oldCell("A1").value, 2);
  assert.equal(oldCell("C1").formula, "=A1+B1");
});

await test("xlsx-read 在核心中重算并返回依赖网格", () => {
  const result = run("xlsx-read", fixture);
  assert.equal(cell(result.sheets[0], "C1").value, 5);
  assert.deepEqual(cell(result.sheets[0], "C1").dependencies, ["A1", "B1"]);
  assert.equal(result.metrics.recalculated, 1);
});

await test("xlsx-write 返回可由 xlsx-read 读回的字节", () => {
  const written = run("xlsx-write", JSON.stringify({ cells: [
    { addr: "A1", value: 7 },
    { addr: "B1", value: 8 },
    { addr: "C1", formula: "=A1*B1" },
  ] }));
  assert.match(written.xlsx, /^504b0304/i);
  const read = run("xlsx-read", written.xlsx);
  assert.equal(cell(read.sheets[0], "C1").value, 56);
  assert.equal(cell(read.sheets[0], "C1").formula, "=A1*B1");
});

await test("多工作表与跨表公式可往返", () => {
  const written = run("xlsx-write", JSON.stringify({ sheets: [
    { name: "Data", cells: [{ addr: "A1", value: 9 }] },
    { name: "Report", cells: [{ addr: "B2", formula: "=Data!A1*2" }] },
  ] }));
  const read = run("xlsx-read", written.xlsx);
  assert.deepEqual(read.sheets.map((sheet) => sheet.name), ["Data", "Report"]);
  assert.equal(cell(read.sheets[1], "B2").value, 18);
  assert.deepEqual(cell(read.sheets[1], "B2").dependencies, ["Data!A1"]);
});

await test("xlsx-read 对无效十六进制返回协议错误", () => {
  const result = run("xlsx-read", "xyz");
  assert.equal(typeof result.error, "string");
});

console.log(`${passed} passed, ${failed} failed`);
if (failed > 0) process.exitCode = 1;
