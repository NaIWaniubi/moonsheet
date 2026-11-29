import { readFile } from "node:fs/promises";
import { createRuntime } from "../web/runtime.js";

const module = await WebAssembly.compile(await readFile(new URL("../web/main.wasm", import.meta.url)));
const runtime = createRuntime(module);
const hex = (text) => Buffer.from(text, "utf8").toString("hex");
const first = JSON.parse(runtime.run(["moonsheet-web", "eval", hex("=A1*B1")]).stdout);
const second = JSON.parse(runtime.run(["moonsheet-web", "eval", hex("=SUM(1,2,3)")]).stdout);
if (first.value !== 126 || first.errors !== 0) throw new Error("WASM formula contract failed");
if (second.value !== 6 || second.errors !== 0) throw new Error("WASM function contract failed");
console.log("moonsheet wasm smoke: D1=126, SUM=6");
