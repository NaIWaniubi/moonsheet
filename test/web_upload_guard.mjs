import assert from "node:assert/strict";
import test from "node:test";
import { MAX_XLSX_UPLOAD_BYTES, readXlsxUpload, validateXlsxUpload } from "../web/limits.js";

test("browser xlsx upload accepts a file at the explicit size limit", () => {
  const file = { name: "limit.xlsx", size: MAX_XLSX_UPLOAD_BYTES };
  assert.equal(validateXlsxUpload(file), file);
});

test("browser xlsx upload rejects a file over the explicit size limit", () => {
  const file = { name: "too-large.xlsx", size: MAX_XLSX_UPLOAD_BYTES + 1 };
  assert.throws(() => validateXlsxUpload(file), /xlsx.*64 MiB/i);
});

test("browser xlsx upload rejects oversized files before reading bytes", async () => {
  let read = false;
  const file = {
    name: "too-large.xlsx",
    size: MAX_XLSX_UPLOAD_BYTES + 1,
    arrayBuffer() {
      read = true;
      return new ArrayBuffer(0);
    },
  };
  await assert.rejects(readXlsxUpload(file), /xlsx.*64 MiB/i);
  assert.equal(read, false);
});
