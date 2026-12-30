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
  final bool isShared;
  final String? sharedFileId;
  final String? sharedRole; // 'owner', 'editor', 'viewer'
  final String? ownerEmail;
  final String? ownerName;
  final String? sharedEncryptionKey;
  final String? lastSharedSyncAt;
  final String? lastRemoteModifiedTime;
  final bool allowCodeJoin;

  ProfileInfo({
    required this.id,
    required this.name,
    this.iconCodePoint,
    this.imagePath,
    this.isShared = false,
    this.sharedFileId,
    this.sharedRole,
    this.ownerEmail,
    this.ownerName,
    this.sharedEncryptionKey,
    this.lastSharedSyncAt,
    this.lastRemoteModifiedTime,
    this.allowCodeJoin = false,
  });

  bool get isSharedOwner => isShared && sharedRole == 'owner';
  bool get isSharedEditor => isShared && (sharedRole == 'owner' || sharedRole == 'editor');
  bool get isReadOnlyViewer => isShared && sharedRole == 'viewer';

  ProfileInfo copyWith({
    String? id,
    String? name,
    int? iconCodePoint,
    bool clearIconCodePoint = false,
    String? imagePath,
    bool clearImagePath = false,
    bool? isShared,
    String? sharedFileId,
    bool clearSharedFileId = false,
    String? sharedRole,
    bool clearSharedRole = false,
    String? ownerEmail,
    bool clearOwnerEmail = false,
    String? ownerName,
    bool clearOwnerName = false,
    String? sharedEncryptionKey,
    bool clearSharedEncryptionKey = false,
    String? lastSharedSyncAt,
    String? lastRemoteModifiedTime,
    bool? allowCodeJoin,
  }) {
    return ProfileInfo(
      id: id ?? this.id,
      name: name ?? this.name,
      iconCodePoint: clearIconCodePoint ? null : (iconCodePoint ?? this.iconCodePoint),
      imagePath: clearImagePath ? null : (imagePath ?? this.imagePath),
      isShared: isShared ?? this.isShared,
      sharedFileId: clearSharedFileId ? null : (sharedFileId ?? this.sharedFileId),
      sharedRole: clearSharedRole ? null : (sharedRole ?? this.sharedRole),
      ownerEmail: clearOwnerEmail ? null : (ownerEmail ?? this.ownerEmail),
      ownerName: clearOwnerName ? null : (ownerName ?? this.ownerName),
      sharedEncryptionKey: clearSharedEncryptionKey ? null : (sharedEncryptionKey ?? this.sharedEncryptionKey),
      lastSharedSyncAt: lastSharedSyncAt ?? this.lastSharedSyncAt,
      lastRemoteModifiedTime: lastRemoteModifiedTime ?? this.lastRemoteModifiedTime,
      allowCodeJoin: allowCodeJoin ?? this.allowCodeJoin,
    );
  }

  factory ProfileInfo.fromJson(Map<dynamic, dynamic> json) {
    return ProfileInfo(
      id: json['id'] as String,
      name: json['name'] as String,
      iconCodePoint: json['iconCodePoint'] as int?,
      imagePath: json['imagePath'] as String?,
      isShared: json['isShared'] == true,
      sharedFileId: json['sharedFileId']?.toString(),
      sharedRole: json['sharedRole']?.toString(),
      ownerEmail: json['ownerEmail']?.toString(),
      ownerName: json['ownerName']?.toString(),
      sharedEncryptionKey: json['sharedEncryptionKey']?.toString(),
      lastSharedSyncAt: json['lastSharedSyncAt']?.toString(),
      lastRemoteModifiedTime: json['lastRemoteModifiedTime']?.toString(),
      allowCodeJoin: json['allowCodeJoin'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      if (iconCodePoint != null) 'iconCodePoint': iconCodePoint,
      if (imagePath != null) 'imagePath': imagePath,
      if (isShared) 'isShared': isShared,
      if (sharedFileId != null) 'sharedFileId': sharedFileId,
      if (sharedRole != null) 'sharedRole': sharedRole,
      if (ownerEmail != null) 'ownerEmail': ownerEmail,
      if (ownerName != null) 'ownerName': ownerName,
      if (sharedEncryptionKey != null) 'sharedEncryptionKey': sharedEncryptionKey,
      if (lastSharedSyncAt != null) 'lastSharedSyncAt': lastSharedSyncAt,
      if (lastRemoteModifiedTime != null) 'lastRemoteModifiedTime': lastRemoteModifiedTime,
      if (allowCodeJoin) 'allowCodeJoin': allowCodeJoin,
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
        return p.copyWith(
          name: newName,
          iconCodePoint: iconCodePoint,
          imagePath: imagePath,
        );
      }
      return p;
    }).toList();
    
    await _box.put(profilesKey, updatedProfiles.map((e) => e.toJson()).toList());
    state = ProfileState(profiles: updatedProfiles, activeProfileId: state.activeProfileId);
  }

  Future<void> updateProfile(ProfileInfo updated) async {
    final updatedProfiles = state.profiles.map((p) {
      if (p.id == updated.id) return updated;
      return p;
    }).toList();

    await _box.put(profilesKey, updatedProfiles.map((e) => e.toJson()).toList());
    state = ProfileState(profiles: updatedProfiles, activeProfileId: state.activeProfileId);
  }

  Future<ProfileInfo> addOrUpdateSharedProfile(ProfileInfo sharedProfile, {bool switchToIt = true}) async {
    final existingIdx = state.profiles.indexWhere(
      (p) => p.id == sharedProfile.id || (sharedProfile.sharedFileId != null && p.sharedFileId == sharedProfile.sharedFileId),
    );

    List<ProfileInfo> updatedProfiles;
    ProfileInfo targetProfile;
    if (existingIdx != -1) {
      final existing = state.profiles[existingIdx];
      targetProfile = sharedProfile.copyWith(id: existing.id);
      updatedProfiles = [...state.profiles];
      updatedProfiles[existingIdx] = targetProfile;
    } else {
      targetProfile = sharedProfile;
      updatedProfiles = [...state.profiles, targetProfile];
    }

    await _box.put(profilesKey, updatedProfiles.map((e) => e.toJson()).toList());
    await HiveHelper.openProfileBoxes(targetProfile.id);

    if (switchToIt) {
      await _box.put(currentProfileKey, targetProfile.id);
      state = ProfileState(profiles: updatedProfiles, activeProfileId: targetProfile.id);
    } else {
      state = ProfileState(profiles: updatedProfiles, activeProfileId: state.activeProfileId);
    }
    return targetProfile;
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
    final loaded = _loadState();
    await HiveHelper.openProfileBoxes(loaded.activeProfileId);
    state = loaded;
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
