import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart' as fs;
import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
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
import 'app_logger.dart';
import 'google_drive_service.dart';
import 'hive_helper.dart';
import 'shared_merge_engine.dart';
import 'shared_sync_metadata.dart';

final sharedProfileServiceProvider = Provider<SharedProfileService>((ref) {
  return SharedProfileService(ref);
});

/// Represents a member (joined or invited) with access to a shared family profile.
class SharedMemberInfo {
  final String permissionId; // Firebase UID for joined members, or 'invite:<email>' for pending Gmail invites
  final String email;
  final String displayName;
  final String? photoUrl;
  final String role; // 'owner', 'editor', 'viewer'
  final String type; // 'member' or 'pending_invite'

  const SharedMemberInfo({
    required this.permissionId,
    required this.email,
    required this.displayName,
    this.photoUrl,
    required this.role,
    required this.type,
  });
}

/// Represents a shared profile discovered via instant in-app Gmail Invites (`profile_invites`).
class PendingDriveInvite {
  final String fileId; // Firestore shareId
  final String profileName;
  final String ownerName;
  final String ownerEmail;
  final String role; // 'editor' or 'viewer'
  final String? modifiedTime;
  final String? appPropertyKey; // AES-256 key delivered securely to the invited Gmail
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
      final trimmed = raw.trim();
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

/// Hybrid Single-Document Cloud Firestore Family Share Engine.
/// - Personal profiles stay 100% on user's 15 GB Google Drive (0 Firestore reads/writes).
/// - Shared profiles pack all 10 collections with GZip (~80% compression) + AES-256-CBC into ONE doc:
///   1 sync = 1 Read, 1 save = 1 Write, idle real-time listening = 0 Reads!
class SharedProfileService {
  static const String _profilesCollection = 'shared_profiles';
  static const String _invitesCollection = 'profile_invites';

  final Ref _ref;
  bool isApplyingRemoteSync = false;
  bool _syncInFlight = false;
  String? lastError;

  SharedProfileService(this._ref);

  bool get _isFirebaseReady => Firebase.apps.isNotEmpty;

  fs.FirebaseFirestore get _firestore => fs.FirebaseFirestore.instance;
  fb_auth.FirebaseAuth get _auth => fb_auth.FirebaseAuth.instance;

  Future<GoogleSignInAccount?> get currentUser async {
    final googleAccount = await _ref.read(googleDriveServiceProvider).currentUser;
    if (googleAccount != null && _isFirebaseReady && _auth.currentUser == null) {
      await _bridgeGoogleToFirebase(googleAccount);
    }
    return googleAccount;
  }

  /// Single Google Sign-In that authenticates BOTH Google Drive (personal backup) & Firebase Auth (Family Share).
  Future<GoogleSignInAccount?> signIn() async {
    lastError = null;
    final googleAccount = await _ref.read(googleDriveServiceProvider).signIn();
    if (googleAccount == null) {
      lastError = _ref.read(googleDriveServiceProvider).lastError ?? 'Sign-in cancelled.';
      return null;
    }
    final fbUser = await _bridgeGoogleToFirebase(googleAccount);
    if (fbUser == null) {
      return null;
    }
    return googleAccount;
  }

  Future<fb_auth.User?> _bridgeGoogleToFirebase(GoogleSignInAccount googleAccount) async {
    if (!_isFirebaseReady) {
      lastError = 'Firebase is not initialized on this device.';
      return null;
    }
    try {
      final existing = _auth.currentUser;
      if (existing != null &&
          existing.email != null &&
          existing.email!.toLowerCase() == googleAccount.email.toLowerCase()) {
        return existing;
      }
      final googleAuth = await googleAccount.authentication;
      if (googleAuth.idToken == null && googleAuth.accessToken == null) {
        lastError = 'Google authentication token missing. Please sign in again.';
        return null;
      }
      final credential = fb_auth.GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      final userCred = await _auth.signInWithCredential(credential);
      try {
        await userCred.user?.getIdToken(true);
      } catch (_) {}
      return userCred.user;
    } catch (e, stack) {
      debugPrint('SharedProfileService._bridgeGoogleToFirebase error: $e\n$stack');
      AppLogger.logCrash(e, stack, context: 'SharedProfileService._bridgeGoogleToFirebase');
      lastError = 'Firebase sign-in failed: $e';
      return null;
    }
  }

  Future<fb_auth.User?> _ensureAuthenticatedUser() async {
    if (!_isFirebaseReady) {
      lastError = 'Firebase is not initialized.';
      return null;
    }
    final current = _auth.currentUser;
    if (current != null && current.email != null && current.email!.isNotEmpty) {
      return current;
    }
    final googleAccount = await _ref.read(googleDriveServiceProvider).currentUser;
    if (googleAccount == null) {
      lastError = 'Please sign in with Google first.';
      return null;
    }
    return _bridgeGoogleToFirebase(googleAccount);
  }

  String generateEncryptionKey() => SharedMergeEngine.generateEncryptionKey();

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

  /// Real-time Firestore snapshot stream for a shared profile (0 Reads while idle!).
  Stream<fs.DocumentSnapshot<Map<String, dynamic>>>? watchRemoteDocument(ProfileInfo profile) {
    if (!_isFirebaseReady || !profile.isShared || profile.sharedFileId == null) return null;
    if (_auth.currentUser == null) return null;
    return _firestore.collection(_profilesCollection).doc(profile.sharedFileId).snapshots();
  }

  /// Enables Family Share for a local profile by creating ONE GZip + AES-256 encrypted doc in Firestore.
  Future<ProfileInfo?> enableSharing(
    ProfileInfo profile, {
    bool allowCodeJoin = true,
    String codeJoinRole = 'editor',
    bool forceNewShareId = false,
  }) async {
    lastError = null;
    final user = await _ensureAuthenticatedUser();
    if (user == null) return null;

    try {
      await HiveHelper.openProfileBoxes(profile.id);

      final shareId = (!forceNewShareId && profile.sharedFileId != null && profile.sharedFileId!.isNotEmpty)
          ? profile.sharedFileId!
          : const Uuid().v4().replaceAll('-', '');
      final encryptionKey = profile.sharedEncryptionKey ?? generateEncryptionKey();
      final joinTokenHash = SharedMergeEngine.computeJoinTokenHash(encryptionKey);

      final ownerEmail = (user.email ?? '').trim().toLowerCase();
      final ownerName = (user.displayName?.trim().isNotEmpty == true)
          ? user.displayName!.trim()
          : ownerEmail.split('@').first;

      final meta = SharedSyncMetadata.load(profile.id);
      final localCollections = _readAllLocalCollections(profile.id);
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      SharedMergeEngine.stampLocalChanges(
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
      final packed = SharedMergeEngine.encryptCompressedPayload(
        innerPayload: innerPayload,
        base64Key: encryptionKey,
      );

      final docRef = _firestore.collection(_profilesCollection).doc(shareId);
      await docRef.set({
        'ownerUid': user.uid,
        'ownerEmail': ownerEmail,
        'ownerName': ownerName,
        'profileName': profile.name,
        'allowCodeJoin': allowCodeJoin,
        'codeJoinRole': codeJoinRole == 'viewer' ? 'viewer' : 'editor',
        'joinTokenHash': joinTokenHash,
        'memberUids': [user.uid],
        'memberRoles': {user.uid: 'owner'},
        'memberProfiles': {
          user.uid: {
            'email': ownerEmail,
            'name': ownerName,
            'photoUrl': user.photoURL,
            'joinedAt': nowMs,
          },
        },
        'invitedEmails': <String, String>{},
        'encryptedPayload': packed.encryptedPayload,
        'iv': packed.iv,
        'compression': packed.compression,
        'schemaVersion': 1,
        'revision': 1,
        'updatedAt': nowMs,
        'updatedByName': ownerName,
        'updatedByUid': user.uid,
      });

      SharedMergeEngine.updateSnapshotsAndBalances(localCollections, meta);
      await meta.save(profile.id);

      final updatedProfile = profile.copyWith(
        isShared: true,
        sharedFileId: shareId,
        sharedRole: 'owner',
        ownerEmail: ownerEmail,
        ownerName: ownerName,
        sharedEncryptionKey: encryptionKey,
        lastSharedSyncAt: DateTime.now().toIso8601String(),
        lastRemoteModifiedTime: '1', // Stores last synced Firestore revision number
        allowCodeJoin: allowCodeJoin,
      );

      await _ref.read(profileManagerProvider.notifier).updateProfile(updatedProfile);
      await _addSyncLog('Family Share Enabled', true, {
        'Profile': [updatedProfile.name],
        'Backend': ['Firestore Single-Doc (GZip + AES-256)'],
      });
      return updatedProfile;
    } catch (e, stack) {
      debugPrint('SharedProfileService.enableSharing error: $e\n$stack');
      AppLogger.logCrash(e, stack, context: 'SharedProfileService.enableSharing');
      lastError = _friendlyError(e, fallback: 'Could not enable sharing', isOwnerAction: true);
      return null;
    }
  }

  /// Ensures an owner's shared profile actually exists in Firestore (auto-migrates legacy Drive share IDs cleanly).
  Future<ProfileInfo?> _ensureOwnerFirestoreDocExists(ProfileInfo profile) async {
    if (!profile.isSharedOwner || profile.sharedFileId == null) return profile;
    try {
      final doc = await _firestore.collection(_profilesCollection).doc(profile.sharedFileId).get();
      if (doc.exists && doc.data() != null) return profile;
      AppLogger.logInfo('SharedProfileService: Legacy/missing Firestore doc for "${profile.name}", auto-migrating...');
      return await enableSharing(
        profile,
        allowCodeJoin: profile.allowCodeJoin,
        forceNewShareId: true,
      );
    } catch (e, stack) {
      AppLogger.logCrash(e, stack, context: 'SharedProfileService._ensureOwnerFirestoreDocExists');
      return profile;
    }
  }

  /// Toggles Code / QR joining and updates default join role (`editor` or `viewer`).
  Future<ProfileInfo?> setCodeJoinEnabled(
    ProfileInfo profile, {
    required bool enabled,
    String role = 'editor',
  }) async {
    lastError = null;
    if (!profile.isSharedOwner || profile.sharedFileId == null) return null;
    final user = await _ensureAuthenticatedUser();
    if (user == null) return null;

    try {
      final activeProfile = await _ensureOwnerFirestoreDocExists(profile) ?? profile;
      await _firestore.collection(_profilesCollection).doc(activeProfile.sharedFileId).update({
        'allowCodeJoin': enabled,
        'codeJoinRole': role == 'viewer' ? 'viewer' : 'editor',
      });
      final updated = activeProfile.copyWith(allowCodeJoin: enabled);
      await _ref.read(profileManagerProvider.notifier).updateProfile(updated);
      return updated;
    } catch (e, stack) {
      AppLogger.logCrash(e, stack, context: 'SharedProfileService.setCodeJoinEnabled');
      lastError = _friendlyError(e, fallback: 'Could not update Code/QR setting', isOwnerAction: true);
      return null;
    }
  }

  /// Sends an INSTANT in-app Gmail invite (appears inside the recipient's Hishabio in 0.5 seconds!).
  Future<bool> inviteByGmail(
    ProfileInfo profile,
    String email, {
    String role = 'editor',
  }) async {
    lastError = null;
    if (!profile.isSharedOwner || profile.sharedFileId == null || profile.sharedEncryptionKey == null) {
      lastError = 'Only the profile owner can invite members.';
      return false;
    }
    final trimmedEmail = email.trim().toLowerCase();
    if (trimmedEmail.isEmpty || !trimmedEmail.contains('@')) {
      lastError = 'Please enter a valid Gmail address.';
      return false;
    }

    final user = await _ensureAuthenticatedUser();
    if (user == null) return false;
    if ((user.email ?? '').toLowerCase() == trimmedEmail) {
      lastError = 'You are already the owner of this profile.';
      return false;
    }

    try {
      final activeProfile = await _ensureOwnerFirestoreDocExists(profile);
      if (activeProfile == null || activeProfile.sharedFileId == null || activeProfile.sharedEncryptionKey == null) {
        return false;
      }
      final shareId = activeProfile.sharedFileId!;
      final normalizedRole = role == 'viewer' ? 'viewer' : 'editor';
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final ownerEmail = (user.email ?? '').toLowerCase();
      final ownerName = activeProfile.ownerName ?? user.displayName ?? ownerEmail.split('@').first;

      // 1. Add email to shared_profiles/{shareId}.invitedEmails using FieldPath (safe for dots in email!)
      await _firestore.collection(_profilesCollection).doc(shareId).update({
        fs.FieldPath(['invitedEmails', trimmedEmail]): normalizedRole,
      });

      // 2. Write instant in-app invite document readable ONLY by owner and targetEmail
      final inviteId = '${shareId}_${trimmedEmail.replaceAll(RegExp(r'[^a-z0-9]'), '_')}';
      await _firestore.collection(_invitesCollection).doc(inviteId).set({
        'shareId': shareId,
        'targetEmail': trimmedEmail,
        'ownerUid': user.uid,
        'ownerEmail': ownerEmail,
        'ownerName': ownerName,
        'profileName': activeProfile.name,
        'role': normalizedRole,
        'encryptionKey': activeProfile.sharedEncryptionKey,
        'status': 'pending',
        'createdAt': nowMs,
      });

      return true;
    } catch (e, stack) {
      debugPrint('SharedProfileService.inviteByGmail error: $e\n$stack');
      AppLogger.logCrash(e, stack, context: 'SharedProfileService.inviteByGmail');
      lastError = _friendlyError(e, fallback: 'Could not send Gmail invite', isOwnerAction: true);
      return false;
    }
  }

  /// Lists all joined members + pending Gmail invites for a shared profile.
  Future<List<SharedMemberInfo>> listMembers(ProfileInfo profile) async {
    lastError = null;
    if (!profile.isShared || profile.sharedFileId == null) return const [];
    final user = await _ensureAuthenticatedUser();
    if (user == null) return const [];

    try {
      var targetProfile = profile;
      var doc = await _firestore.collection(_profilesCollection).doc(targetProfile.sharedFileId).get();
      if ((!doc.exists || doc.data() == null) && targetProfile.isSharedOwner) {
        final migrated = await enableSharing(
          targetProfile,
          allowCodeJoin: targetProfile.allowCodeJoin,
          forceNewShareId: true,
        );
        if (migrated == null || migrated.sharedFileId == null) return const [];
        targetProfile = migrated;
        doc = await _firestore.collection(_profilesCollection).doc(targetProfile.sharedFileId).get();
      }
      if (!doc.exists || doc.data() == null) return const [];
      final data = doc.data()!;

      final memberRoles = Map<String, dynamic>.from(data['memberRoles'] as Map? ?? {});
      final memberProfiles = Map<String, dynamic>.from(data['memberProfiles'] as Map? ?? {});
      final invitedEmails = Map<String, dynamic>.from(data['invitedEmails'] as Map? ?? {});

      final joinedEmails = <String>{};
      final list = <SharedMemberInfo>[];

      memberRoles.forEach((uid, roleVal) {
        final pInfo = memberProfiles[uid] is Map ? Map<String, dynamic>.from(memberProfiles[uid] as Map) : {};
        final email = pInfo['email']?.toString().toLowerCase() ?? '';
        if (email.isNotEmpty) joinedEmails.add(email);
        final name = pInfo['name']?.toString().trim();
        list.add(
          SharedMemberInfo(
            permissionId: uid,
            email: email,
            displayName: (name != null && name.isNotEmpty) ? name : (email.isNotEmpty ? email.split('@').first : 'Member'),
            photoUrl: pInfo['photoUrl']?.toString(),
            role: roleVal.toString(),
            type: 'member',
          ),
        );
      });

      // Also show pending Gmail invites that haven't joined yet
      invitedEmails.forEach((email, roleVal) {
        final lower = email.toLowerCase();
        if (!joinedEmails.contains(lower)) {
          list.add(
            SharedMemberInfo(
              permissionId: 'invite:$lower',
              email: lower,
              displayName: '${lower.split('@').first} (Invited)',
              role: roleVal.toString(),
              type: 'pending_invite',
            ),
          );
        }
      });

      list.sort((a, b) {
        const order = {'owner': 0, 'editor': 1, 'viewer': 2};
        return (order[a.role] ?? 3).compareTo(order[b.role] ?? 3);
      });
      return list;
    } catch (e) {
      debugPrint('SharedProfileService.listMembers error: $e');
      lastError = _friendlyError(e, fallback: 'Could not load members');
      return const [];
    }
  }

  /// Updates a member's (or pending invitee's) role between `editor` and `viewer`.
  Future<bool> updateMemberRole(ProfileInfo profile, String permissionId, String newRole) async {
    lastError = null;
    if (!profile.isSharedOwner || profile.sharedFileId == null) return false;
    final user = await _ensureAuthenticatedUser();
    if (user == null) return false;

    try {
      final shareId = profile.sharedFileId!;
      final normalizedRole = newRole == 'viewer' ? 'viewer' : 'editor';

      if (permissionId.startsWith('invite:')) {
        final email = permissionId.substring('invite:'.length);
        await _firestore.collection(_profilesCollection).doc(shareId).update({
          fs.FieldPath(['invitedEmails', email]): normalizedRole,
        });
        final inviteId = '${shareId}_${email.replaceAll(RegExp(r'[^a-z0-9]'), '_')}';
        await _firestore.collection(_invitesCollection).doc(inviteId).update({'role': normalizedRole});
      } else {
        await _firestore.collection(_profilesCollection).doc(shareId).update({
          fs.FieldPath(['memberRoles', permissionId]): normalizedRole,
        });
      }
      return true;
    } catch (e) {
      lastError = _friendlyError(e, fallback: 'Could not update role');
      return false;
    }
  }

  /// Removes a member (or cancels a pending Gmail invite) immediately.
  Future<bool> removeMember(ProfileInfo profile, String permissionId) async {
    lastError = null;
    if (!profile.isSharedOwner || profile.sharedFileId == null) return false;
    final user = await _ensureAuthenticatedUser();
    if (user == null) return false;

    try {
      final shareId = profile.sharedFileId!;
      final docRef = _firestore.collection(_profilesCollection).doc(shareId);

      if (permissionId.startsWith('invite:')) {
        final email = permissionId.substring('invite:'.length);
        await docRef.update({
          fs.FieldPath(['invitedEmails', email]): fs.FieldValue.delete(),
        });
        final inviteId = '${shareId}_${email.replaceAll(RegExp(r'[^a-z0-9]'), '_')}';
        await _firestore.collection(_invitesCollection).doc(inviteId).delete().catchError((_) {});
      } else {
        final doc = await docRef.get();
        final data = doc.data();
        final memberProfiles = Map<String, dynamic>.from(data?['memberProfiles'] as Map? ?? {});
        final memberEmail = (memberProfiles[permissionId] is Map)
            ? (memberProfiles[permissionId] as Map)['email']?.toString().toLowerCase()
            : null;

        final updates = <Object, Object?>{
          'memberUids': fs.FieldValue.arrayRemove([permissionId]),
          fs.FieldPath(['memberRoles', permissionId]): fs.FieldValue.delete(),
          fs.FieldPath(['memberProfiles', permissionId]): fs.FieldValue.delete(),
        };
        if (memberEmail != null && memberEmail.isNotEmpty) {
          updates[fs.FieldPath(['invitedEmails', memberEmail])] = fs.FieldValue.delete();
        }
        await docRef.update(updates);

        if (memberEmail != null && memberEmail.isNotEmpty) {
          final inviteId = '${shareId}_${memberEmail.replaceAll(RegExp(r'[^a-z0-9]'), '_')}';
          await _firestore.collection(_invitesCollection).doc(inviteId).delete().catchError((_) {});
        }
      }
      return true;
    } catch (e) {
      lastError = _friendlyError(e, fallback: 'Could not remove member');
      return false;
    }
  }

  /// Rotates the AES-256 key and `joinTokenHash`, invalidating all old Share Codes & QR Codes immediately.
  /// Atomically re-encrypts the payload with the new key BEFORE updating local profile state so keys never desync!
  Future<ProfileInfo?> rotateShareKey(ProfileInfo profile) async {
    lastError = null;
    if (!profile.isSharedOwner || profile.sharedFileId == null) {
      lastError = 'Only the profile owner can rotate the security key.';
      return null;
    }
    final user = await _ensureAuthenticatedUser();
    if (user == null) return null;

    try {
      final activeProfile = await _ensureOwnerFirestoreDocExists(profile);
      if (activeProfile == null || activeProfile.sharedFileId == null) return null;

      await HiveHelper.openProfileBoxes(activeProfile.id);
      final shareId = activeProfile.sharedFileId!;
      final oldKey = activeProfile.sharedEncryptionKey;
      final newKey = generateEncryptionKey();
      final newHash = SharedMergeEngine.computeJoinTokenHash(newKey);

      final authorEmail = (user.email ?? '').trim().toLowerCase();
      final authorName = (user.displayName?.trim().isNotEmpty == true)
          ? user.displayName!.trim()
          : authorEmail.split('@').first;
      final nowMs = DateTime.now().millisecondsSinceEpoch;

      final localMeta = SharedSyncMetadata.load(activeProfile.id);
      final localCollections = _readAllLocalCollections(activeProfile.id);
      SharedMergeEngine.stampLocalChanges(
        localCollections: localCollections,
        meta: localMeta,
        authorName: authorName,
        authorEmail: authorEmail,
        nowMs: nowMs,
      );

      final docRef = _firestore.collection(_profilesCollection).doc(shareId);
      final doc = await docRef.get();
      if (!doc.exists || doc.data() == null) {
        lastError = 'Shared profile document not found in cloud.';
        return null;
      }

      final data = doc.data()!;
      final remoteRev = (data['revision'] as num?)?.toInt() ?? 1;
      Map<String, Map<String, Map<String, dynamic>>> mergedCollections = localCollections;
      SharedSyncMetadata mergedMeta = localMeta;

      // Best-effort merge with remote using OLD key; if old key was already desynced, Owner's local data heals it!
      if (oldKey != null && oldKey.isNotEmpty) {
        try {
          final remoteInner = SharedMergeEngine.decryptCompressedPayload(
            encryptedPayload: data['encryptedPayload']?.toString() ?? '',
            ivBase64: data['iv']?.toString() ?? '',
            base64Key: oldKey,
            compression: data['compression']?.toString() ?? 'gzip',
          );
          final remoteCollections = _extractCollectionsFromInner(remoteInner);
          final remoteMeta = SharedSyncMetadata.fromJson(
            (remoteInner['meta'] is Map) ? Map<String, dynamic>.from(remoteInner['meta'] as Map) : const {},
          );
          final merged = SharedMergeEngine.merge(
            localCollections: localCollections,
            localMeta: localMeta,
            remoteCollections: remoteCollections,
            remoteMeta: remoteMeta,
            role: 'owner',
            authorName: authorName,
            authorEmail: authorEmail,
            fallbackRemoteAuthor: data['updatedByName']?.toString() ?? authorName,
            nowMs: nowMs,
          );
          mergedCollections = merged.collections;
          mergedMeta = merged.meta;
        } catch (decryptErr) {
          AppLogger.logWarning('rotateShareKey: Old remote payload could not be decrypted; healing with owner local data ($decryptErr)');
        }
      }

      final innerPayload = _buildInnerPayload(
        profileName: activeProfile.name,
        ownerName: activeProfile.ownerName ?? authorName,
        ownerEmail: activeProfile.ownerEmail ?? authorEmail,
        collections: mergedCollections,
        meta: mergedMeta,
      );
      final packed = SharedMergeEngine.encryptCompressedPayload(
        innerPayload: innerPayload,
        base64Key: newKey,
      );

      final nextRev = remoteRev + 1;
      await docRef.update({
        'joinTokenHash': newHash,
        'encryptedPayload': packed.encryptedPayload,
        'iv': packed.iv,
        'compression': packed.compression,
        'revision': nextRev,
        'updatedAt': nowMs,
        'updatedByName': authorName,
        'updatedByUid': user.uid,
        'profileName': activeProfile.name,
      });

      // Update all pending/existing invites for this shareId with the new key
      try {
        final pending = await _firestore
            .collection(_invitesCollection)
            .where('shareId', isEqualTo: shareId)
            .where('ownerUid', isEqualTo: user.uid)
            .get();
        for (final d in pending.docs) {
          await d.reference.update({'encryptionKey': newKey, 'status': 'pending'});
        }
      } catch (invErr) {
        AppLogger.logWarning('rotateShareKey: Could not update some pending invites: $invErr');
      }

      // Persist locally ONLY AFTER Firestore update succeeds!
      isApplyingRemoteSync = true;
      try {
        await _writeAllLocalCollections(activeProfile.id, mergedCollections);
      } finally {
        isApplyingRemoteSync = false;
      }
      SharedMergeEngine.updateSnapshotsAndBalances(mergedCollections, mergedMeta);
      await mergedMeta.save(activeProfile.id);

      final updated = activeProfile.copyWith(
        sharedEncryptionKey: newKey,
        lastSharedSyncAt: DateTime.now().toIso8601String(),
        lastRemoteModifiedTime: nextRev.toString(),
      );
      await _ref.read(profileManagerProvider.notifier).updateProfile(updated);
      _invalidateAllDataProviders();
      return updated;
    } catch (e, stack) {
      debugPrint('SharedProfileService.rotateShareKey error: $e\n$stack');
      AppLogger.logCrash(e, stack, context: 'SharedProfileService.rotateShareKey');
      lastError = _friendlyError(e, fallback: 'Could not rotate security key', isOwnerAction: true);
      return null;
    }
  }

  /// Owner stops sharing (deletes cloud sync doc & invites, local data stays 100% safe);
  /// Member leaves cleanly (removes own UID from `memberUids`).
  Future<bool> stopSharingOrLeave(ProfileInfo profile, {bool deleteLocalProfile = false}) async {
    lastError = null;
    try {
      final user = await _ensureAuthenticatedUser();
      final shareId = profile.sharedFileId;

      if (profile.isSharedOwner && shareId != null && user != null) {
        // Delete pending invites owned by this user for this shareId
        try {
          final invs = await _firestore
              .collection(_invitesCollection)
              .where('shareId', isEqualTo: shareId)
              .where('ownerUid', isEqualTo: user.uid)
              .get();
          for (final d in invs.docs) {
            await d.reference.delete();
          }
        } catch (_) {}

        await _firestore.collection(_profilesCollection).doc(shareId).delete().catchError((_) {});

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
        // Member self-leave in Firestore
        if (shareId != null && user != null) {
          try {
            await _firestore.collection(_profilesCollection).doc(shareId).update({
              'memberUids': fs.FieldValue.arrayRemove([user.uid]),
              fs.FieldPath(['memberRoles', user.uid]): fs.FieldValue.delete(),
              fs.FieldPath(['memberProfiles', user.uid]): fs.FieldValue.delete(),
            });
          } catch (_) {}
        }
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
      lastError = _friendlyError(e, fallback: 'Failed to stop sharing');
      return false;
    }
  }

  /// Fetches instant in-app Gmail invites for the currently signed-in user.
  Future<List<PendingDriveInvite>> fetchPendingGmailInvites() async {
    lastError = null;
    final user = await _ensureAuthenticatedUser();
    if (user == null || user.email == null) return const [];

    try {
      final myEmail = user.email!.trim().toLowerCase();
      final snap = await _firestore
          .collection(_invitesCollection)
          .where('targetEmail', isEqualTo: myEmail)
          .get();

      final existingShareIds = _ref
          .read(profileManagerProvider)
          .profiles
          .where((p) => p.sharedFileId != null)
          .map((p) => p.sharedFileId!)
          .toSet();

      final invites = <PendingDriveInvite>[];
      for (final d in snap.docs) {
        final data = d.data();
        final shareId = data['shareId']?.toString() ?? '';
        if (shareId.isEmpty) continue;
        invites.add(
          PendingDriveInvite(
            fileId: shareId,
            profileName: data['profileName']?.toString() ?? 'Shared Profile',
            ownerName: data['ownerName']?.toString() ?? 'Owner',
            ownerEmail: data['ownerEmail']?.toString() ?? '',
            role: data['role']?.toString() == 'viewer' ? 'viewer' : 'editor',
            appPropertyKey: data['encryptionKey']?.toString(),
            alreadyJoined: existingShareIds.contains(shareId),
          ),
        );
      }
      return invites;
    } catch (e) {
      debugPrint('SharedProfileService.fetchPendingGmailInvites error: $e');
      lastError = _friendlyError(e, fallback: 'Could not load Gmail invites');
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
    return _joinWithShareIdAndKey(
      shareId: payload.fileId,
      encryptionKey: payload.encryptionKey,
      fallbackName: payload.profileName,
      fallbackOwnerName: payload.ownerName,
      fallbackRole: payload.role,
    );
  }

  /// Joins a shared profile in 1 tap from the in-app Gmail Invites list.
  Future<ProfileInfo?> joinFromGmailInvite(PendingDriveInvite invite, {String? shareCodeOverride}) async {
    lastError = null;
    String? key = invite.appPropertyKey;
    if ((key == null || key.isEmpty) && shareCodeOverride != null && shareCodeOverride.trim().isNotEmpty) {
      final parsed = SharedInvitePayload.tryParse(shareCodeOverride);
      key = parsed?.encryptionKey ?? shareCodeOverride.trim();
    }
    if (key == null || key.isEmpty) {
      lastError = 'Missing security key for this invite.';
      return null;
    }
    return _joinWithShareIdAndKey(
      shareId: invite.fileId,
      encryptionKey: key,
      fallbackName: invite.profileName,
      fallbackOwnerName: invite.ownerName,
      fallbackOwnerEmail: invite.ownerEmail,
      fallbackRole: invite.role,
      markInviteAccepted: true,
    );
  }

  Future<ProfileInfo?> _joinWithShareIdAndKey({
    required String shareId,
    required String encryptionKey,
    required String fallbackName,
    String? fallbackOwnerName,
    String? fallbackOwnerEmail,
    String fallbackRole = 'editor',
    bool markInviteAccepted = false,
  }) async {
    final user = await _ensureAuthenticatedUser();
    if (user == null) return null;

    try {
      final docRef = _firestore.collection(_profilesCollection).doc(shareId);
      final doc = await docRef.get();
      if (!doc.exists || doc.data() == null) {
        lastError = 'Shared profile not found or was deleted by the owner.';
        return null;
      }

      final data = doc.data()!;
      final myEmail = (user.email ?? '').trim().toLowerCase();
      final myName = (user.displayName?.trim().isNotEmpty == true)
          ? user.displayName!.trim()
          : myEmail.split('@').first;

      // 1. Decrypt & validate BEFORE modifying membership or local Hive!
      final inner = SharedMergeEngine.decryptCompressedPayload(
        encryptedPayload: data['encryptedPayload']?.toString() ?? '',
        ivBase64: data['iv']?.toString() ?? '',
        base64Key: encryptionKey,
        compression: data['compression']?.toString() ?? 'gzip',
      );

      final memberUids = List<String>.from(data['memberUids'] as List? ?? const []);
      final memberRoles = Map<String, dynamic>.from(data['memberRoles'] as Map? ?? const {});
      final invitedEmails = Map<String, dynamic>.from(data['invitedEmails'] as Map? ?? const {});
      final ownerUid = data['ownerUid']?.toString() ?? '';

      String actualRole;
      if (ownerUid == user.uid) {
        actualRole = 'owner';
      } else if (memberUids.contains(user.uid)) {
        actualRole = memberRoles[user.uid]?.toString() ?? fallbackRole;
      } else {
        // Determine authorized role (Gmail Invite takes precedence, else Code/QR role)
        if (invitedEmails.containsKey(myEmail)) {
          actualRole = invitedEmails[myEmail]?.toString() == 'viewer' ? 'viewer' : 'editor';
        } else if (data['allowCodeJoin'] == true) {
          actualRole = data['codeJoinRole']?.toString() == 'viewer' ? 'viewer' : 'editor';
        } else {
          lastError = 'Access denied. Ask the owner to invite your Gmail or enable Code/QR joining.';
          return null;
        }

        // Self-join update authorized by Firestore Security Rules
        final proofHash = SharedMergeEngine.computeJoinTokenHash(encryptionKey);
        await docRef.update({
          'memberUids': fs.FieldValue.arrayUnion([user.uid]),
          fs.FieldPath(['memberRoles', user.uid]): actualRole,
          fs.FieldPath(['memberProfiles', user.uid]): {
            'email': myEmail,
            'name': myName,
            'photoUrl': user.photoURL,
            'joinedAt': DateTime.now().millisecondsSinceEpoch,
          },
          'joinProofHash': proofHash,
        });
      }

      if (markInviteAccepted && myEmail.isNotEmpty) {
        final inviteId = '${shareId}_${myEmail.replaceAll(RegExp(r'[^a-z0-9]'), '_')}';
        await _firestore.collection(_invitesCollection).doc(inviteId).update({'status': 'accepted'}).catchError((_) {});
      }

      final ownerEmail = data['ownerEmail']?.toString() ?? fallbackOwnerEmail ?? '';
      final ownerName = data['ownerName']?.toString() ?? fallbackOwnerName ?? 'Owner';
      final profileName = data['profileName']?.toString() ?? inner['profileName']?.toString() ?? fallbackName;
      final revStr = ((data['revision'] as num?)?.toInt() ?? 1).toString();

      // 2. Attach profile locally WITHOUT switching yet (prevents default "Cash" wallet race!)
      final newProfile = ProfileInfo(
        id: 'shared_${const Uuid().v4().substring(0, 8)}',
        name: profileName,
        iconCodePoint: 0xe25b, // Icons.family_restroom_rounded
        isShared: true,
        sharedFileId: shareId,
        sharedRole: actualRole,
        ownerEmail: ownerEmail,
        ownerName: ownerName,
        sharedEncryptionKey: encryptionKey,
        lastSharedSyncAt: DateTime.now().toIso8601String(),
        lastRemoteModifiedTime: revStr,
      );

      final savedProfile = await _ref.read(profileManagerProvider.notifier).addOrUpdateSharedProfile(
            newProfile,
            switchToIt: false,
          );

      // 3. Populate all 10 Hive collections + metadata BEFORE activating profile
      isApplyingRemoteSync = true;
      try {
        final remoteCollections = _extractCollectionsFromInner(inner);
        final remoteMeta = SharedSyncMetadata.fromJson(
          (inner['meta'] is Map) ? Map<String, dynamic>.from(inner['meta'] as Map) : const {},
        );
        await _writeAllLocalCollections(savedProfile.id, remoteCollections);
        SharedMergeEngine.updateSnapshotsAndBalances(remoteCollections, remoteMeta);
        await remoteMeta.save(savedProfile.id);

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
      debugPrint('SharedProfileService._joinWithShareIdAndKey error: $e\n$stack');
      AppLogger.logCrash(e, stack, context: 'SharedProfileService._joinWithShareIdAndKey');
      lastError = _friendlyError(e, fallback: 'Could not join shared profile');
      return null;
    }
  }

  /// Atomic Pull -> Conflict-Free Smart Merge -> Revision-Checked Push (1 Read + max 1 Write).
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

    final user = await _ensureAuthenticatedUser();
    if (user == null) {
      return SharedSyncResult(success: false, message: lastError ?? 'Please sign in with Google.');
    }

    _syncInFlight = true;
    try {
      await HiveHelper.openProfileBoxes(profile.id);
      final shareId = profile.sharedFileId!;
      final key = profile.sharedEncryptionKey!;
      final docRef = _firestore.collection(_profilesCollection).doc(shareId);

      final authorEmail = (user.email ?? '').trim().toLowerCase();
      final authorName = (user.displayName?.trim().isNotEmpty == true)
          ? user.displayName!.trim()
          : authorEmail.split('@').first;

      // Read local data & detect local diffs with Mass-Delete Safeguard
      final localMeta = SharedSyncMetadata.load(profile.id);
      final localCollections = _readAllLocalCollections(profile.id);
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final localHasChanges = SharedMergeEngine.stampLocalChanges(
        localCollections: localCollections,
        meta: localMeta,
        authorName: authorName,
        authorEmail: authorEmail,
        nowMs: nowMs,
      );

      String currentRole = profile.sharedRole ?? 'viewer';
      String? remoteProfileName;
      int finalRevision = int.tryParse(profile.lastRemoteModifiedTime ?? '') ?? 0;
      bool remoteChanged = false;
      bool pushed = false;
      Map<String, Map<String, Map<String, dynamic>>> mergedCollections = {};
      SharedSyncMetadata mergedMeta = SharedSyncMetadata();

      // Up to 2 attempts in case another family member bumps `revision` mid-flight
      for (int attempt = 0; attempt < 2; attempt++) {
        fs.DocumentSnapshot<Map<String, dynamic>> doc;
        try {
          doc = await docRef.get();
        } catch (e) {
          final msg = e.toString().toLowerCase();
          if (msg.contains('permission-denied')) {
            return const SharedSyncResult(
              success: false,
              message: 'Access to this shared profile was revoked by the owner.',
              accessRevoked: true,
            );
          }
          rethrow;
        }

        if (!doc.exists || doc.data() == null) {
          if (profile.isSharedOwner) {
            final migrated = await enableSharing(
              profile,
              allowCodeJoin: profile.allowCodeJoin,
              forceNewShareId: true,
            );
            if (migrated != null) {
              return const SharedSyncResult(
                success: true,
                message: 'Upgraded to live Firestore Family Share! Share the new QR/Code or invite members.',
                localPushedRemote: true,
              );
            }
          }
          return const SharedSyncResult(
            success: false,
            message: 'This shared profile was removed by its owner.',
            accessRevoked: true,
          );
        }

        final data = doc.data()!;
        final memberUids = List<String>.from(data['memberUids'] as List? ?? const []);
        final memberRoles = Map<String, dynamic>.from(data['memberRoles'] as Map? ?? const {});
        final ownerUid = data['ownerUid']?.toString() ?? '';

        if (ownerUid != user.uid && !memberUids.contains(user.uid)) {
          return const SharedSyncResult(
            success: false,
            message: 'You were removed from this shared profile by the owner.',
            accessRevoked: true,
          );
        }

        currentRole = ownerUid == user.uid ? 'owner' : (memberRoles[user.uid]?.toString() ?? 'viewer');
        final remoteRev = (data['revision'] as num?)?.toInt() ?? 1;
        final lastKnownRev = int.tryParse(profile.lastRemoteModifiedTime ?? '') ?? 0;
        remoteChanged = remoteRev != lastKnownRev;
        remoteProfileName = data['profileName']?.toString().trim();

        // Fast exit if neither side changed
        if (!localHasChanges && !remoteChanged && !forcePush && currentRole == profile.sharedRole) {
          return const SharedSyncResult(
            success: true,
            message: 'Already up to date.',
          );
        }

        Map<String, dynamic> remoteInner;
        bool ownerHealedKeyMismatch = false;
        try {
          remoteInner = SharedMergeEngine.decryptCompressedPayload(
            encryptedPayload: data['encryptedPayload']?.toString() ?? '',
            ivBase64: data['iv']?.toString() ?? '',
            base64Key: key,
            compression: data['compression']?.toString() ?? 'gzip',
          );
        } catch (decryptErr) {
          if (currentRole == 'owner') {
            // Self-heal any previously desynchronized key by re-encrypting owner's authoritative local data
            AppLogger.logWarning('syncSharedProfile: Owner key mismatch detected; self-healing cloud payload ($decryptErr)');
            ownerHealedKeyMismatch = true;
            remoteInner = {
              'schemaVersion': 1,
              'collections': const <String, dynamic>{},
              'meta': const <String, dynamic>{},
            };
          } else {
            rethrow;
          }
        }
        final remoteCollections = _extractCollectionsFromInner(remoteInner);
        final remoteMeta = SharedSyncMetadata.fromJson(
          (remoteInner['meta'] is Map) ? Map<String, dynamic>.from(remoteInner['meta'] as Map) : const {},
        );

        final merged = ownerHealedKeyMismatch
            ? (collections: localCollections, meta: localMeta)
            : SharedMergeEngine.merge(
                localCollections: localCollections,
                localMeta: localMeta,
                remoteCollections: remoteCollections,
                remoteMeta: remoteMeta,
                role: currentRole,
                authorName: authorName,
                authorEmail: authorEmail,
                fallbackRemoteAuthor: data['updatedByName']?.toString() ?? profile.ownerName ?? 'Member',
                nowMs: nowMs,
              );
        mergedCollections = merged.collections;
        mergedMeta = merged.meta;
        finalRevision = remoteRev;

        final canPush = pushLocalChanges && currentRole != 'viewer';
        if (canPush && (localHasChanges || forcePush || ownerHealedKeyMismatch)) {
          final mergedInner = _buildInnerPayload(
            profileName: profile.name,
            ownerName: profile.ownerName ?? authorName,
            ownerEmail: profile.ownerEmail ?? authorEmail,
            collections: mergedCollections,
            meta: mergedMeta,
          );
          final packed = SharedMergeEngine.encryptCompressedPayload(
            innerPayload: mergedInner,
            base64Key: key,
          );

          final nextRev = remoteRev + 1;
          try {
            await _firestore.runTransaction((tx) async {
              final fresh = await tx.get(docRef);
              final freshRev = (fresh.data()?['revision'] as num?)?.toInt() ?? 0;
              if (freshRev != remoteRev) {
                throw StateError('REVISION_CONFLICT');
              }
              tx.update(docRef, {
                'encryptedPayload': packed.encryptedPayload,
                'iv': packed.iv,
                'compression': packed.compression,
                'revision': nextRev,
                'updatedAt': DateTime.now().millisecondsSinceEpoch,
                'updatedByName': authorName,
                'updatedByUid': user.uid,
                if (currentRole == 'owner') 'profileName': profile.name,
                if (ownerHealedKeyMismatch) 'joinTokenHash': SharedMergeEngine.computeJoinTokenHash(key),
              });
            });
            if (ownerHealedKeyMismatch) {
              try {
                final invs = await _firestore
                    .collection(_invitesCollection)
                    .where('shareId', isEqualTo: shareId)
                    .where('ownerUid', isEqualTo: user.uid)
                    .get();
                for (final d in invs.docs) {
                  await d.reference.update({'encryptionKey': key});
                }
              } catch (_) {}
            }
            finalRevision = nextRev;
            pushed = true;
          } catch (e) {
            if (e.toString().contains('REVISION_CONFLICT') && attempt == 0) {
              continue; // Re-pull & re-merge cleanly with zero data loss!
            }
            rethrow;
          }
        }
        break;
      }

      // Apply merged data to local Hive boxes
      isApplyingRemoteSync = true;
      try {
        await _writeAllLocalCollections(profile.id, mergedCollections);
      } finally {
        isApplyingRemoteSync = false;
      }

      SharedMergeEngine.updateSnapshotsAndBalances(mergedCollections, mergedMeta);
      await mergedMeta.save(profile.id);

      final updatedProfile = profile.copyWith(
        name: (!profile.isSharedOwner && remoteProfileName != null && remoteProfileName.isNotEmpty)
            ? remoteProfileName
            : profile.name,
        sharedRole: currentRole,
        lastSharedSyncAt: DateTime.now().toIso8601String(),
        lastRemoteModifiedTime: finalRevision.toString(),
      );
      await _ref.read(profileManagerProvider.notifier).updateProfile(updatedProfile);

      if (remoteChanged || pushed) {
        _invalidateAllDataProviders();
      }

      return SharedSyncResult(
        success: true,
        message: pushed ? 'Synced & shared live!' : (remoteChanged ? 'Updated from family sync' : 'Up to date'),
        remoteUpdatedLocal: remoteChanged,
        localPushedRemote: pushed,
      );
    } catch (e, stack) {
      debugPrint('SharedProfileService.syncSharedProfile error: $e\n$stack');
      AppLogger.logCrash(e, stack, context: 'SharedProfileService.syncSharedProfile');
      lastError = _friendlyError(e, fallback: 'Sync failed', isOwnerAction: profile.isSharedOwner);
      return SharedSyncResult(success: false, message: lastError!);
    } finally {
      _syncInFlight = false;
    }
  }

  String _friendlyError(Object e, {required String fallback, bool isOwnerAction = false}) {
    final msg = e.toString();
    final lower = msg.toLowerCase();
    if (lower.contains('permission-denied')) {
      if (isOwnerAction) {
        return 'Firestore permission denied. Please make sure the latest Firestore Rules are published in Firebase Console.';
      }
      return 'Permission denied. Ask the owner to invite your Gmail or enable Code/QR joining.';
    }
    if (lower.contains('not-found')) {
      return 'Shared profile not found in cloud. Tap Sync Now or re-enable sharing.';
    }
    if (lower.contains('invalid or corrupted pad block') || lower.contains('formatexception')) {
      return 'Invalid or rotated Share Code. Ask the owner for a fresh QR or Share Code.';
    }
    if (lower.contains('unavailable') || lower.contains('network')) {
      return 'Network unavailable. Changes are saved locally and will sync when online.';
    }
    return '$fallback: $msg';
  }

  // ---------------------------------------------------------------------------
  // Collection Serialization & Hive Persistence (All 10 Collections)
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
      final id = (map['id']?.toString().isNotEmpty == true)
          ? map['id'].toString()
          : (map['name']?.toString() ?? const Uuid().v4());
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
