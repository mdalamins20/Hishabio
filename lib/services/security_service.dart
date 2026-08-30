import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive/hive.dart';

class SecurityService {
  static const _storage = FlutterSecureStorage();
  static const _keyName = 'hive_encryption_key';

  static Future<HiveAesCipher?> getEncryptionCipher() async {
    try {
      String? key = await _storage.read(key: _keyName);
      if (key == null) {
        final newKey = Hive.generateSecureKey();
        await _storage.write(key: _keyName, value: base64UrlEncode(newKey));
        return HiveAesCipher(newKey);
      }
      return HiveAesCipher(base64Url.decode(key));
    } catch (e) {
      debugPrint('Error getting encryption cipher: $e');
      return null;
    }
  }

  static Future<bool> canCheckBiometrics() async {
    return false;
  }

  static Future<bool> authenticate() async {
    return true;
  }
}

