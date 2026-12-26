import 'dart:convert';
import 'dart:typed_data';

/// 用 stored（不压缩）方式写出 ZIP；Office 文档可由若干 UTF-8 XML 文件组成。
Uint8List buildZip(Map<String, List<int>> entries) {
  final output = BytesBuilder(copy: false);
  final central = BytesBuilder(copy: false);
  var offset = 0;
  for (final entry in entries.entries) {
    final nameBytes = utf8.encode(entry.key);
    final data = entry.value;
    final crc = crc32(data);
    final local = BytesBuilder(copy: false)
      ..add(_le32(0x04034b50))
      ..add(_le16(20))
      ..add(_le16(0x0800))
      ..add(_le16(0))
      ..add(_le16(0))
      ..add(_le16(0))
      ..add(_le32(crc))
      ..add(_le32(data.length))
      ..add(_le32(data.length))
      ..add(_le16(nameBytes.length))
      ..add(_le16(0))
      ..add(nameBytes)
      ..add(data);
    final localBytes = local.takeBytes();
    output.add(localBytes);
    central
      ..add(_le32(0x02014b50))
      ..add(_le16(20))
      ..add(_le16(20))
      ..add(_le16(0x0800))
      ..add(_le16(0))
      ..add(_le16(0))
      ..add(_le16(0))
      ..add(_le32(crc))
      ..add(_le32(data.length))
      ..add(_le32(data.length))
      ..add(_le16(nameBytes.length))
      ..add(_le16(0))
      ..add(_le16(0))
      ..add(_le16(0))
      ..add(_le16(0))
      ..add(_le32(0))
      ..add(_le32(offset))
      ..add(nameBytes);
    offset += localBytes.length;
  }
  final centralBytes = central.takeBytes();
  output
    ..add(centralBytes)
    ..add(_le32(0x06054b50))
    ..add(_le16(0))
    ..add(_le16(0))
    ..add(_le16(entries.length))
    ..add(_le16(entries.length))
    ..add(_le32(centralBytes.length))
    ..add(_le32(offset))
    ..add(_le16(0));
  return output.takeBytes();
}

Uint8List _le16(int value) =>
    Uint8List(2)
      ..buffer.asByteData().setUint16(0, value & 0xffff, Endian.little);

Uint8List _le32(int value) =>
    Uint8List(4)
      ..buffer.asByteData().setUint32(0, value & 0xffffffff, Endian.little);

final List<int> _crcTable = List<int>.generate(256, (index) {
  var value = index;
  for (var bit = 0; bit < 8; bit++) {
    value = (value & 1) != 0 ? (0xEDB88320 ^ (value >> 1)) : (value >> 1);
  }
  return value;
});

/// 计算 CRC-32（ZIP 校验）。
int crc32(List<int> data) {
  var crc = 0xFFFFFFFF;
  for (final byte in data) {
    crc = _crcTable[(crc ^ byte) & 0xFF] ^ (crc >> 8);
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}
