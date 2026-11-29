fn test_u16(data : Bytes, offset : Int) -> Int {
  data[offset].to_int() | (data[offset + 1].to_int() << 8)
}

fn test_u32(data : Bytes, offset : Int) -> UInt {
  data[offset].to_int().reinterpret_as_uint() |
    (data[offset + 1].to_int().reinterpret_as_uint() << 8) |
    (data[offset + 2].to_int().reinterpret_as_uint() << 16) |
    (data[offset + 3].to_int().reinterpret_as_uint() << 24)
}

fn write_test_u32(out : Array[Byte], offset : Int, value : UInt) -> Unit {
  out[offset] = (value & 0xFFU).reinterpret_as_int().to_byte()
  out[offset + 1] = ((value >> 8) & 0xFFU).reinterpret_as_int().to_byte()
  out[offset + 2] = ((value >> 16) & 0xFFU).reinterpret_as_int().to_byte()
  out[offset + 3] = ((value >> 24) & 0xFFU).reinterpret_as_int().to_byte()
}

fn central_offset(archive : Bytes) -> Int {
  test_u32(archive, archive.length() - 22 + 16).reinterpret_as_int()
}

fn expect_invalid_zip(archive : Bytes) -> Unit raise {
  let _ = @xlsx.parse_zip(archive) catch { error =>
    {
      assert_eq(error, @xlsx.ZipError::Invalid)
      return ()
    }
  }
  fail("unsafe ZIP archive accepted")
}

test "zip rejects files over the size limit even with a valid empty EOCD" {
  let size = 64 * 1024 * 1024 + 1
  let out = Bytes::make(size, 0).to_array()
  let eocd = size - 22
  write_test_u32(out, eocd, 0x0605_4B50U)
  expect_invalid_zip(Bytes::from_array(out))
}

test "zip rejects entry counts over the limit" {
  let entries : Array[(String, Bytes)] = []
  for i in 0..<4097 { entries.push(("e" + i.to_string(), b"")) }
  expect_invalid_zip(@xlsx.write_zip(entries))
}

test "zip rejects a single uncompressed entry over the limit" {
  let archive = @xlsx.write_zip([("a.txt", b"x")])
  let out = archive.to_array()
  write_test_u32(out, central_offset(archive) + 24, (16 * 1024 * 1024 + 1).reinterpret_as_uint())
  expect_invalid_zip(Bytes::from_array(out))
}

test "zip rejects total uncompressed bytes over the limit" {
  let archive = @xlsx.write_zip([("a.txt", b"x"), ("b.txt", b"y"), ("c.txt", b"z")])
  let out = archive.to_array()
  let mut pos = central_offset(archive)
  for _ in 0..<3 {
    write_test_u32(out, pos + 24, (16 * 1024 * 1024).reinterpret_as_uint())
    let name_len = test_u16(archive, pos + 28)
    let extra_len = test_u16(archive, pos + 30)
    let comment_len = test_u16(archive, pos + 32)
    pos += 46 + name_len + extra_len + comment_len
  }
  expect_invalid_zip(Bytes::from_array(out))
}

test "zip rejects central directory offsets that would wrap" {
  let archive = @xlsx.write_zip([("a.txt", b"x")])
  let out = archive.to_array()
  let eocd = archive.length() - 22
  write_test_u32(out, eocd + 12, 0x20U)
  write_test_u32(out, eocd + 16, 0xFFFF_FFF0U)
  expect_invalid_zip(Bytes::from_array(out))
}

test "zip rejects local entry ranges that would wrap" {
  let archive = @xlsx.write_zip([("a.txt", b"x")])
  let out = archive.to_array()
  write_test_u32(out, central_offset(archive) + 20, 0xFFFF_FFF0U)
  expect_invalid_zip(Bytes::from_array(out))
}

test "inflate_raw rejects output over the configured safety limit" {
  let bits : Array[Int] = [1, 1, 0]
  fn push_code(bits : Array[Int], value : Int, count : Int) -> Unit {
    for i in 0..<count { bits.push((value >> (count - 1 - i)) & 1) }
  }
  push_code(bits, 0x71, 8)
  let repeats = 16 * 1024 * 1024 / 258 + 1
  for _ in 0..<repeats {
    push_code(bits, 0xC5, 8)
    push_code(bits, 0, 5)
  }
  push_code(bits, 0, 7)
  let out = Array::make((bits.length() + 7) / 8, (0 : Int).to_byte())
  for i in 0..<bits.length() {
    if bits[i] != 0 {
      let value = out[i / 8].to_int() | (1 << (i % 8))
      out[i / 8] = value.to_byte()
    }
  }
  let raw = Bytes::from_array(out)
  let _ = @xlsx.inflate_raw(raw) catch { error =>
    {
      assert_eq(error, @xlsx.ZlibError::InvalidBlock)
      return ()
    }
  }
  fail("inflate_raw exceeded its output limit without error")
}
