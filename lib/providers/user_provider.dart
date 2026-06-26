import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

// Key for profile storage
const String profileBox = 'user_profile';
const String profileKey = 'current_profile';

final userProfileProvider = NotifierProvider<UserProfileNotifier, Map<String, dynamic>?>(() {
  return UserProfileNotifier();
});

class UserProfileNotifier extends Notifier<Map<String, dynamic>?> {
  late Box _box;

  @override
  Map<String, dynamic>? build() {
    _box = Hive.box(profileBox);
    
    // Listen for real-time changes in the Hive box
    final subscription = _box.watch(key: profileKey).listen((event) {
      final data = _box.get(profileKey);
      state = data != null ? Map<String, dynamic>.from(data) : null;
    });
    
    // Ensure subscription is cancelled when provider is disposed
    ref.onDispose(() => subscription.cancel());

    final data = _box.get(profileKey);
    return data != null ? Map<String, dynamic>.from(data) : null;
  }

  Future<void> updateProfile(Map<String, dynamic> profile) async {
    await _box.put(profileKey, profile);
    state = profile;
  }

  Future<void> clearProfile() async {
    await _box.delete(profileKey);
    state = null;
  }
}
