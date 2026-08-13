import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:local_auth/local_auth.dart';

class Currency {
  final String code;
  final String symbol;
  final String name;

  Currency({required this.code, required this.symbol, required this.name});
}

final worldCurrencies = [
  Currency(code: 'BDT', symbol: '৳', name: 'Bangladeshi Taka'),
  Currency(code: 'USD', symbol: r'$', name: 'US Dollar'),
  Currency(code: 'EUR', symbol: '€', name: 'Euro'),
  Currency(code: 'GBP', symbol: '£', name: 'British Pound'),
  Currency(code: 'INR', symbol: '₹', name: 'Indian Rupee'),
  Currency(code: 'JPY', symbol: '¥', name: 'Japanese Yen'),
  Currency(code: 'CAD', symbol: r'C$', name: 'Canadian Dollar'),
  Currency(code: 'AUD', symbol: r'A$', name: 'Australian Dollar'),
  Currency(code: 'SAR', symbol: '﷼', name: 'Saudi Riyal'),
  Currency(code: 'AED', symbol: 'د.إ', name: 'UAE Dirham'),
  Currency(code: 'CNY', symbol: '¥', name: 'Chinese Yuan'),
  Currency(code: 'PKR', symbol: '₨', name: 'Pakistani Rupee'),
  Currency(code: 'TRY', symbol: '₺', name: 'Turkish Lira'),
  Currency(code: 'RUB', symbol: '₽', name: 'Russian Ruble'),
  Currency(code: 'MYR', symbol: 'RM', name: 'Malaysian Ringgit'),
  Currency(code: 'SGD', symbol: r'S$', name: 'Singapore Dollar'),
];

class CurrencyNotifier extends Notifier<Currency> {
  @override
  Currency build() {
    _loadCurrency();
    return worldCurrencies[0];
  }

  Future<void> _loadCurrency() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString('currency_code') ?? 'BDT';
    state = worldCurrencies.firstWhere((c) => c.code == code, orElse: () => worldCurrencies[0]);
  }

  Future<void> setCurrency(Currency currency) async {
    state = currency;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('currency_code', currency.code);
  }
}

final currencyProvider = NotifierProvider<CurrencyNotifier, Currency>(() {
  return CurrencyNotifier();
});

class SecurityNotifier extends Notifier<bool> {
  final LocalAuthentication _auth = LocalAuthentication();

  @override
  bool build() {
    _loadLockState();
    return false;
  }

  Future<void> _loadLockState() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getBool('biometric_lock') ?? false;
  }

  Future<bool> toggleLock(bool value) async {
    if (value) {
      try {
        final bool canAuthenticateWithBiometrics = await _auth.canCheckBiometrics;
        final bool canAuthenticate = canAuthenticateWithBiometrics || await _auth.isDeviceSupported();

        if (!canAuthenticate) return false;

        final bool didAuthenticate = await _auth.authenticate(
          localizedReason: 'Please authenticate to enable biometric lock',
          options: const AuthenticationOptions(
            stickyAuth: true,
            biometricOnly: false,
          ),
        );

        if (didAuthenticate) {
          state = true;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('biometric_lock', true);
          return true;
        }
        return false;
      } catch (e) {
        return false;
      }
    } else {
      state = false;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('biometric_lock', false);
      return true;
    }
  }
}

final lockProvider = NotifierProvider<SecurityNotifier, bool>(() {
  return SecurityNotifier();
});

class AutoBackupNotifier extends Notifier<bool> {
  @override
  bool build() {
    _loadState();
    return true;
  }
  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getBool('auto_backup') ?? true;
  }
  Future<void> toggle(bool val) async {
    state = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('auto_backup', val);
  }
}
final autoBackupProvider = NotifierProvider<AutoBackupNotifier, bool>(AutoBackupNotifier.new);

class BackupFrequencyNotifier extends Notifier<int> {
  @override
  int build() {
    _loadState();
    return 24; // Default 24 hours
  }
  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getInt('backup_frequency') ?? 24;
  }
  Future<void> setFrequency(int hours) async {
    state = hours;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('backup_frequency', hours);
  }
}
final backupFrequencyProvider = NotifierProvider<BackupFrequencyNotifier, int>(BackupFrequencyNotifier.new);

class LastBackupNotifier extends Notifier<DateTime?> {
  @override
  DateTime? build() {
    _loadState();
    return null;
  }
  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final iso = prefs.getString('last_backup_time');
    if (iso != null) state = DateTime.parse(iso);
  }
  Future<void> update() async {
    state = DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('last_backup_time', state!.toIso8601String());
  }
}
final lastBackupProvider = NotifierProvider<LastBackupNotifier, DateTime?>(LastBackupNotifier.new);
