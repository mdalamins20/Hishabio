import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final fontProvider = NotifierProvider<FontNotifier, String>(() {
  return FontNotifier();
});

class FontNotifier extends Notifier<String> {
  static const _key = 'app_font_family';

  @override
  String build() {
    _loadFont();
    return 'Inter'; // Default font
  }

  void _loadFont() async {
    final prefs = await SharedPreferences.getInstance();
    final savedFont = prefs.getString(_key);
    if (savedFont != null && savedFont.isNotEmpty) {
      state = savedFont;
    }
  }

  void setFont(String fontFamily) async {
    state = fontFamily;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, fontFamily);
  }
}
