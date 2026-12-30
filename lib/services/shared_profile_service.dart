import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/budget_model.dart';
import '../models/category_model.dart';
import '../models/loan.dart';
import '../models/note_model.dart';
import '../models/savings_goal.dart';
import '../models/subscription.dart';
import '../models/sync_log_model.dart';
import '../models/transaction.dart';
import '../providers/accounts_provider.dart';
import '../providers/budgets_provider.dart';
import '../providers/categories_provider.dart';
import '../providers/loans_provider.dart';
import '../providers/notes_provider.dart';
import '../providers/profile_manager.dart';
import '../providers/savings_provider.dart';
import '../providers/split_bill_provider.dart';
import '../providers/subscriptions_provider.dart';
import '../providers/sync_logs_provider.dart';
import '../providers/transactions_provider.dart';
import 'google_drive_service.dart';
import 'hive_helper.dart';
import 'shared_merge_engine.dart';
import 'shared_sync_metadata.dart';

final sharedProfileServiceProvider = Provider<SharedProfileService>((ref) {
  return SharedProfileService(ref);
});

/// Represents a member with access to a shared Google Drive profile.
class SharedMemberInfo {
  final String permissionId;
  final String email;
  final String displayName;
  final String? photoUrl;
  final String role; // 'owner', 'editor', 'viewer'
  final String type; // 'user', 'anyone'

  const SharedMemberInfo({
    required this.permissionId,
    required this.email,
    required this.displayName,
    this.photoUrl,
    required this.role,
    required this.type,
  });
}

/// Represents a shared profile discovered via Google Drive's "Shared with me" (Gmail Invite).
class PendingDriveInvite {
  final String fileId;
  final String profileName;
  final String ownerName;
  final String ownerEmail;
  final String role; // 'editor' or 'viewer'
  final String? modifiedTime;
  final String? appPropertyKey;
  final bool alreadyJoined;

  const PendingDriveInvite({
    required this.fileId,
    required this.profileName,
    required this.ownerName,
    required this.ownerEmail,
    required this.role,
    this.modifiedTime,
    this.appPropertyKey,
    this.alreadyJoined = false,
  });

  bool get needsShareCodeKey => appPropertyKey == null || appPropertyKey!.isEmpty;
}

/// Compact Share Code / QR payload (`HSB1:<base64url>`).
class SharedInvitePayload {
  final String fileId;
  final String encryptionKey;
  final String profileName;
  final String ownerName;
  final String role;

  const SharedInvitePayload({
    required this.fileId,
    required this.encryptionKey,
    required this.profileName,
    required this.ownerName,
    required this.role,
  });

  static const String prefix = 'HSB1:';

  String encode() {
    final map = {
      'f': fileId,
      'k': encryptionKey,
      'n': profileName,
      'o': ownerName,
      'r': role,
    };
    final bytes = utf8.encode(jsonEncode(map));
    return '$prefix${base64UrlEncode(bytes).replaceAll('=', '')}';
  }

  static SharedInvitePayload? tryParse(String raw) {
    try {
      var trimmed = raw.trim();
      final idx = trimmed.indexOf(prefix);
      if (idx == -1) return null;
      var body = trimmed.substring(idx + prefix.length).split(RegExp(r'\s+')).first;
      while (body.length % 4 != 0) {
        body += '=';
      }
      final jsonStr = utf8.decode(base64Url.decode(body));
      final map = jsonDecode(jsonStr) as Map<String, dynamic>;
      final fileId = map['f']?.toString().trim() ?? '';
      final key = map['k']?.toString().trim() ?? '';
      if (fileId.isEmpty || key.isEmpty) return null;
      return SharedInvitePayload(
        fileId: fileId,
        encryptionKey: key,
        profileName: map['n']?.toString().trim().isNotEmpty == true ? map['n'].toString().trim() : 'Shared Profile',
        ownerName: map['o']?.toString().trim() ?? 'Owner',
        role: map['r']?.toString() == 'viewer' ? 'viewer' : 'editor',
      );
    } catch (_) {
      return null;
    }
  }
}

class SharedSyncResult {
  final bool success;
  final String message;
  final bool remoteUpdatedLocal;
  final bool localPushedRemote;
  final bool accessRevoked;

  const SharedSyncResult({
    required this.success,
    required this.message,
    this.remoteUpdatedLocal = false,
    this.localPushedRemote = false,
    this.accessRevoked = false,
  });
}

class SharedProfileService {
  static const String _sharedFolderName = 'Hishabio Shared';
  static const String _filePrefix = 'Hishabio_Shared_';

  final Ref _ref;
  bool isApplyingRemoteSync = false;
  bool _syncInFlight = false;
  String? lastError;

  SharedProfileService(this._ref);

  Future<GoogleSignInAccount?> get currentUser => _ref.read(googleDriveServiceProvider).currentUser;

  Future<GoogleSignInAccount?> signIn() => _ref.read(googleDriveServiceProvider).signIn();

  Future<drive.DriveApi?> _getDriveApi() async {
    final account = await currentUser;
    if (account == null) {
      lastError = 'Please sign in with Google Drive first.';
      return null;
    }
    try {
      final authHeaders = await account.authHeaders;
      final client = GoogleAuthClient(authHeaders);
      return drive.DriveApi(client);
    } catch (e) {
      lastError = 'Google Drive auth error: $e';
      return null;
    }
  }

  /// Generates a 256-bit (32-byte) AES key encoded as base64.
  String generateEncryptionKey() => SharedMergeEngine.generateEncryptionKey();

  /// Encrypts the full shared profile payload with AES-256-CBC and a random 16-byte IV.
  String _encryptEnvelope({
    required Map<String, dynamic> innerPayload,
    required String base64Key,
    required String profileName,
    required String ownerEmail,
    required String ownerName,
  }) =>
      SharedMergeEngine.encryptEnvelope(
        innerPayload: innerPayload,
        base64Key: base64Key,
        profileName: profileName,
        ownerEmail: ownerEmail,
        ownerName: ownerName,
      );

  /// Decrypts and validates an AES-256 envelope downloaded from Google Drive.
  Map<String, dynamic> _decryptEnvelope(String rawEnvelope, String base64Key) =>
      SharedMergeEngine.decryptEnvelope(rawEnvelope, base64Key);

  /// Finds or creates the dedicated "Hishabio Shared" folder in the Owner's Google Drive.
  Future<String?> _getOrCreateSharedFolder(drive.DriveApi api) async {
    final existing = await api.files.list(
      q: "name = '$_sharedFolderName' and mimeType = 'application/vnd.google-apps.folder' and trashed = false and 'me' in owners",
      spaces: 'drive',
      $fields: 'files(id, name)',
    );
    if (existing.files != null && existing.files!.isNotEmpty) {
      return existing.files!.first.id;
    }

    final folder = drive.File()
      ..name = _sharedFolderName
      ..mimeType = 'application/vnd.google-apps.folder';
    final created = await api.files.create(folder, $fields: 'id');
    return created.id;
  }

  /// Builds the Share Code string (`HSB1:...`) for an active shared profile.
  String? buildShareCode(ProfileInfo profile, {String role = 'editor'}) {
    if (!profile.isShared || profile.sharedFileId == null || profile.sharedEncryptionKey == null) {
      return null;
    }
    return SharedInvitePayload(
      fileId: profile.sharedFileId!,
      encryptionKey: profile.sharedEncryptionKey!,
      profileName: profile.name,
      ownerName: profile.ownerName ?? 'Owner',
      role: role,
    ).encode();
  }

  /// Enables sharing for a local profile: uploads encrypted initial snapshot to Drive.
  Future<ProfileInfo?> enableSharing(
    ProfileInfo profile, {
    bool allowCodeJoin = true,
    String codeJoinRole = 'editor',
  }) async {
    lastError = null;
    final api = await _getDriveApi();
    final account = await currentUser;
    if (api == null || account == null) return null;

    try {
      await HiveHelper.openProfileBoxes(profile.id);

      final folderId = await _getOrCreateSharedFolder(api);
      final encryptionKey = profile.sharedEncryptionKey ?? generateEncryptionKey();
      final ownerName = (account.displayName?.trim().isNotEmpty == true) ? account.displayName!.trim() : account.email.split('@').first;
      final ownerEmail = account.email;

      // Build initial snapshot & metadata
      final meta = SharedSyncMetadata.load(profile.id);
      final localCollections = _readAllLocalCollections(profile.id);
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      _stampLocalChanges(
        localCollections: localCollections,
        meta: meta,
        authorName: ownerName,
        authorEmail: ownerEmail,
        nowMs: nowMs,
      );

      final innerPayload = _buildInnerPayload(
        profileName: profile.name,
        ownerName: ownerName,
        ownerEmail: ownerEmail,
        collections: localCollections,
        meta: meta,
      );

      final envelopeJson = _encryptEnvelope(
        innerPayload: innerPayload,
        base64Key: encryptionKey,
        profileName: profile.name,
        ownerEmail: ownerEmail,
        ownerName: ownerName,
      );
      final bytes = utf8.encode(envelopeJson);
      final media = drive.Media(Stream.value(bytes), bytes.length);

      final appProps = <String, String>{
        'hsb_type': 'shared_profile',
        'hsb_name': profile.name,
        'hsb_owner': ownerName,
        'hsb_owner_email': ownerEmail,
        // Only store key in appProperties when link-join is OFF (Gmail-only mode)
        if (!allowCodeJoin) 'hsb_k': encryptionKey,
      };

      drive.File createdFile;
      if (profile.sharedFileId != null && profile.sharedFileId!.isNotEmpty) {
        final updateMeta = drive.File()
          ..name = '$_filePrefix${profile.id}.json'
          ..appProperties = appProps;
        createdFile = await api.files.update(
          updateMeta,
          profile.sharedFileId!,
          uploadMedia: media,
          $fields: 'id, modifiedTime',
        );
      } else {
        final fileMeta = drive.File()
          ..name = '$_filePrefix${profile.id}.json'
          ..mimeType = 'application/json'
          ..parents = folderId != null ? [folderId] : null
          ..appProperties = appProps;
        createdFile = await api.files.create(
          fileMeta,
          uploadMedia: media,
          $fields: 'id, modifiedTime',
        );
      }

      final fileId = createdFile.id;
      if (fileId == null) {
        lastError = 'Failed to create shared file on Google Drive.';
        return null;
      }

      if (allowCodeJoin) {
        await _ensureAnyonePermission(api, fileId, role: codeJoinRole);
      }

      // Persist baseline snapshots & wallet balances
      _updateSnapshotsAndBalances(localCollections, meta);
      await meta.save(profile.id);

      final updatedProfile = profile.copyWith(
        isShared: true,
        sharedFileId: fileId,
        sharedRole: 'owner',
        ownerEmail: ownerEmail,
        ownerName: ownerName,
        sharedEncryptionKey: encryptionKey,
        lastSharedSyncAt: DateTime.now().toIso8601String(),
        lastRemoteModifiedTime: createdFile.modifiedTime?.toIso8601String(),
        allowCodeJoin: allowCodeJoin,
      );

      await _ref.read(profileManagerProvider.notifier).updateProfile(updatedProfile);
      await _addSyncLog('Shared Profile Enabled', true, {
        'Profile': [updatedProfile.name],
        'Mode': [allowCodeJoin ? 'Gmail + Share Code & QR' : 'Gmail Invite Only'],
      });
      return updatedProfile;
    } catch (e, stack) {
      debugPrint('SharedProfileService.enableSharing error: $e\n$stack');
      lastError = 'Could not enable sharing: $e';
      return null;
    }
  }

  Future<void> _ensureAnyonePermission(drive.DriveApi api, String fileId, {required String role}) async {
    final driveRole = role == 'viewer' ? 'reader' : 'writer';
    final perms = await api.permissions.list(fileId, $fields: 'permissions(id,type,role)');
    final existingAnyone = perms.permissions?.where((p) => p.type == 'anyone').toList() ?? [];
    if (existingAnyone.isNotEmpty) {
      final perm = existingAnyone.first;
      if (perm.id != null && perm.role != driveRole) {
        await api.permissions.update(drive.Permission(role: driveRole), fileId, perm.id!);
      }
      return;
    }
    await api.permissions.create(
      drive.Permission(type: 'anyone', role: driveRole),
      fileId,
    );
  }

  /// Toggles whether anyone with the Share Code / QR (and AES key) can join.
  Future<ProfileInfo?> setCodeJoinEnabled(
    ProfileInfo profile, {
    required bool enabled,
    String role = 'editor',
  }) async {
    lastError = null;
    if (!profile.isSharedOwner || profile.sharedFileId == null) return null;
    final api = await _getDriveApi();
    if (api == null) return null;

    try {
      final fileId = profile.sharedFileId!;
      if (enabled) {
        await _ensureAnyonePermission(api, fileId, role: role);
      } else {
        final perms = await api.permissions.list(fileId, $fields: 'permissions(id,type)');
        for (final p in (perms.permissions ?? <drive.Permission>[])) {
          if (p.type == 'anyone' && p.id != null) {
            await api.permissions.delete(fileId, p.id!);
          }
        }
      }

      // Keep key in appProperties only when link-join is OFF (Gmail-only mode)
      final patchFile = drive.File()
        ..appProperties = {
          'hsb_k': enabled ? '' : (profile.sharedEncryptionKey ?? ''),
        };
      await api.files.update(patchFile, fileId);

      final updated = profile.copyWith(allowCodeJoin: enabled);
      await _ref.read(profileManagerProvider.notifier).updateProfile(updated);
      return updated;
    } catch (e) {
      lastError = 'Failed to update Code/QR join setting: $e';
      return null;
    }
  }

  /// Invites a family member directly via their Gmail address with Editor or Viewer role.
  Future<bool> inviteByGmail(
    ProfileInfo profile,
    String email, {
    String role = 'editor',
  }) async {
    lastError = null;
    if (!profile.isSharedOwner || profile.sharedFileId == null) {
      lastError = 'Only the profile owner can invite members.';
      return false;
    }
    final trimmedEmail = email.trim().toLowerCase();
    if (trimmedEmail.isEmpty || !trimmedEmail.contains('@')) {
      lastError = 'Please enter a valid Gmail address.';
      return false;
    }

    final api = await _getDriveApi();
    if (api == null) return false;

    try {
      final driveRole = role == 'viewer' ? 'reader' : 'writer';
      await api.permissions.create(
        drive.Permission(
          type: 'user',
          role: driveRole,
          emailAddress: trimmedEmail,
        ),
        profile.sharedFileId!,
        sendNotificationEmail: true,
        emailMessage: 'You have been invited to join "${profile.name}" on Hishabio (${role == 'viewer' ? 'View Only' : 'Editor'}). Open Hishabio -> Profiles -> Join Shared Profile -> Gmail Invites!',
      );
      return true;
    } catch (e) {
      debugPrint('SharedProfileService.inviteByGmail error: $e');
      lastError = 'Could not invite $trimmedEmail: $e';
      return false;
    }
  }

  /// Lists all active members on a shared profile's Google Drive file.
  Future<List<SharedMemberInfo>> listMembers(ProfileInfo profile) async {
    lastError = null;
    if (!profile.isShared || profile.sharedFileId == null) return const [];
    final api = await _getDriveApi();
    if (api == null) return const [];

    try {
      final res = await api.permissions.list(
        profile.sharedFileId!,
        $fields: 'permissions(id,type,role,emailAddress,displayName,photoLink)',
      );
      final list = <SharedMemberInfo>[];
      for (final p in (res.permissions ?? <drive.Permission>[])) {
        if (p.type == 'anyone') continue;
        final mappedRole = p.role == 'owner'
            ? 'owner'
            : (p.role == 'writer' || p.role == 'organizer' || p.role == 'fileOrganizer')
                ? 'editor'
                : 'viewer';
        list.add(
          SharedMemberInfo(
            permissionId: p.id ?? '',
            email: p.emailAddress ?? '',
            displayName: (p.displayName?.trim().isNotEmpty == true)
                ? p.displayName!.trim()
                : (p.emailAddress?.split('@').first ?? 'Member'),
            photoUrl: p.photoLink,
            role: mappedRole,
            type: p.type ?? 'user',
          ),
        );
      }
      // Sort owner first, then editors, then viewers
      list.sort((a, b) {
        const order = {'owner': 0, 'editor': 1, 'viewer': 2};
        return (order[a.role] ?? 3).compareTo(order[b.role] ?? 3);
      });
      return list;
    } catch (e) {
      debugPrint('SharedProfileService.listMembers error: $e');
      lastError = 'Failed to load members: $e';
      return const [];
    }
  }

  Future<bool> updateMemberRole(ProfileInfo profile, String permissionId, String newRole) async {
    lastError = null;
    if (!profile.isSharedOwner || profile.sharedFileId == null) return false;
    final api = await _getDriveApi();
    if (api == null) return false;

    try {
      final driveRole = newRole == 'viewer' ? 'reader' : 'writer';
      await api.permissions.update(
        drive.Permission(role: driveRole),
        profile.sharedFileId!,
        permissionId,
      );
      return true;
    } catch (e) {
      lastError = 'Could not update role: $e';
      return false;
    }
  }

  Future<bool> removeMember(ProfileInfo profile, String permissionId) async {
    lastError = null;
    if (!profile.isSharedOwner || profile.sharedFileId == null) return false;
    final api = await _getDriveApi();
    if (api == null) return false;

    try {
      await api.permissions.delete(profile.sharedFileId!, permissionId);
      return true;
    } catch (e) {
      lastError = 'Could not remove member: $e';
      return false;
    }
  }

  /// Rotates the AES-256 key so all previously distributed Share Codes / QR Codes stop working.
  Future<ProfileInfo?> rotateShareKey(ProfileInfo profile) async {
    lastError = null;
    if (!profile.isSharedOwner || profile.sharedFileId == null) return null;
    final newKey = generateEncryptionKey();
    final updated = profile.copyWith(sharedEncryptionKey: newKey);
    await _ref.read(profileManagerProvider.notifier).updateProfile(updated);

    final result = await syncSharedProfile(updated, forcePush: true);
    if (!result.success) return null;

    if (!updated.allowCodeJoin) {
      final api = await _getDriveApi();
      if (api != null) {
        try {
          await api.files.update(drive.File()..appProperties = {'hsb_k': newKey}, updated.sharedFileId!);
        } catch (_) {}
      }
    }
    return _ref.read(profileManagerProvider).profiles.firstWhere((p) => p.id == profile.id, orElse: () => updated);
  }

  /// Stops sharing (Owner revokes all members; Member leaves the shared profile locally).
  Future<bool> stopSharingOrLeave(ProfileInfo profile, {bool deleteLocalProfile = false}) async {
    lastError = null;
    try {
      if (profile.isSharedOwner && profile.sharedFileId != null) {
        final api = await _getDriveApi();
        if (api != null) {
          final perms = await api.permissions.list(profile.sharedFileId!, $fields: 'permissions(id,role)');
          for (final p in (perms.permissions ?? <drive.Permission>[])) {
            if (p.role != 'owner' && p.id != null) {
              try {
                await api.permissions.delete(profile.sharedFileId!, p.id!);
              } catch (_) {}
            }
          }
        }
        final localOnly = profile.copyWith(
          isShared: false,
          clearSharedFileId: true,
          clearSharedRole: true,
          clearOwnerEmail: true,
          clearOwnerName: true,
          clearSharedEncryptionKey: true,
          allowCodeJoin: false,
        );
        await _ref.read(profileManagerProvider.notifier).updateProfile(localOnly);
        await SharedSyncMetadata.clear(profile.id);
        return true;
      } else {
        // Member leaving shared profile
        await SharedSyncMetadata.clear(profile.id);
        if (deleteLocalProfile && _ref.read(profileManagerProvider).profiles.length > 1) {
          await _ref.read(profileManagerProvider.notifier).deleteProfile(profile.id);
        } else {
          final detached = profile.copyWith(
            isShared: false,
            clearSharedFileId: true,
            clearSharedRole: true,
            clearOwnerEmail: true,
            clearOwnerName: true,
            clearSharedEncryptionKey: true,
            allowCodeJoin: false,
          );
          await _ref.read(profileManagerProvider.notifier).updateProfile(detached);
        }
        return true;
      }
    } catch (e) {
      lastError = 'Failed to stop sharing: $e';
      return false;
    }
  }

  /// Discovers profiles shared directly with the signed-in user's Gmail via Google Drive.
  Future<List<PendingDriveInvite>> fetchPendingGmailInvites() async {
    lastError = null;
    final api = await _getDriveApi();
    if (api == null) return const [];

    try {
      final res = await api.files.list(
        q: "sharedWithMe = true and trashed = false and name contains '$_filePrefix'",
        spaces: 'drive',
        $fields: 'files(id, name, modifiedTime, owners(displayName, emailAddress), capabilities(canEdit), appProperties)',
      );

      final existingFileIds = _ref
          .read(profileManagerProvider)
          .profiles
          .where((p) => p.sharedFileId != null)
          .map((p) => p.sharedFileId!)
          .toSet();

      final invites = <PendingDriveInvite>[];
      for (final f in (res.files ?? <drive.File>[])) {
        final id = f.id;
        if (id == null) continue;
        final props = f.appProperties ?? {};
        final owner = (f.owners != null && f.owners!.isNotEmpty) ? f.owners!.first : null;
        final profileName = props['hsb_name']?.trim().isNotEmpty == true
            ? props['hsb_name']!.trim()
            : (f.name?.replaceFirst(_filePrefix, '').replaceAll('.json', '') ?? 'Shared Family Profile');
        final key = props['hsb_k']?.trim();

        invites.add(
          PendingDriveInvite(
            fileId: id,
            profileName: profileName,
            ownerName: props['hsb_owner'] ?? owner?.displayName ?? 'Owner',
            ownerEmail: props['hsb_owner_email'] ?? owner?.emailAddress ?? '',
            role: f.capabilities?.canEdit == true ? 'editor' : 'viewer',
            modifiedTime: f.modifiedTime?.toIso8601String(),
            appPropertyKey: (key != null && key.isNotEmpty) ? key : null,
            alreadyJoined: existingFileIds.contains(id),
          ),
        );
      }
      return invites;
    } catch (e) {
      debugPrint('SharedProfileService.fetchPendingGmailInvites error: $e');
      lastError = 'Could not load Gmail invites: $e';
      return const [];
    }
  }

  /// Joins a shared profile using a pasted Share Code or scanned QR Code (`HSB1:...`).
  Future<ProfileInfo?> joinByShareCode(String rawCode) async {
    lastError = null;
    final payload = SharedInvitePayload.tryParse(rawCode);
    if (payload == null) {
      lastError = 'Invalid Hishabio Share Code or QR Code.';
      return null;
    }
    return _joinWithFileAndKey(
      fileId: payload.fileId,
      encryptionKey: payload.encryptionKey,
      fallbackName: payload.profileName,
      fallbackOwnerName: payload.ownerName,
      fallbackRole: payload.role,
    );
  }

  /// Joins a shared profile discovered via Gmail Invite (1-tap if key is in appProperties).
  Future<ProfileInfo?> joinFromGmailInvite(PendingDriveInvite invite, {String? shareCodeOverride}) async {
    lastError = null;
    String? key = invite.appPropertyKey;
    if ((key == null || key.isEmpty) && shareCodeOverride != null && shareCodeOverride.trim().isNotEmpty) {
      final parsed = SharedInvitePayload.tryParse(shareCodeOverride);
      key = parsed?.encryptionKey ?? shareCodeOverride.trim();
    }
    if (key == null || key.isEmpty) {
      lastError = 'This profile also requires its Share Code / QR security key.';
      return null;
    }
    return _joinWithFileAndKey(
      fileId: invite.fileId,
      encryptionKey: key,
      fallbackName: invite.profileName,
      fallbackOwnerName: invite.ownerName,
      fallbackOwnerEmail: invite.ownerEmail,
      fallbackRole: invite.role,
    );
  }

  Future<ProfileInfo?> _joinWithFileAndKey({
    required String fileId,
    required String encryptionKey,
    required String fallbackName,
    String? fallbackOwnerName,
    String? fallbackOwnerEmail,
    String fallbackRole = 'editor',
  }) async {
    final api = await _getDriveApi();
    final account = await currentUser;
    if (api == null || account == null) return null;

    try {
      // 1. Fetch file metadata & real Drive permissions
      final fileMeta = await api.files.get(
        fileId,
        $fields: 'id, name, modifiedTime, trashed, owners(displayName, emailAddress), capabilities(canEdit), appProperties',
      ) as drive.File;

      if (fileMeta.trashed == true) {
        lastError = 'This shared profile has been removed by its owner.';
        return null;
      }

      // 2. Download & decrypt content
      final rawString = await _downloadFileString(api, fileId);
      final envelope = jsonDecode(rawString) as Map<String, dynamic>;
      final inner = _decryptEnvelope(rawString, encryptionKey);

      final owner = (fileMeta.owners != null && fileMeta.owners!.isNotEmpty) ? fileMeta.owners!.first : null;
      final ownerEmail = envelope['ownerEmail']?.toString() ?? owner?.emailAddress ?? fallbackOwnerEmail ?? '';
      final ownerName = envelope['ownerName']?.toString() ?? owner?.displayName ?? fallbackOwnerName ?? 'Owner';
      final profileName = inner['profileName']?.toString() ?? envelope['profileName']?.toString() ?? fallbackName;

      final isActuallyOwner = ownerEmail.isNotEmpty && ownerEmail.toLowerCase() == account.email.toLowerCase();
      final actualRole = isActuallyOwner
          ? 'owner'
          : (fileMeta.capabilities?.canEdit == true ? 'editor' : 'viewer');

      // 3. Create/attach local shared profile WITHOUT switching yet (prevents default "Cash" wallet race!)
      final newProfile = ProfileInfo(
        id: 'shared_${const Uuid().v4().substring(0, 8)}',
        name: profileName,
        iconCodePoint: 0xe25b, // Icons.family_restroom_rounded
        isShared: true,
        sharedFileId: fileId,
        sharedRole: actualRole,
        ownerEmail: ownerEmail,
        ownerName: ownerName,
        sharedEncryptionKey: encryptionKey,
        lastSharedSyncAt: DateTime.now().toIso8601String(),
        lastRemoteModifiedTime: fileMeta.modifiedTime?.toIso8601String(),
      );

      final savedProfile = await _ref.read(profileManagerProvider.notifier).addOrUpdateSharedProfile(
            newProfile,
            switchToIt: false,
          );

      // 4. Write remote data directly into this profile's local Hive boxes BEFORE activating it
      isApplyingRemoteSync = true;
      try {
        final remoteCollections = _extractCollectionsFromInner(inner);
        final remoteMeta = SharedSyncMetadata.fromJson(
          (inner['meta'] is Map) ? Map<String, dynamic>.from(inner['meta'] as Map) : const {},
        );
        await _writeAllLocalCollections(savedProfile.id, remoteCollections);
        _updateSnapshotsAndBalances(remoteCollections, remoteMeta);
        await remoteMeta.save(savedProfile.id);

        // Now safely switch to the fully populated shared profile and refresh all providers
        await _ref.read(profileManagerProvider.notifier).switchProfile(savedProfile.id);
        _invalidateAllDataProviders();
      } finally {
        isApplyingRemoteSync = false;
      }

      await _addSyncLog('Joined Shared Profile', true, {
        'Profile': [savedProfile.name],
        'Role': [actualRole.toUpperCase()],
        'Owner': [ownerName],
      });

      return savedProfile;
    } catch (e, stack) {
      debugPrint('SharedProfileService._joinWithFileAndKey error: $e\n$stack');
      final msg = e.toString();
      if (msg.contains('404') || msg.contains('403')) {
        lastError = 'Access denied. Ask the owner to invite your Gmail or enable Code/QR joining.';
      } else if (msg.contains('Invalid or corrupted pad block') || msg.contains('FormatException')) {
        lastError = 'Invalid or rotated Share Code. Please ask the owner for a fresh code or QR.';
      } else {
        lastError = 'Could not join shared profile: $e';
      }
      return null;
    }
  }

  /// Ultra-lightweight (~200 byte) check to see if any other family member updated the file.
  Future<bool> hasRemoteChanges(ProfileInfo profile) async {
    if (!profile.isShared || profile.sharedFileId == null) return false;
    final api = await _getDriveApi();
    if (api == null) return false;

    try {
      final meta = await api.files.get(
        profile.sharedFileId!,
        $fields: 'modifiedTime, trashed, capabilities(canEdit)',
      ) as drive.File;
      if (meta.trashed == true) return true;
      final remoteMod = meta.modifiedTime?.toIso8601String();
      if (remoteMod != null && remoteMod != profile.lastRemoteModifiedTime) {
        return true;
      }
      // Also detect live role change (e.g. Owner downgraded Editor -> Viewer)
      if (!profile.isSharedOwner) {
        final newRole = meta.capabilities?.canEdit == true ? 'editor' : 'viewer';
        if (newRole != profile.sharedRole) return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Atomic Pull -> Conflict-Free Smart Merge (UUID + Timestamp + Tombstone + Delta Wallet Balance) -> Push.
  Future<SharedSyncResult> syncSharedProfile(
    ProfileInfo profile, {
    bool pushLocalChanges = true,
    bool forcePush = false,
  }) async {
    if (!profile.isShared || profile.sharedFileId == null || profile.sharedEncryptionKey == null) {
      return const SharedSyncResult(success: false, message: 'Not a shared profile.');
    }
    if (_syncInFlight) {
      return const SharedSyncResult(success: false, message: 'Sync already in progress.');
    }

    final api = await _getDriveApi();
    final account = await currentUser;
    if (api == null || account == null) {
      return SharedSyncResult(success: false, message: lastError ?? 'Google Drive not signed in.');
    }

    _syncInFlight = true;
    try {
      await HiveHelper.openProfileBoxes(profile.id);
      final fileId = profile.sharedFileId!;
      final key = profile.sharedEncryptionKey!;

      // 1. Check file metadata & current permission role
      drive.File fileMeta;
      try {
        fileMeta = await api.files.get(
          fileId,
          $fields: 'id, name, modifiedTime, trashed, capabilities(canEdit), owners(displayName, emailAddress)',
        ) as drive.File;
      } catch (e) {
        final errStr = e.toString();
        if (errStr.contains('404') || errStr.contains('403')) {
          return const SharedSyncResult(
            success: false,
            message: 'Access to this shared profile was revoked by the owner.',
            accessRevoked: true,
          );
        }
        rethrow;
      }

      if (fileMeta.trashed == true) {
        return const SharedSyncResult(
          success: false,
          message: 'This shared profile was deleted by its owner.',
          accessRevoked: true,
        );
      }

      final currentRole = profile.isSharedOwner
          ? 'owner'
          : (fileMeta.capabilities?.canEdit == true ? 'editor' : 'viewer');
      final canPush = pushLocalChanges && currentRole != 'viewer';

      final authorName = (account.displayName?.trim().isNotEmpty == true)
          ? account.displayName!.trim()
          : account.email.split('@').first;
      final authorEmail = account.email;

      // 2. Read local data & detect local diffs against lastSyncedSnapshots
      final localMeta = SharedSyncMetadata.load(profile.id);
      final localCollections = _readAllLocalCollections(profile.id);
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final localHasChanges = _stampLocalChanges(
        localCollections: localCollections,
        meta: localMeta,
        authorName: authorName,
        authorEmail: authorEmail,
        nowMs: nowMs,
      );

      final remoteModTime = fileMeta.modifiedTime?.toIso8601String();
      final remoteChanged = remoteModTime != profile.lastRemoteModifiedTime;

      // Fast exit if neither side changed and not forced
      if (!localHasChanges && !remoteChanged && !forcePush && currentRole == profile.sharedRole) {
        return const SharedSyncResult(
          success: true,
          message: 'Already up to date.',
          remoteUpdatedLocal: false,
          localPushedRemote: false,
        );
      }

      // 3 & 4. Pull, decrypt, and Conflict-Free Smart Merge (with 1 optimistic concurrency retry)
      String? currentRemoteModTime = remoteModTime;
      Map<String, Map<String, Map<String, dynamic>>> mergedCollections = {};
      SharedSyncMetadata mergedMeta = SharedSyncMetadata();
      String? remoteProfileName;
      bool pushed = false;
      String? finalModifiedTime = currentRemoteModTime;

      for (int attempt = 0; attempt < 2; attempt++) {
        final rawRemote = await _downloadFileString(api, fileId);
        final remoteInner = _decryptEnvelope(rawRemote, key);
        final remoteCollections = _extractCollectionsFromInner(remoteInner);
        final remoteMeta = SharedSyncMetadata.fromJson(
          (remoteInner['meta'] is Map) ? Map<String, dynamic>.from(remoteInner['meta'] as Map) : const {},
        );
        remoteProfileName = remoteInner['profileName']?.toString().trim();

        final merged = SharedMergeEngine.merge(
          localCollections: localCollections,
          localMeta: localMeta,
          remoteCollections: remoteCollections,
          remoteMeta: remoteMeta,
          role: currentRole,
          authorName: authorName,
          authorEmail: authorEmail,
          fallbackRemoteAuthor: profile.ownerName ?? 'Member',
          nowMs: nowMs,
        );
        mergedCollections = merged.collections;
        mergedMeta = merged.meta;

        // If we need to push, verify no other device uploaded a newer revision during our merge
        if (canPush && (localHasChanges || forcePush)) {
          if (attempt == 0) {
            final latestCheck = await api.files.get(fileId, $fields: 'modifiedTime') as drive.File;
            final latestMod = latestCheck.modifiedTime?.toIso8601String();
            if (latestMod != null && currentRemoteModTime != null && latestMod != currentRemoteModTime) {
              // Another member pushed right as we merged — re-pull & re-merge cleanly before uploading!
              currentRemoteModTime = latestMod;
              continue;
            }
          }

          final mergedInner = _buildInnerPayload(
            profileName: profile.name,
            ownerName: profile.ownerName ?? authorName,
            ownerEmail: profile.ownerEmail ?? authorEmail,
            collections: mergedCollections,
            meta: mergedMeta,
          );
          final encryptedJson = _encryptEnvelope(
            innerPayload: mergedInner,
            base64Key: key,
            profileName: profile.name,
            ownerEmail: profile.ownerEmail ?? authorEmail,
            ownerName: profile.ownerName ?? authorName,
          );
          final bytes = utf8.encode(encryptedJson);
          final media = drive.Media(Stream.value(bytes), bytes.length);

          final updatedDriveFile = await api.files.update(
            drive.File(),
            fileId,
            uploadMedia: media,
            $fields: 'id, modifiedTime',
          );
          finalModifiedTime = updatedDriveFile.modifiedTime?.toIso8601String() ?? currentRemoteModTime;
          pushed = true;
        }
        break;
      }

      // 5. Apply merged data to local Hive boxes
      isApplyingRemoteSync = true;
      try {
        await _writeAllLocalCollections(profile.id, mergedCollections);
      } finally {
        isApplyingRemoteSync = false;
      }

      // 7. Save updated local snapshots & balances + profile timestamps
      _updateSnapshotsAndBalances(mergedCollections, mergedMeta);
      await mergedMeta.save(profile.id);

      final updatedProfile = profile.copyWith(
        name: (!profile.isSharedOwner && remoteProfileName != null && remoteProfileName.isNotEmpty)
            ? remoteProfileName
            : profile.name,
        sharedRole: currentRole,
        lastSharedSyncAt: DateTime.now().toIso8601String(),
        lastRemoteModifiedTime: finalModifiedTime,
      );
      await _ref.read(profileManagerProvider.notifier).updateProfile(updatedProfile);

      if (remoteChanged || pushed) {
        _invalidateAllDataProviders();
      }

      return SharedSyncResult(
        success: true,
        message: pushed ? 'Synced & uploaded changes' : (remoteChanged ? 'Updated from shared profile' : 'Up to date'),
        remoteUpdatedLocal: remoteChanged,
        localPushedRemote: pushed,
      );
    } catch (e, stack) {
      debugPrint('SharedProfileService.syncSharedProfile error: $e\n$stack');
      lastError = 'Sync failed: $e';
      return SharedSyncResult(success: false, message: 'Sync error: $e');
    } finally {
      _syncInFlight = false;
    }
  }

  Future<String> _downloadFileString(drive.DriveApi api, String fileId) async {
    final media = await api.files.get(
      fileId,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;
    final chunks = <int>[];
    await for (final chunk in media.stream) {
      chunks.addAll(chunk);
    }
    return utf8.decode(chunks);
  }

  // ---------------------------------------------------------------------------
  // Collection Serialization, Change Detection & Hive Persistence (All 9 Boxes)
  // ---------------------------------------------------------------------------

  static const List<String> _allCollectionKeys = SharedMergeEngine.allCollectionKeys;

  Map<String, Map<String, Map<String, dynamic>>> _readAllLocalCollections(String pId) {
    final result = <String, Map<String, Map<String, dynamic>>>{
      for (final k in _allCollectionKeys) k: {},
    };

    for (final tx in Hive.box<Transaction>(HiveHelper.getBoxName('transactions', pId)).values) {
      result['transactions']![tx.id] = tx.toMap();
    }
    for (final raw in Hive.box(HiveHelper.getBoxName('accounts', pId)).values) {
      final acc = Account.fromMap(raw as Map);
      result['accounts']![acc.id] = acc.toMap();
    }
    for (final b in Hive.box<BudgetModel>(HiveHelper.getBoxName('budgets', pId)).values) {
      result['budgets']![b.id] = b.toJson();
    }
    for (final raw in Hive.box(HiveHelper.getBoxName('loans', pId)).values) {
      final loan = Loan.fromMap(Map<String, dynamic>.from(raw as Map));
      result['loans']![loan.id] = loan.toMap();
    }
    for (final s in Hive.box<SavingsGoal>(HiveHelper.getBoxName('savings_goals', pId)).values) {
      result['savings']![s.id] = s.toMap();
    }
    for (final sub in Hive.box<Subscription>(HiveHelper.getBoxName('subscriptions', pId)).values) {
      result['subscriptions']![sub.id] = sub.toMap();
    }
    for (final n in Hive.box<NoteModel>(HiveHelper.getBoxName('notes', pId)).values) {
      result['notes']![n.id] = n.toJson();
    }
    for (final c in Hive.box<CategoryModel>(HiveHelper.getBoxName('categories', pId)).values) {
      result['categories']![c.id] = c.toJson();
    }

    final splitBox = Hive.box(HiveHelper.getBoxName('split_bill_data', pId));
    final members = (splitBox.get('members', defaultValue: []) as List);
    for (final m in members) {
      final map = Map<String, dynamic>.from(m as Map);
      final id = (map['id']?.toString().isNotEmpty == true) ? map['id'].toString() : (map['name']?.toString() ?? const Uuid().v4());
      map['id'] = id;
      result['splitMembers']![id] = map;
    }
    final expenses = (splitBox.get('expenses', defaultValue: []) as List);
    for (final e in expenses) {
      final map = Map<String, dynamic>.from(e as Map);
      final id = (map['id']?.toString().isNotEmpty == true) ? map['id'].toString() : const Uuid().v4();
      map['id'] = id;
      result['splitExpenses']![id] = map;
    }

    return result;
  }

  /// Compares current local Hive items against `lastSyncedSnapshots` with Mass-Delete Safeguard.
  bool _stampLocalChanges({
    required Map<String, Map<String, Map<String, dynamic>>> localCollections,
    required SharedSyncMetadata meta,
    required String authorName,
    required String authorEmail,
    required int nowMs,
  }) =>
      SharedMergeEngine.stampLocalChanges(
        localCollections: localCollections,
        meta: meta,
        authorName: authorName,
        authorEmail: authorEmail,
        nowMs: nowMs,
      );

  void _updateSnapshotsAndBalances(
    Map<String, Map<String, Map<String, dynamic>>> collections,
    SharedSyncMetadata meta,
  ) =>
      SharedMergeEngine.updateSnapshotsAndBalances(collections, meta);

  Map<String, dynamic> _buildInnerPayload({
    required String profileName,
    required String ownerName,
    required String ownerEmail,
    required Map<String, Map<String, Map<String, dynamic>>> collections,
    required SharedSyncMetadata meta,
  }) {
    return {
      'schemaVersion': 1,
      'profileName': profileName,
      'ownerName': ownerName,
      'ownerEmail': ownerEmail,
      'collections': {
        for (final col in _allCollectionKeys) col: (collections[col] ?? {}).values.toList(),
      },
      'meta': {
        'itemMeta': meta.itemMeta,
        'deletedIds': meta.deletedIds,
      },
    };
  }

  Map<String, Map<String, Map<String, dynamic>>> _extractCollectionsFromInner(Map<String, dynamic> inner) {
    final result = <String, Map<String, Map<String, dynamic>>>{
      for (final k in _allCollectionKeys) k: {},
    };
    final rawCols = inner['collections'];
    if (rawCols is Map) {
      for (final col in _allCollectionKeys) {
        final list = rawCols[col];
        if (list is List) {
          for (final entry in list) {
            if (entry is Map) {
              final map = Map<String, dynamic>.from(entry);
              final id = map['id']?.toString();
              if (id != null && id.isNotEmpty) {
                result[col]![id] = map;
              }
            }
          }
        }
      }
    }
    return result;
  }

  Future<void> _writeAllLocalCollections(
    String pId,
    Map<String, Map<String, Map<String, dynamic>>> cols,
  ) async {
    await HiveHelper.openProfileBoxes(pId);

    // 1. Transactions
    final txBox = Hive.box<Transaction>(HiveHelper.getBoxName('transactions', pId));
    final txMap = <String, Transaction>{};
    cols['transactions']?.forEach((id, m) {
      try {
        final tx = Transaction.fromMap(m);
        txMap[tx.id] = tx;
      } catch (_) {}
    });
    await txBox.clear();
    await txBox.putAll(txMap);

    // 2. Accounts / Wallets
    final accBox = Hive.box(HiveHelper.getBoxName('accounts', pId));
    final accMap = <String, Map<String, dynamic>>{};
    cols['accounts']?.forEach((id, m) {
      try {
        final acc = Account.fromMap(m);
        accMap[acc.id] = acc.toMap();
      } catch (_) {}
    });
    await accBox.clear();
    await accBox.putAll(accMap);

    // 3. Budgets
    final budBox = Hive.box<BudgetModel>(HiveHelper.getBoxName('budgets', pId));
    final budMap = <String, BudgetModel>{};
    cols['budgets']?.forEach((id, m) {
      try {
        final b = BudgetModel.fromJson(m);
        budMap[b.id] = b;
      } catch (_) {}
    });
    await budBox.clear();
    await budBox.putAll(budMap);

    // 4. Loans
    final loanBox = Hive.box(HiveHelper.getBoxName('loans', pId));
    final loanMap = <String, Map<String, dynamic>>{};
    cols['loans']?.forEach((id, m) {
      try {
        final l = Loan.fromMap(m);
        loanMap[l.id] = l.toMap();
      } catch (_) {}
    });
    await loanBox.clear();
    await loanBox.putAll(loanMap);

    // 5. Savings Goals
    final savBox = Hive.box<SavingsGoal>(HiveHelper.getBoxName('savings_goals', pId));
    final savMap = <String, SavingsGoal>{};
    cols['savings']?.forEach((id, m) {
      try {
        final s = SavingsGoal(
          id: m['id']?.toString(),
          title: m['title']?.toString() ?? 'Goal',
          targetAmount: (m['targetAmount'] as num?)?.toDouble() ?? 0.0,
          currentAmount: (m['currentAmount'] as num?)?.toDouble() ?? 0.0,
          categoryIcon: m['categoryIcon']?.toString() ?? 'savings',
          colorHex: (m['colorHex'] as num?)?.toInt() ?? 0xFF2196F3,
          deadline: m['deadline'] != null ? DateTime.tryParse(m['deadline'].toString()) : null,
          createdAt: m['createdAt'] != null ? DateTime.tryParse(m['createdAt'].toString()) : null,
        );
        savMap[s.id] = s;
      } catch (_) {}
    });
    await savBox.clear();
    await savBox.putAll(savMap);

    // 6. Subscriptions
    final subBox = Hive.box<Subscription>(HiveHelper.getBoxName('subscriptions', pId));
    final subMap = <String, Subscription>{};
    cols['subscriptions']?.forEach((id, m) {
      try {
        final sub = Subscription.fromMap(m);
        subMap[sub.id] = sub;
      } catch (_) {}
    });
    await subBox.clear();
    await subBox.putAll(subMap);

    // 7. Notes
    final noteBox = Hive.box<NoteModel>(HiveHelper.getBoxName('notes', pId));
    final noteMap = <String, NoteModel>{};
    cols['notes']?.forEach((id, m) {
      try {
        final n = NoteModel(
          id: m['id']?.toString(),
          title: m['title']?.toString() ?? '',
          content: m['content']?.toString() ?? '',
          dateCreated: m['dateCreated'] != null ? DateTime.tryParse(m['dateCreated'].toString()) : null,
          dateModified: m['dateModified'] != null ? DateTime.tryParse(m['dateModified'].toString()) : null,
          colorHex: m['colorHex']?.toString() ?? '#FFFFFF',
          isPinned: m['isPinned'] == true,
          fontFamily: m['fontFamily']?.toString(),
        );
        noteMap[n.id] = n;
      } catch (_) {}
    });
    await noteBox.clear();
    await noteBox.putAll(noteMap);

    // 8. Categories
    final catBox = Hive.box<CategoryModel>(HiveHelper.getBoxName('categories', pId));
    final catMap = <String, CategoryModel>{};
    cols['categories']?.forEach((id, m) {
      try {
        final c = CategoryModel.fromJson(m);
        catMap[c.id] = c;
      } catch (_) {}
    });
    if (catMap.isNotEmpty) {
      await catBox.clear();
      await catBox.putAll(catMap);
    }

    // 9. Split Bill
    final splitBox = Hive.box(HiveHelper.getBoxName('split_bill_data', pId));
    await splitBox.put('members', (cols['splitMembers'] ?? {}).values.toList());
    await splitBox.put('expenses', (cols['splitExpenses'] ?? {}).values.toList());
  }

  void _invalidateAllDataProviders() {
    _ref.invalidate(transactionsProvider);
    _ref.invalidate(analyticsTransactionsProvider);
    _ref.invalidate(savingsGoalsProvider);
    _ref.invalidate(budgetsProvider);
    _ref.invalidate(subscriptionsProvider);
    _ref.invalidate(notesProvider);
    _ref.invalidate(loansProvider);
    _ref.invalidate(accountsProvider);
    _ref.invalidate(categoriesProvider);
    _ref.invalidate(splitBillProvider);
  }

  Future<void> _addSyncLog(String operation, bool success, Map<String, List<String>> details) async {
    try {
      await _ref.read(syncLogsProvider.notifier).addLog(
        SyncLogModel(
          timestamp: DateTime.now(),
          operationType: operation,
          isSuccess: success,
          details: details,
        ),
      );
    } catch (_) {}
  }
}
