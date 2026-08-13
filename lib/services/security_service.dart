import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive/hive.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter/services.dart';

class SecurityService {
  static final LocalAuthentication _auth = LocalAuthentication();
  static const _storage = FlutterSecureStorage();
  static const _keyName = 'hive_encryption_key';

  /// Get encryption cipher for Hive boxes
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

  /// Check if biometrics are available on the device
  static Future<bool> canCheckBiometrics() async {
    try {
      return await _auth.canCheckBiometrics || await _auth.isDeviceSupported();
    } on PlatformException catch (e) {
      debugPrint('Error checking biometrics: $e');
      return false;
    }
  }

  /// Perform authentication using device lock (Biometrics, PIN, Pattern)
  static Future<bool> authenticate() async {
    try {
      final bool didAuthenticate = await _auth.authenticate(
        localizedReason: 'Please authenticate to unlock Hishabio',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false, // Allows PIN/Pattern if biometrics fail/unavailable
        ),
      );
      return didAuthenticate;
    } on PlatformException catch (e) {
      debugPrint('Authentication error: $e');
      return false;
    }
  }
}
