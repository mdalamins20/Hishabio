import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter/material.dart';
import '../services/notification_service.dart';

class GeneralSettings {
  final bool hapticEnabled;
  final bool dailyReminderEnabled;
  final String reminderTime;
  final bool budgetAlertsEnabled;

  GeneralSettings({
    this.hapticEnabled = true,
    this.dailyReminderEnabled = true,
    this.reminderTime = '20:00',
    this.budgetAlertsEnabled = true,
  });

  GeneralSettings copyWith({
    bool? hapticEnabled,
    bool? dailyReminderEnabled,
    String? reminderTime,
    bool? budgetAlertsEnabled,
  }) {
    return GeneralSettings(
      hapticEnabled: hapticEnabled ?? this.hapticEnabled,
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      reminderTime: reminderTime ?? this.reminderTime,
      budgetAlertsEnabled: budgetAlertsEnabled ?? this.budgetAlertsEnabled,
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
      _box.put('dailyReminderEnabled', true);
      _box.put('reminderTime', '20:00');
      _box.put('isFirstLaunchDone', true);
      
      Future.microtask(() {
        NotificationService.scheduleDailyReminder(const TimeOfDay(hour: 20, minute: 0));
      });
    }

    return GeneralSettings(
      hapticEnabled: _box.get('hapticEnabled', defaultValue: true),
      dailyReminderEnabled: _box.get('dailyReminderEnabled', defaultValue: true),
      reminderTime: _box.get('reminderTime', defaultValue: '20:00'),
      budgetAlertsEnabled: _box.get('budgetAlertsEnabled', defaultValue: true),
    );
  }

  void updateHaptic(bool value) {
    _box.put('hapticEnabled', value);
    state = state.copyWith(hapticEnabled: value);
  }

  void updateDailyReminder(bool value) {
    _box.put('dailyReminderEnabled', value);
    state = state.copyWith(dailyReminderEnabled: value);
    _syncDailyReminder();
  }

  void updateReminderTime(String value) {
    _box.put('reminderTime', value);
    state = state.copyWith(reminderTime: value);
    if (state.dailyReminderEnabled) {
      _syncDailyReminder();
    }
  }

  void _syncDailyReminder() {
    if (state.dailyReminderEnabled) {
      final parts = state.reminderTime.split(':');
      if (parts.length == 2) {
        final time = TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
        NotificationService.scheduleDailyReminder(time);
      }
    } else {
      NotificationService.cancelDailyReminder();
    }
  }

  void updateBudgetAlerts(bool value) {
    _box.put('budgetAlertsEnabled', value);
    state = state.copyWith(budgetAlertsEnabled: value);
  }
}

final generalSettingsProvider = NotifierProvider<GeneralSettingsNotifier, GeneralSettings>(() {
  return GeneralSettingsNotifier();
});
