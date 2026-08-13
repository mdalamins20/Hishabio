import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';


class GeneralSettings {
  final bool hapticEnabled;

  GeneralSettings({
    this.hapticEnabled = true,
  });

  GeneralSettings copyWith({
    bool? hapticEnabled,
  }) {
    return GeneralSettings(
      hapticEnabled: hapticEnabled ?? this.hapticEnabled,
    );
  }
}

class GeneralSettingsNotifier extends Notifier<GeneralSettings> {
  late Box _box;

  @override
  GeneralSettings build() {
    _box = Hive.box('settings');
    
    final isFirstLaunch = _box.get('isFirstLaunchDone', defaultValue: false) == false;
    if (isFirstLaunch) {
      _box.put('isFirstLaunchDone', true);
    }

    return GeneralSettings(
      hapticEnabled: _box.get('hapticEnabled', defaultValue: true),
    );
  }

  void updateHaptic(bool value) {
    _box.put('hapticEnabled', value);
    state = state.copyWith(hapticEnabled: value);
  }
}

final generalSettingsProvider = NotifierProvider<GeneralSettingsNotifier, GeneralSettings>(() {
  return GeneralSettingsNotifier();
});
