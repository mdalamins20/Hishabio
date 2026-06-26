import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hive_flutter/hive_flutter.dart';

class LocationReminderService {
  static const String lastNotifiedPlace = 'last_notified_place';

  static Future<void> checkLocationAndNotify() async {
    try {
      // 1. Get current position with a timeout
      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      ).timeout(const Duration(seconds: 10));

      // 2. Get Place details with a timeout
      List<Placemark> placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      ).timeout(const Duration(seconds: 10));

      if (placemarks.isNotEmpty) {
        Placemark place = placemarks.first;
        String placeName = place.name ?? place.street ?? "Nearby Store";
        
        // We use keywords to detect shopping/commercial areas
        // Since free geocoding is limited, we check common patterns
        final List<String> shopKeywords = [
          'Mall', 'Shop', 'Store', 'Market', 'Super', 'Restaurant', 
          'Cafe', 'Hotel', 'Salon', 'Plaza', 'Mart', 'Center', 'Kitchen'
        ];

        bool isCommercial = shopKeywords.any((keyword) => 
          (place.name?.contains(keyword) ?? false) || 
          (place.thoroughfare?.contains(keyword) ?? false) ||
          (place.subLocality?.contains(keyword) ?? false)
        );

        if (isCommercial) {
          final prefs = await SharedPreferences.getInstance();
          String? lastNotified = prefs.getString(lastNotifiedPlace);

          // Update offline cache for dashboard
          final settingsBox = Hive.box('settings');
          await settingsBox.put('last_location_name', placeName);
          await settingsBox.put('last_lat', position.latitude);
          await settingsBox.put('last_lng', position.longitude);

          // Prevent spamming notification for the same place too frequently
          if (lastNotified != placeName) {
            // 1. Show Mobile/System Notification
            await NotificationService.showNotification(
              id: 101,
              title: "Expense Reminder! 💳",
              body: "You are at $placeName. Did you forget to enter your expense?",
            );

            // 2. Log in App's Notification History
            try {
              final notificationBox = Hive.box('notifications');
              final newNote = {
                'id': DateTime.now().millisecondsSinceEpoch.toString(),
                'title': "Expense Reminder!",
                'message': "You are at $placeName. Did you forget to add your entry?",
                'timestamp': DateTime.now().toIso8601String(),
                'isRead': false,
                'type': 'location_alert',
              };
              await notificationBox.add(newNote);
            } catch (e) {
              debugPrint("Failed to save to notification history: $e");
            }

            await prefs.setString(lastNotifiedPlace, placeName);
          }
        }
      }
    } catch (e) {
      debugPrint("Location detection failed: $e");
    }
  }
}
