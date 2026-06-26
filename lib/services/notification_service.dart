import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:flutter/material.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin = FlutterLocalNotificationsPlugin();
  static const int dailyReminderId = 1001;

  static Future<void> initialize({
    void Function(NotificationResponse)? onBackgroundNotificationResponse,
    void Function(NotificationResponse)? onForegroundNotificationResponse,
  }) async {
    try {
      const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      
      const InitializationSettings initializationSettings = InitializationSettings(
        android: initializationSettingsAndroid,
      );

      tz.initializeTimeZones();
      final timeZoneInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timeZoneInfo.identifier));

      await _notificationsPlugin.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: onForegroundNotificationResponse,
        onDidReceiveBackgroundNotificationResponse: onBackgroundNotificationResponse,
      );
    } catch (e) {
      debugPrint("Error initializing notifications: $e");
    }
  }

  static Future<void> scheduleDailyReminder(TimeOfDay time) async {
    final now = tz.TZDateTime.now(tz.local);
    var scheduledDate = tz.TZDateTime(tz.local, now.year, now.month, now.day, time.hour, time.minute);
    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    final AndroidNotificationDetails androidDetails = const AndroidNotificationDetails(
      'daily_reminder_channel_v3',
      'Daily Reminder',
      channelDescription: 'Daily reminder to add your expenses',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      icon: '@mipmap/ic_launcher',
    );

    final NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
    );

    await _notificationsPlugin.cancel(dailyReminderId);

    await _notificationsPlugin.zonedSchedule(
      dailyReminderId,
      'Hishabio Reminder',
      'Have you tracked your expenses for today?',
      scheduledDate,
      notificationDetails,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  static Future<void> cancelDailyReminder() async {
    await _notificationsPlugin.cancel(dailyReminderId);
  }

  static Future<void> showNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'smart_alert_channel_v2',
      'Smart Alerts',
      channelDescription: 'Important alerts and notifications',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      styleInformation: BigTextStyleInformation(body),
    );

    final NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
    );

    await _notificationsPlugin.show(id, title, body, notificationDetails);
  }

  static Future<void> showAIInsightNotification(String title, String body) async {
    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'ai_advisor_channel_v2',
      'AI Financial Advisor',
      channelDescription: 'Smart insights and tips to help you save money',
      importance: Importance.max,
      priority: Priority.high,
      styleInformation: BigTextStyleInformation(body),
      playSound: true,
      enableVibration: true,
    );

    final NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
    );

    await _notificationsPlugin.show(999, title, body, notificationDetails);
  }

  static Future<void> showQuickEntryNotification({String? savedText}) async {
    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'quick_entry_channel_v3',
      'Quick Expense Entry',
      channelDescription: 'Always-on notification for quick expense entry',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      ongoing: true,
      autoCancel: false,
      playSound: false,
      enableVibration: false,
      showWhen: false,
      category: AndroidNotificationCategory.service,
      actions: [
        const AndroidNotificationAction(
          'quick_entry_send',
          'Add Expense',
          icon: DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
          inputs: [
            AndroidNotificationActionInput(
              label: 'e.g. cha 20, rickshaw 50',
            ),
          ],
        ),
      ],
    );

    final NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
    );

    await _notificationsPlugin.show(
      9999,
      'Quick Add',
      savedText ?? 'Type your expense (e.g. cha 20) and hit send',
      notificationDetails,
    );
  }
}
