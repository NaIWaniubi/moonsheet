import { createRuntime } from "./runtime.js";
import { readXlsxUpload } from "./limits.js";

const COLUMNS = ["A", "B", "C", "D", "E", "F"];
const ROWS = 12;
const numberFormat = new Intl.NumberFormat("zh-CN", { maximumFractionDigits: 6 });

const presets = {
  finance: {
    sheet: "财务模型",
    cells: [
      { addr: "A1", value: "财务模型" },
      { addr: "B1", value: "金额" },
      { addr: "A2", value: "营业收入" },
      { addr: "B2", value: 1280000 },
      { addr: "A3", value: "营业成本" },
      { addr: "B3", value: 760000 },
      { addr: "A4", value: "毛利" },
      { addr: "B4", formula: "=B2-B3" },
      { addr: "A5", value: "营业费用" },
      { addr: "B5", value: 180000 },
      { addr: "A6", value: "税前利润" },
      { addr: "B6", formula: "=B4-B5" },
      { addr: "A7", value: "所得税" },
      { addr: "B7", formula: "=B6*25%" },
      { addr: "A8", value: "净利润" },
      { addr: "B8", formula: "=B6-B7" },
      { addr: "A9", value: "净利率" },
      { addr: "B9", formula: "=B8/B2" },
      { addr: "A10", value: "明年预测" },
      { addr: "B10", formula: "=B8*(1+12%)" },
      { addr: "D1", value: "贷款测算" },
      { addr: "E1", value: "参数" },
      { addr: "D2", value: "本金" },
      { addr: "E2", value: 500000 },
      { addr: "D3", value: "年利率" },
      { addr: "E3", value: 0.042 },
      { addr: "D4", value: "期数" },
      { addr: "E4", value: 24 },
      { addr: "D5", value: "月供" },
      { addr: "E5", formula: "=-PMT(E3/12,E4,E2)" },
    ],
  },
  stats: {
    sheet: "统计洞察",
    cells: [
      { addr: "A1", value: "月份" },
      { addr: "B1", value: "销量" },
      { addr: "C1", value: "获客成本" },
      { addr: "A2", value: "一月" }, { addr: "B2", value: 120 }, { addr: "C2", value: 36 },
      { addr: "A3", value: "二月" }, { addr: "B3", value: 138 }, { addr: "C3", value: 34 },
      { addr: "A4", value: "三月" }, { addr: "B4", value: 129 }, { addr: "C4", value: 35 },
      { addr: "A5", value: "四月" }, { addr: "B5", value: 156 }, { addr: "C5", value: 31 },
      { addr: "A6", value: "五月" }, { addr: "B6", value: 171 }, { addr: "C6", value: 29 },
      { addr: "A7", value: "六月" }, { addr: "B7", value: 168 }, { addr: "C7", value: 30 },
      { addr: "E1", value: "指标" },
      { addr: "F1", value: "结果" },
      { addr: "E2", value: "平均值" },
      { addr: "F2", formula: "=AVERAGE(B2:B7)" },
      { addr: "E3", value: "中位数" },
      { addr: "F3", formula: "=MEDIAN(B2:B7)" },
      { addr: "E4", value: "样本标准差" },
      { addr: "F4", formula: "=STDEV(B2:B7)" },
      { addr: "E5", value: "相关性" },
      { addr: "F5", formula: "=CORREL(B2:B7,C2:C7)" },
      { addr: "E6", value: "P85" },
      { addr: "F6", formula: "=PERCENTILE(B2:B7,0.85)" },
    ],
  },
  lookup: {
    sheet: "智能查找",
    cells: [
      { addr: "A1", value: "编号" },
      { addr: "B1", value: "产品" },
      { addr: "C1", value: "单价" },
      { addr: "D1", value: "库存" },
      { addr: "A2", value: "A101" }, { addr: "B2", value: "机械键盘" }, { addr: "C2", value: 499 }, { addr: "D2", value: 42 },
      { addr: "A3", value: "A102" }, { addr: "B3", value: "无线鼠标" }, { addr: "C3", value: 229 }, { addr: "D3", value: 88 },
      { addr: "A4", value: "A103" }, { addr: "B4", value: "显示器" }, { addr: "C4", value: 1499 }, { addr: "D4", value: 17 },
      { addr: "A5", value: "A104" }, { addr: "B5", value: "扩展坞" }, { addr: "C5", value: 399 }, { addr: "D5", value: 63 },
      { addr: "A6", value: "A105" }, { addr: "B6", value: "降噪耳机" }, { addr: "C6", value: 899 }, { addr: "D6", value: 29 },
      { addr: "E1", value: "查询编号" },
      { addr: "F1", value: "A104" },
      { addr: "E2", value: "产品" },
      { addr: "F2", formula: "=VLOOKUP(F1,A2:D6,2,FALSE)" },
      { addr: "E3", value: "单价" },
      { addr: "F3", formula: "=VLOOKUP(F1,A2:D6,3,FALSE)" },
      { addr: "E4", value: "库存" },
      { addr: "F4", formula: "=XLOOKUP(F1,A2:A6,D2:D6)" },
      { addr: "E5", value: "位置" },
      { addr: "F5", formula: "=MATCH(F1,A2:A6,0)" },
    ],
  },
};

const state = {
  runtime: null,
  ready: false,
  busy: false,
  sheets: new Map(),
  activeSheet: "Sheet1",
  selected: "A1",
  preset: "finance",
  result: null,
};

const elements = {
  status: document.querySelector("#core-status"),
  statusText: document.querySelector("#core-status-text"),
  sheetSelect: document.querySelector("#sheet-select"),
  fileInput: document.querySelector("#xlsx-input"),
  download: document.querySelector("#download"),
  recalculate: document.querySelector("#recalculate"),
  address: document.querySelector("#cell-address"),
  formulaInput: document.querySelector("#formula-input"),
  applyFormula: document.querySelector("#apply-formula"),
  gridHead: document.querySelector("#grid-head"),
  gridBody: document.querySelector("#grid-body"),
  grid: document.querySelector("#grid"),
  lensAddress: document.querySelector("#lens-address"),
  lensValue: document.querySelector("#lens-value"),
  lensFormula: document.querySelector("#lens-formula"),
  dependencyCount: document.querySelector("#dependency-count"),
  dependentCount: document.querySelector("#dependent-count"),
  dependencyList: document.querySelector("#dependency-list"),
  dependentList: document.querySelector("#dependent-list"),
  errorCount: document.querySelector("#error-count"),
  errorList: document.querySelector("#error-list"),
  coreOutput: document.querySelector("#core-output"),
  metricDirty: document.querySelector("#metric-dirty"),
  metricRecalc: document.querySelector("#metric-recalc"),
  metricDirtyAfter: document.querySelector("#metric-dirty-after"),
  metricErrors: document.querySelector("#metric-errors"),
  metricTime: document.querySelector("#metric-time"),
  toast: document.querySelector("#toast"),
};

let toastTimer = 0;

function showToast(message, isError = false) {
  window.clearTimeout(toastTimer);
  elements.toast.textContent = message;
  elements.toast.classList.toggle("is-error", isError);
  elements.toast.classList.add("is-visible");
  toastTimer = window.setTimeout(() => elements.toast.classList.remove("is-visible"), 3200);
}

function setStatus(text, mode = "") {
  elements.statusText.textContent = text;
  elements.status.classList.toggle("is-ready", mode === "ready");
  elements.status.classList.toggle("is-error", mode === "error");
}

function setBusy(busy) {
  state.busy = busy;
  elements.recalculate.disabled = busy || !state.ready;
  elements.download.disabled = busy || !state.ready;
  elements.applyFormula.disabled = busy || !state.ready;
  elements.fileInput.disabled = busy || !state.ready;
}

function cloneCells(cells) {
  return new Map(cells.map((item) => [item.addr, { ...item }]));
}

function loadPreset(name) {
  const preset = presets[name];
  if (!preset) return;
  state.preset = name;
  state.sheets = new Map([[preset.sheet, cloneCells(preset.cells)]]);
  state.activeSheet = preset.sheet;
  state.selected = "B4";
  state.result = null;
  document.querySelectorAll("[data-preset]").forEach((button) => {
    const active = button.dataset.preset === name;
    button.classList.toggle("is-active", active);
    button.setAttribute("aria-pressed", String(active));
  });
  renderAll();
}

function activeCells() {
  if (!state.sheets.has(state.activeSheet)) state.sheets.set(state.activeSheet, new Map());
  return state.sheets.get(state.activeSheet);
}

function activeResultSheet() {
  if (!state.result) return null;
  return state.result.sheets.find((sheet) => sheet.name === state.activeSheet) ?? null;
}

function resultCell(addr, sheetName = state.activeSheet) {
  if (!state.result) return null;
  const sheet = state.result.sheets.find((item) => item.name === sheetName);
  return sheet?.cells.find((item) => item.addr === addr) ?? null;
}

function rawCellValue(addr) {
  const cell = activeCells().get(addr);
  if (!cell) return "";
  return cell.formula ?? cell.value ?? "";
}

function parseCellInput(text) {
  const value = text.trim();
  if (value === "") return null;
  if (value.startsWith("=")) return { formula: value };
  if (/^-?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?$/i.test(value)) return { value: Number(value) };
  if (value.toUpperCase() === "TRUE") return { value: true };
  if (value.toUpperCase() === "FALSE") return { value: false };
  return { value: text };
}

function setSelectedCell(text) {
  const parsed = parseCellInput(text);
  if (parsed) activeCells().set(state.selected, parsed);
  else activeCells().delete(state.selected);
}

function gridPayload() {
  return {
    sheets: [...state.sheets.entries()].map(([name, cells]) => ({
      name,
      cells: [...cells.entries()].map(([addr, cell]) => ({ addr, ...cell })),
    })),
  };
}

function formatValue(value) {
  if (value === null || value === undefined || value === "") return "";
  if (typeof value === "number") return numberFormat.format(value);
  if (typeof value === "boolean") return value ? "TRUE" : "FALSE";
  return String(value);
}

function cellDisplay(addr) {
  const result = resultCell(addr);
  if (result?.error) return result.error;
  if (result) return formatValue(result.value);
  return formatValue(rawCellValue(addr));
}

function columnIndex(addr) {
  return COLUMNS.indexOf(addr.replace(/\d+$/, ""));
}

function rowIndex(addr) {
  return Number(addr.replace(/^\D+/, ""));
}

function moveSelection(deltaColumn, deltaRow) {
  const column = Math.max(0, Math.min(COLUMNS.length - 1, columnIndex(state.selected) + deltaColumn));
  const row = Math.max(1, Math.min(ROWS, rowIndex(state.selected) + deltaRow));
  selectCell(`${COLUMNS[column]}${row}`, true);
}

function selectCell(addr, focusCell = false) {
  if (!COLUMNS.includes(addr.replace(/\d+$/, "")) || rowIndex(addr) < 1 || rowIndex(addr) > ROWS) return;
  state.selected = addr;
  renderGrid();
  updateFormulaBar();
  renderLens();
  if (focusCell) document.querySelector(`[data-addr="${addr}"]`)?.focus();
}

function selectQualified(reference) {
  const separator = reference.lastIndexOf("!");
  if (separator < 0) {
    selectCell(reference, true);
    return;
  }
  const sheetName = reference.slice(0, separator);
  const addr = reference.slice(separator + 1);
  if (!state.sheets.has(sheetName)) return;
  state.activeSheet = sheetName;
  state.selected = addr;
  renderAll();
  document.querySelector(`[data-addr="${addr}"]`)?.focus();
}

function renderSheetSelect() {
  elements.sheetSelect.replaceChildren();
  for (const name of state.sheets.keys()) {
    const option = document.createElement("option");
    option.value = name;
    option.textContent = name;
    option.selected = name === state.activeSheet;
    elements.sheetSelect.append(option);
  }
}

function renderGrid() {
  const selectedResult = resultCell(state.selected);
  const dependencies = new Set(selectedResult?.dependencies ?? []);
  const dependents = new Set(selectedResult?.dependents ?? []);

  elements.gridHead.replaceChildren();
  const headerRow = document.createElement("tr");
  const corner = document.createElement("th");
  corner.scope = "col";
  corner.setAttribute("aria-label", "行号");
  headerRow.append(corner);
  for (const column of COLUMNS) {
    const th = document.createElement("th");
    th.scope = "col";
    th.textContent = column;
    headerRow.append(th);
  }
  elements.gridHead.append(headerRow);

  const fragment = document.createDocumentFragment();
  for (let row = 1; row <= ROWS; row += 1) {
    const tr = document.createElement("tr");
    const rowHeader = document.createElement("th");
    rowHeader.scope = "row";
    rowHeader.textContent = String(row);
    tr.append(rowHeader);

    for (const column of COLUMNS) {
      const addr = `${column}${row}`;
      const td = document.createElement("td");
      const button = document.createElement("button");
      const result = resultCell(addr);
      const raw = activeCells().get(addr);
      const display = cellDisplay(addr);
      button.type = "button";
      button.className = "cell-button";
      button.dataset.addr = addr;
      button.textContent = display;
      button.title = raw?.formula ? `${addr} ${raw.formula}` : `${addr} ${display}`;
      button.setAttribute("aria-label", `${addr}，${display || "空白"}${raw?.formula ? `，公式 ${raw.formula}` : ""}`);
      button.setAttribute("aria-pressed", String(addr === state.selected));
      if (raw?.formula || result?.formula) button.classList.add("is-formula");
      if (addr === state.selected) button.classList.add("is-selected");
      if (dependencies.has(addr)) button.classList.add("is-dependency");
      if (dependents.has(addr)) button.classList.add("is-dependent");
      if (result?.error) button.classList.add("is-error");
      td.append(button);
      tr.append(td);
    }
    fragment.append(tr);
  }
  elements.gridBody.replaceChildren(fragment);
}

function updateFormulaBar() {
  elements.address.textContent = state.selected;
  elements.formulaInput.value = rawCellValue(state.selected);
}

function renderChips(container, references, kind) {
  container.replaceChildren();
  if (references.length === 0) {
    const empty = document.createElement("span");
    empty.className = "chip-empty";
    empty.textContent = "无";
    container.append(empty);
    return;
  }
  for (const reference of references) {
    const chip = document.createElement("button");
    chip.type = "button";
    chip.className = `chip is-${kind}`;
    chip.textContent = reference;
    chip.title = `定位到 ${reference}`;
    chip.addEventListener("click", () => selectQualified(reference));
    container.append(chip);
  }
}

function renderLens() {
  const result = resultCell(state.selected);
  const lensValue = result?.error ?? (result ? formatValue(result.value) : formatValue(rawCellValue(state.selected)));
  elements.lensAddress.textContent = state.selected;
  elements.lensValue.textContent = lensValue || "空白";
  elements.lensFormula.textContent = result?.formula ?? activeCells().get(state.selected)?.formula ?? "—";
  const dependencies = result?.dependencies ?? [];
  const dependents = result?.dependents ?? [];
  elements.dependencyCount.textContent = String(dependencies.length);
  elements.dependentCount.textContent = String(dependents.length);
  renderChips(elements.dependencyList, dependencies, "dependency");
  renderChips(elements.dependentList, dependents, "dependent");
}

function renderErrors() {
  const errors = [];
  for (const sheet of state.result?.sheets ?? []) {
    for (const cell of sheet.cells) {
      if (cell.error) errors.push({ sheet: sheet.name, ...cell });
    }
  }
  elements.errorCount.textContent = String(errors.length);
  elements.errorList.replaceChildren();
  if (errors.length === 0) {
    const empty = document.createElement("p");
    empty.className = "empty-state";
    empty.textContent = "当前没有公式错误。";
    elements.errorList.append(empty);
    return;
  }
  for (const error of errors) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "error-item";
    const address = document.createElement("strong");
    address.textContent = `${error.sheet}!${error.addr}`;
    const message = document.createElement("span");
    message.textContent = error.error;
    button.append(address, message);
    button.addEventListener("click", () => selectQualified(`${error.sheet}!${error.addr}`));
    elements.errorList.append(button);
  }
}

function renderMetrics() {
  const metrics = state.result?.metrics;
  elements.metricDirty.textContent = metrics ? String(metrics.dirtyBefore) : "—";
  elements.metricRecalc.textContent = metrics ? String(metrics.recalculated) : "—";
  elements.metricDirtyAfter.textContent = metrics ? String(metrics.dirtyAfter) : "—";
  elements.metricErrors.textContent = metrics ? String(metrics.errors) : "—";
  elements.metricTime.textContent = metrics ? `${metrics.durationMs} ms` : "—";
}

function renderCoreOutput() {
  elements.coreOutput.textContent = state.result ? JSON.stringify(state.result, null, 2) : "等待核心重算…";
}

function renderAll() {
  renderSheetSelect();
  renderGrid();
  updateFormulaBar();
  renderLens();
  renderErrors();
  renderMetrics();
  renderCoreOutput();
}

function runProtocol(command, payload) {
  const result = state.runtime.run(["moonsheet-web", command, payload]);
  if (result.exitCode !== null || result.stderr) {
    throw new Error(result.stderr || `核心退出码 ${result.exitCode}`);
  }
  const parsed = JSON.parse(result.stdout);
  if (parsed.error) throw new Error(parsed.error);
  return parsed;
}

async function recalculate() {
  if (!state.ready || state.busy) return;
  setBusy(true);
  setStatus("核心重算中");
  try {
    const result = runProtocol("grid", JSON.stringify(gridPayload()));
    state.result = result;
    renderAll();
    setStatus("核心在线", "ready");
    showToast(`重算完成：${result.metrics.recalculated} 个公式单元格`);
  } catch (error) {
    setStatus("核心异常", "error");
    showToast(`重算失败：${error.message}`, true);
  } finally {
    setBusy(false);
  }
}

function loadGrid(result) {
  state.sheets = new Map(result.sheets.map((sheet) => [sheet.name, cloneCells(sheet.cells.map((cell) => ({
    addr: cell.addr,
    ...(cell.formula ? { formula: cell.formula } : {}),
    ...(cell.error ? { value: cell.error } : {}),
    ...(!cell.error && cell.value !== null && cell.value !== undefined ? { value: cell.value } : {}),
  })))]));
  state.activeSheet = result.sheets[0]?.name ?? "Sheet1";
  state.selected = "A1";
  state.result = result;
}

function bytesToHex(bytes) {
  let output = "";
  for (const byte of bytes) output += byte.toString(16).padStart(2, "0");
  return output;
}

function hexToBytes(hex) {
  const bytes = new Uint8Array(hex.length / 2);
  for (let index = 0; index < bytes.length; index += 1) {
    bytes[index] = Number.parseInt(hex.slice(index * 2, index * 2 + 2), 16);
  }
  return bytes;
}

async function uploadXlsx(event) {
  const file = event.target.files?.[0];
  event.target.value = "";
  if (!file || !state.ready || state.busy) return;
  setBusy(true);
  setStatus("读取 xlsx");
  try {
    const bytes = await readXlsxUpload(file);
    const result = runProtocol("xlsx-read", bytesToHex(bytes));
    loadGrid(result);
    renderAll();
    setStatus("核心在线", "ready");
    showToast(`已载入 ${file.name}`);
  } catch (error) {
    setStatus("核心异常", "error");
    showToast(`读取失败：${error.message}`, true);
  } finally {
    setBusy(false);
  }
}

async function downloadXlsx() {
  if (!state.ready || state.busy) return;
  setBusy(true);
  setStatus("生成 xlsx");
  try {
    const result = runProtocol("xlsx-write", JSON.stringify(gridPayload()));
    const bytes = hexToBytes(result.xlsx);
    const blob = new Blob([bytes], { type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" });
    const url = URL.createObjectURL(blob);
    const anchor = document.createElement("a");
    anchor.href = url;
    anchor.download = "moonsheet.xlsx";
    document.body.append(anchor);
    anchor.click();
    anchor.remove();
    window.setTimeout(() => URL.revokeObjectURL(url), 1000);
    setStatus("核心在线", "ready");
    showToast("xlsx 已生成");
  } catch (error) {
    setStatus("核心异常", "error");
    showToast(`下载失败：${error.message}`, true);
  } finally {
    setBusy(false);
  }
}

function applyFormula() {
  if (!state.ready || state.busy) return;
  setSelectedCell(elements.formulaInput.value);
  renderGrid();
  void recalculate();
}

function bindEvents() {
  document.querySelectorAll("[data-preset]").forEach((button) => {
    button.addEventListener("click", () => {
      if (!state.ready || state.busy) return;
      loadPreset(button.dataset.preset);
      void recalculate();
    });
  });

  elements.grid.addEventListener("click", (event) => {
    const button = event.target.closest("[data-addr]");
    if (button) selectCell(button.dataset.addr);
  });

  elements.grid.addEventListener("dblclick", (event) => {
    const button = event.target.closest("[data-addr]");
    if (!button) return;
    selectCell(button.dataset.addr);
    elements.formulaInput.focus();
    elements.formulaInput.select();
  });

  elements.grid.addEventListener("keydown", (event) => {
    const button = event.target.closest("[data-addr]");
    if (!button) return;
    if (event.key === "ArrowRight") { event.preventDefault(); moveSelection(1, 0); }
    else if (event.key === "ArrowLeft") { event.preventDefault(); moveSelection(-1, 0); }
    else if (event.key === "ArrowDown") { event.preventDefault(); moveSelection(0, 1); }
    else if (event.key === "ArrowUp") { event.preventDefault(); moveSelection(0, -1); }
    else if (event.key === "Enter") { event.preventDefault(); elements.formulaInput.focus(); elements.formulaInput.select(); }
    else if (event.key === "Delete" || event.key === "Backspace") {
      event.preventDefault();
      activeCells().delete(state.selected);
      renderGrid();
      updateFormulaBar();
      void recalculate();
    }
  });

  elements.formulaInput.addEventListener("keydown", (event) => {
    if (event.key === "Enter") { event.preventDefault(); applyFormula(); }
    if (event.key === "Escape") { event.preventDefault(); updateFormulaBar(); elements.grid.querySelector(`[data-addr="${state.selected}"]`)?.focus(); }
  });

  elements.applyFormula.addEventListener("click", applyFormula);
  elements.recalculate.addEventListener("click", () => void recalculate());
  elements.download.addEventListener("click", () => void downloadXlsx());
  elements.fileInput.addEventListener("change", (event) => void uploadXlsx(event));
  elements.sheetSelect.addEventListener("change", () => {
    state.activeSheet = elements.sheetSelect.value;
    state.selected = "A1";
    renderAll();
  });
}

async function initialize() {
  bindEvents();
  loadPreset("finance");
  try {
    const response = await fetch("./main.wasm");
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const module = await WebAssembly.compile(await response.arrayBuffer());
    state.runtime = createRuntime(module);
    state.ready = true;
    setBusy(false);
    setStatus("核心在线", "ready");
    await recalculate();
  } catch (error) {
    setStatus("核心加载失败", "error");
    showToast(`无法加载 MoonBit 核心：${error.message}`, true);
  }
}

void initialize();
