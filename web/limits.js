export const MAX_XLSX_UPLOAD_BYTES = 64 * 1024 * 1024;

export function validateXlsxUpload(file) {
  if (!Number.isSafeInteger(file?.size) || file.size < 0) {
    throw new Error("xlsx 文件大小无效");
  }
  if (file.size > MAX_XLSX_UPLOAD_BYTES) {
    throw new Error("xlsx 文件不能超过 64 MiB");
  }
  return file;
}

export async function readXlsxUpload(file) {
  validateXlsxUpload(file);
  return new Uint8Array(await file.arrayBuffer());
}
