import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';
import '../services/hive_helper.dart';

const String appProfilesBox = 'app_profiles';
const String profilesKey = 'all_profiles';
const String currentProfileKey = 'current_profile_id';

class ProfileInfo {
  final String id;
  final String name;
  final int? iconCodePoint;
  final String? imagePath;

  ProfileInfo({required this.id, required this.name, this.iconCodePoint, this.imagePath});

  factory ProfileInfo.fromJson(Map<dynamic, dynamic> json) {
    return ProfileInfo(
      id: json['id'] as String,
      name: json['name'] as String,
      iconCodePoint: json['iconCodePoint'] as int?,
      imagePath: json['imagePath'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      if (iconCodePoint != null) 'iconCodePoint': iconCodePoint,
      if (imagePath != null) 'imagePath': imagePath,
    };
  }
}

class ProfileState {
  final List<ProfileInfo> profiles;
  final String activeProfileId;

  ProfileState({required this.profiles, required this.activeProfileId});

  ProfileInfo? get activeProfile => profiles.isEmpty ? null : profiles.firstWhere(
    (p) => p.id == activeProfileId, 
    orElse: () => profiles.first
  );
}

final profileManagerProvider = NotifierProvider<ProfileManagerNotifier, ProfileState>(() {
  return ProfileManagerNotifier();
});

class ProfileManagerNotifier extends Notifier<ProfileState> {
  late Box _box;

  @override
  ProfileState build() {
    _box = Hive.box(appProfilesBox);
    return _loadState();
  }

  ProfileState _loadState() {
    final activeId = _box.get(currentProfileKey, defaultValue: 'default');
    final profilesData = _box.get(profilesKey) as List<dynamic>?;

    List<ProfileInfo> profiles = [];
    if (profilesData != null && profilesData.isNotEmpty) {
      profiles = profilesData.map((e) => ProfileInfo.fromJson(e as Map<dynamic, dynamic>)).toList();
    }

    return ProfileState(profiles: profiles, activeProfileId: activeId);
  }

  Future<void> addProfile(String name, {int? iconCodePoint, String? imagePath}) async {
    final newProfile = ProfileInfo(id: const Uuid().v4(), name: name, iconCodePoint: iconCodePoint, imagePath: imagePath);
    final updatedProfiles = [...state.profiles, newProfile];
    
    await _box.put(profilesKey, updatedProfiles.map((e) => e.toJson()).toList());
    
    String newActiveId = state.activeProfileId;
    if (state.profiles.isEmpty) {
      newActiveId = newProfile.id;
      await _box.put(currentProfileKey, newActiveId);
      await HiveHelper.openProfileBoxes(newActiveId);
    }
    
    state = ProfileState(profiles: updatedProfiles, activeProfileId: newActiveId);
  }

  Future<void> editProfile(String id, String newName, {int? iconCodePoint, String? imagePath}) async {
    final updatedProfiles = state.profiles.map((p) {
      if (p.id == id) {
        return ProfileInfo(id: id, name: newName, iconCodePoint: iconCodePoint, imagePath: imagePath);
      }
      return p;
    }).toList();
    
    await _box.put(profilesKey, updatedProfiles.map((e) => e.toJson()).toList());
    state = ProfileState(profiles: updatedProfiles, activeProfileId: state.activeProfileId);
  }

  Future<void> deleteProfile(String id) async {
    if (state.profiles.length <= 1) return; // Cannot delete the last profile
    if (state.activeProfileId == id) {
      // If deleting the active profile, switch to the first available one
      final newActiveProfile = state.profiles.firstWhere((p) => p.id != id);
      await switchProfile(newActiveProfile.id);
    }
    
    final updatedProfiles = state.profiles.where((p) => p.id != id).toList();
    await _box.put(profilesKey, updatedProfiles.map((e) => e.toJson()).toList());
    
    // Note: We might want to clear the hive boxes for the deleted profile here
    // HiveHelper.deleteProfileBoxes(id); // assuming we have a method for it
    
    // state activeProfileId might have changed from the switchProfile call above
    // so we get it from _box again
    final activeId = _box.get(currentProfileKey, defaultValue: 'default');
    state = ProfileState(profiles: updatedProfiles, activeProfileId: activeId);
  }

  Future<void> reload() async {
    state = _loadState();
  }

  Future<void> switchProfile(String profileId) async {
    if (state.activeProfileId == profileId) return;

    // Save active profile ID
    await _box.put(currentProfileKey, profileId);
    
    // Open the new profile's Hive boxes
    await HiveHelper.openProfileBoxes(profileId);

    // Update state to trigger rebuilding of dependent providers
    state = ProfileState(profiles: state.profiles, activeProfileId: profileId);
  }
}
