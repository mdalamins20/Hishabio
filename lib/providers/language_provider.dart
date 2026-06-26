import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LanguageNotifier extends Notifier<Locale> {
  static const String _key = 'selected_language';

  @override
  Locale build() {
    return const Locale('en');
  }

  Future<void> setLanguage(String languageCode) async {
    // Disabled to keep the app in English
    state = const Locale('en');
  }

  bool get isBengali => state.languageCode == 'bn';
  
  Future<bool> isLanguageSet() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(_key);
  }
}

final languageProvider = NotifierProvider<LanguageNotifier, Locale>(() {
  return LanguageNotifier();
});
