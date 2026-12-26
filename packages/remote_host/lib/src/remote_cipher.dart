import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// 远程通道加密错误（校验失败、序号不匹配等）。
class RemoteCipherException implements Exception {
  const RemoteCipherException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 基于 HMAC-SHA256 的加密帧（HMAC-CTR 流加密 + 认证标签）。
///
/// 会话密钥由配对密钥与客户端/服务端随机数派生；每个方向使用各自的递增序号。
class RemoteCipher {
  RemoteCipher({
    required List<int> secret,
    required String clientNonce,
    required String serverNonce,
  }) : _key = Hmac(sha256, secret)
           .convert(utf8.encode('athena-remote-v1:$clientNonce:$serverNonce'))
           .bytes;

  final List<int> _key;

  Uint8List _keystream(int seq, int length) {
    final builder = BytesBuilder(copy: false);
    var counter = 0;
    while (builder.length < length) {
      final block = Hmac(
        sha256,
        _key,
      ).convert(utf8.encode('ks|$seq|$counter')).bytes;
      builder.add(block);
      counter++;
    }
    return Uint8List.fromList(builder.toBytes().sublist(0, length));
  }

  List<int> _tag(int seq, List<int> cipherText) => Hmac(
    sha256,
    _key,
  ).convert([...utf8.encode('tag|$seq|'), ...cipherText]).bytes;

  String encrypt(String plaintext, {required int seq}) {
    final data = utf8.encode(plaintext);
    final keystream = _keystream(seq, data.length);
    final cipherText = List<int>.generate(
      data.length,
      (index) => data[index] ^ keystream[index],
    );
    final tag = _tag(seq, cipherText);
    return jsonEncode({
      'seq': seq,
      'c': base64Encode(cipherText),
      't': base64Encode(tag),
    });
  }

  String decrypt(String envelope, {required int expectedSeq}) {
    final Object? decoded;
    try {
      decoded = jsonDecode(envelope);
    } on FormatException {
      throw const RemoteCipherException('加密消息格式错误');
    }
    if (decoded is! Map) {
      throw const RemoteCipherException('加密消息格式错误');
    }
    final message = decoded.cast<String, Object?>();
    if (message['seq'] != expectedSeq) {
      throw const RemoteCipherException('消息序号不匹配');
    }
    final rawCipher = message['c'];
    final rawTag = message['t'];
    if (rawCipher is! String || rawTag is! String) {
      throw const RemoteCipherException('加密消息格式错误');
    }
    final List<int> cipherText;
    final List<int> tag;
    try {
      cipherText = base64Decode(rawCipher);
      tag = base64Decode(rawTag);
    } on FormatException {
      throw const RemoteCipherException('加密消息格式错误');
    }
    final expected = _tag(expectedSeq, cipherText);
    if (!_constantTimeEquals(expected, tag)) {
      throw const RemoteCipherException('消息校验失败');
    }
    final keystream = _keystream(expectedSeq, cipherText.length);
    final data = List<int>.generate(
      cipherText.length,
      (index) => cipherText[index] ^ keystream[index],
    );
    try {
      return utf8.decode(data);
    } on FormatException {
      throw const RemoteCipherException('消息内容无法解码');
    }
  }

  bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var index = 0; index < a.length; index++) {
      diff |= a[index] ^ b[index];
    }
    return diff == 0;
  }
}
