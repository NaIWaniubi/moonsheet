pub(all) suberror ZipError {
  Truncated
  Invalid
  Unsupported
  Checksum
  Encrypted
} derive(Eq, Debug)

pub impl Show for ZipError with fn output(self : ZipError, logger : &Logger) -> Unit {
  match self {
    Truncated => logger.write_string("truncated ZIP archive")
    Invalid => logger.write_string("invalid ZIP archive")
    Unsupported => logger.write_string("unsupported ZIP feature")
    Checksum => logger.write_string("ZIP checksum mismatch")
    Encrypted => logger.write_string("encrypted ZIP archives are not supported")
  }
}

fn u16(data : Bytes, offset : Int) -> Int {
  data[offset].to_int() | (data[offset + 1].to_int() << 8)
}

fn u32(data : Bytes, offset : Int) -> UInt {
  data[offset].to_int().reinterpret_as_uint() |
    (data[offset + 1].to_int().reinterpret_as_uint() << 8) |
    (data[offset + 2].to_int().reinterpret_as_uint() << 16) |
    (data[offset + 3].to_int().reinterpret_as_uint() << 24)
}

let max_zip_file_bytes : Int = 64 * 1024 * 1024
let max_zip_entries : Int = 4096
let max_zip_entry_bytes : Int = 16 * 1024 * 1024
let max_zip_total_bytes : Int = 32 * 1024 * 1024

fn checked_add_uint(left : UInt, right : UInt) -> UInt raise ZipError {
  if left > 0xFFFF_FFFFU - right { raise ZipError::Invalid }
  left + right
}

fn checked_add_index(left : Int, right : Int, limit : Int) -> Int raise ZipError {
  if left < 0 || right < 0 || left > limit { raise ZipError::Invalid }
  let sum = checked_add_uint(left.reinterpret_as_uint(), right.reinterpret_as_uint())
  if sum > limit.reinterpret_as_uint() { raise ZipError::Invalid }
  sum.reinterpret_as_int()
}

fn push_u16(out : Array[Byte], value : Int) -> Unit {
  out.push((value & 0xFF).to_byte())
  out.push(((value >> 8) & 0xFF).to_byte())
}

fn push_u32(out : Array[Byte], value : UInt) -> Unit {
  out.push((value & 0xFFU).reinterpret_as_int().to_byte())
  out.push(((value >> 8) & 0xFFU).reinterpret_as_int().to_byte())
  out.push(((value >> 16) & 0xFFU).reinterpret_as_int().to_byte())
  out.push(((value >> 24) & 0xFFU).reinterpret_as_int().to_byte())
}

let crc_table : Array[UInt] = {
  let table : Array[UInt] = []
  for n in 0..<256 {
    let mut value = n.reinterpret_as_uint()
    for _ in 0..<8 {
      value = if (value & 1U) != 0U { (value >> 1) ^ 0xEDB8_8320U } else { value >> 1 }
    }
    table.push(value)
  }
  table
}

pub fn crc32(data : Bytes) -> UInt {
  let mut value = 0xFFFF_FFFFU
  for byte in data.iter() {
    let index = ((value ^ byte.to_int().reinterpret_as_uint()) & 0xFFU).reinterpret_as_int()
    value = (value >> 8) ^ crc_table[index]
  }
  value ^ 0xFFFF_FFFFU
}

fn find_eocd(data : Bytes) -> Int raise ZipError {
  if data.length() < 22 { raise ZipError::Truncated }
  let lower = (data.length() - 65_557).max(0)
  let mut pos = data.length() - 22
  while pos >= lower {
    if u32(data, pos) == 0x0605_4B50U {
      let comment_length = u16(data, pos + 20)
      if pos + 22 + comment_length == data.length() { return pos }
    }
    pos -= 1
  }
  raise ZipError::Invalid
}

pub fn parse_zip(data : Bytes) -> @hashmap.HashMap[String, Bytes] raise ZipError {
  if data.length() > max_zip_file_bytes { raise ZipError::Invalid }
  let eocd = find_eocd(data)
  let count = u16(data, eocd + 10)
  let central_size = u32(data, eocd + 12)
  let central_offset = u32(data, eocd + 16)
  if count == 0xFFFF || central_size == 0xFFFF_FFFF || central_offset == 0xFFFF_FFFF { raise ZipError::Unsupported }
  if count > max_zip_entries { raise ZipError::Invalid }
  let central_end = checked_add_uint(central_offset, central_size)
  if central_end > eocd.reinterpret_as_uint() { raise ZipError::Invalid }
  let entries : Array[(String, Int, UInt, UInt, UInt, UInt, Int)] = []
  let mut pos = central_offset.reinterpret_as_int()
  let mut total_uncompressed = 0U
  for _ in 0..<count {
    let header_end = checked_add_index(pos, 46, central_end.reinterpret_as_int())
    if u32(data, pos) != 0x0201_4B50U { raise ZipError::Invalid }
    let flags = u16(data, pos + 8)
    if (flags & 1) != 0 { raise ZipError::Encrypted }
    let compression = u16(data, pos + 10)
    let crc = u32(data, pos + 16)
    let compressed = u32(data, pos + 20)
    let size = u32(data, pos + 24)
    let name_len = u16(data, pos + 28)
    let extra_len = u16(data, pos + 30)
    let comment_len = u16(data, pos + 32)
    let local_offset = u32(data, pos + 42)
    if compressed > max_zip_entry_bytes.reinterpret_as_uint() || size > max_zip_entry_bytes.reinterpret_as_uint() {
      raise ZipError::Invalid
    }
    total_uncompressed = checked_add_uint(total_uncompressed, size)
    if total_uncompressed > max_zip_total_bytes.reinterpret_as_uint() { raise ZipError::Invalid }
    let variable_len = checked_add_uint(
      checked_add_uint(name_len.reinterpret_as_uint(), extra_len.reinterpret_as_uint()),
      comment_len.reinterpret_as_uint(),
    )
    let record_end = checked_add_uint(header_end.reinterpret_as_uint(), variable_len)
    if record_end > central_end { raise ZipError::Invalid }
    let name_start = header_end
    let name_end = checked_add_index(name_start, name_len, record_end.reinterpret_as_int())
    let name = @utf8.decode(data.get_view(start=name_start, end=name_end).unwrap()) catch { _ => raise ZipError::Invalid }
    entries.push((name, compression, crc, compressed, size, local_offset, flags))
    pos = record_end.reinterpret_as_int()
  }
  let files : @hashmap.HashMap[String, Bytes] = @hashmap.HashMap([])
  for (name, compression, crc, compressed, size, local_offset, flags) in entries {
    if (flags & 8) != 0 { raise ZipError::Unsupported }
    if local_offset > data.length().reinterpret_as_uint() { raise ZipError::Invalid }
    let local_pos = local_offset.reinterpret_as_int()
    let header_end = checked_add_index(local_pos, 30, data.length())
    if u32(data, local_pos) != 0x0403_4B50U { raise ZipError::Invalid }
    let name_len = u16(data, local_pos + 26)
    let extra_len = u16(data, local_pos + 28)
    let start = checked_add_index(header_end, name_len + extra_len, data.length())
    let end = checked_add_index(start, compressed.reinterpret_as_int(), data.length())
    let raw = data.get_view(start=start, end=end).unwrap().to_owned()
    let content = match compression {
      0 => raw
      8 => inflate_raw(raw) catch { _ => raise ZipError::Invalid }
      _ => raise ZipError::Unsupported
    }
    if content.length().reinterpret_as_uint() != size || crc32(content) != crc { raise ZipError::Checksum }
    files.set(name, content)
  }
  files
}

pub fn write_zip(entries : Array[(String, Bytes)]) -> Bytes {
  let out : Array[Byte] = []
  let central : Array[Byte] = []
  for (name, content) in entries {
    let name_bytes = @utf8.encode(name)
    let crc = crc32(content)
    let offset = out.length()
    push_u32(out, 0x0403_4B50U)
    push_u16(out, 20)
    push_u16(out, 0)
    push_u16(out, 0)
    push_u16(out, 0)
    push_u16(out, 0)
    push_u32(out, crc)
    push_u32(out, content.length().reinterpret_as_uint())
    push_u32(out, content.length().reinterpret_as_uint())
    push_u16(out, name_bytes.length())
    push_u16(out, 0)
    for byte in name_bytes.iter() { out.push(byte) }
    for byte in content.iter() { out.push(byte) }

    push_u32(central, 0x0201_4B50U)
    push_u16(central, 20)
    push_u16(central, 20)
    push_u16(central, 0)
    push_u16(central, 0)
    push_u16(central, 0)
    push_u16(central, 0)
    push_u32(central, crc)
    push_u32(central, content.length().reinterpret_as_uint())
    push_u32(central, content.length().reinterpret_as_uint())
    push_u16(central, name_bytes.length())
    push_u16(central, 0)
    push_u16(central, 0)
    push_u16(central, 0)
    push_u16(central, 0)
    push_u32(central, 0)
    push_u32(central, offset.reinterpret_as_uint())
    for byte in name_bytes.iter() { central.push(byte) }
  }
  let central_offset = out.length()
  for byte in central.iter() { out.push(byte) }
  let central_size = central.length()
  push_u32(out, 0x0605_4B50U)
  push_u16(out, 0)
  push_u16(out, 0)
  push_u16(out, entries.length())
  push_u16(out, entries.length())
  push_u32(out, central_size.reinterpret_as_uint())
  push_u32(out, central_offset.reinterpret_as_uint())
  push_u16(out, 0)
  Bytes::from_array(out[:])
}

pub extend ZipError with Eq::{equal, not_equal}
pub extend ZipError with @debug.Debug::{to_repr}
pub extend ZipError with Show::{to_string, output}
