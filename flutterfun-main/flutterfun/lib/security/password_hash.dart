import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Salted PBKDF2-HMAC-SHA256 password storage for the local app lock.
class PasswordHash {
  PasswordHash._();

  static const _iterations = 100000;

  static Future<String> create(String password) async {
    final random = Random.secure();
    final saltBytes = List<int>.generate(16, (_) => random.nextInt(256));
    final salt = _toHex(saltBytes);
    final digest = await Isolate.run(() => _derive(password, salt));
    return '$salt:$digest';
  }

  static Future<bool> verify(String password, String record) async {
    final parts = record.split(':');
    if (parts.length != 2 || parts[0].length != 32 || parts[1].length != 64) {
      return false;
    }
    final digest = await Isolate.run(() => _derive(password, parts[0]));
    var difference = 0;
    for (var i = 0; i < digest.length; i++) {
      difference |= digest.codeUnitAt(i) ^ parts[1].codeUnitAt(i);
    }
    return difference == 0;
  }

  static String _derive(String password, String saltHex) {
    final salt = _fromHex(saltHex);
    final mac = Hmac(sha256, utf8.encode(password));
    var block = mac.convert([...salt, 0, 0, 0, 1]).bytes;
    final result = Uint8List.fromList(block);
    for (var i = 1; i < _iterations; i++) {
      block = mac.convert(block).bytes;
      for (var j = 0; j < result.length; j++) {
        result[j] ^= block[j];
      }
    }
    return _toHex(result);
  }

  static List<int> _fromHex(String value) => [
    for (var i = 0; i < value.length; i += 2)
      int.parse(value.substring(i, i + 2), radix: 16),
  ];

  static String _toHex(List<int> bytes) =>
      bytes.map((value) => value.toRadixString(16).padLeft(2, '0')).join();
}
