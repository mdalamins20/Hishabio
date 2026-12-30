import 'dart:convert';
import 'dart:io' show gzip;
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'shared_sync_metadata.dart';

/// Pure, deterministic, conflict-free merge & AES-256 crypto engine for Google Drive Shared Profiles.
/// Kept free of Flutter/Hive/Network side effects so every data-safety invariant is 100% unit-testable.
class SharedMergeEngine {
  static const List<String> allCollectionKeys = [
    'transactions',
    'accounts',
    'budgets',
    'loans',
    'savings',
    'subscriptions',
    'notes',
    'categories',
    'splitMembers',
    'splitExpenses',
  ];

  /// Minimum previous synced item count before a sudden drop to 0 triggers the mass-delete safety trip.
  static const int massDeleteSafetyThreshold = 5;

  /// Generates a cryptographically secure 256-bit (32-byte) AES key in base64.
  static String generateEncryptionKey() => enc.Key.fromSecureRandom(32).base64;

  /// Deterministic SHA-256 hex digest of the AES key used as a zero-knowledge join proof in Firestore Rules.
  static String computeJoinTokenHash(String base64Key) {
    return sha256.convert(utf8.encode(base64Key.trim())).toString();
  }

  /// Compresses JSON with GZip (~80% smaller) and encrypts with AES-256-CBC for single-doc Firestore storage.
  static ({String encryptedPayload, String iv, String compression}) encryptCompressedPayload({
    required Map<String, dynamic> innerPayload,
    required String base64Key,
  }) {
    final jsonBytes = utf8.encode(jsonEncode(innerPayload));
    final bool useGzip = !kIsWeb;
    final List<int> rawBytes = useGzip ? gzip.encode(jsonBytes) : jsonBytes;

    final key = enc.Key.fromBase64(base64Key);
    final iv = enc.IV.fromSecureRandom(16);
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
    final encrypted = encrypter.encryptBytes(rawBytes, iv: iv);

    return (
      encryptedPayload: encrypted.base64,
      iv: iv.base64,
      compression: useGzip ? 'gzip' : 'none',
    );
  }

  /// Decrypts and decompresses a single-doc Firestore payload, validating schema before returning.
  static Map<String, dynamic> decryptCompressedPayload({
    required String encryptedPayload,
    required String ivBase64,
    required String base64Key,
    String compression = 'gzip',
  }) {
    if (encryptedPayload.isEmpty || ivBase64.isEmpty) {
      throw const FormatException('Corrupted encrypted payload: missing data or IV.');
    }
    final key = enc.Key.fromBase64(base64Key);
    final iv = enc.IV.fromBase64(ivBase64);
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
    final decryptedBytes = encrypter.decryptBytes(enc.Encrypted.fromBase64(encryptedPayload), iv: iv);

    final List<int> jsonBytes = compression == 'gzip' ? gzip.decode(decryptedBytes) : decryptedBytes;
    final inner = jsonDecode(utf8.decode(jsonBytes)) as Map<String, dynamic>;

    if (inner['schemaVersion'] == null || inner['collections'] is! Map) {
      throw const FormatException('Invalid shared profile schema: missing schemaVersion or collections.');
    }
    return inner;
  }

  /// Encrypts the inner JSON payload using AES-256-CBC with a fresh random 16-byte IV.
  static String encryptEnvelope({
    required Map<String, dynamic> innerPayload,
    required String base64Key,
    required String profileName,
    required String ownerEmail,
    required String ownerName,
  }) {
    final key = enc.Key.fromBase64(base64Key);
    final iv = enc.IV.fromSecureRandom(16);
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
    final encrypted = encrypter.encrypt(jsonEncode(innerPayload), iv: iv);

    final envelope = {
      'app': 'hishabio_shared_profile',
      'format': 1,
      'encrypted': true,
      'iv': iv.base64,
      'ciphertext': encrypted.base64,
      'profileName': profileName,
      'ownerEmail': ownerEmail,
      'ownerName': ownerName,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    };
    return jsonEncode(envelope);
  }

  /// Decrypts and validates an AES-256 envelope from Google Drive.
  static Map<String, dynamic> decryptEnvelope(String rawEnvelope, String base64Key) {
    final envelope = jsonDecode(rawEnvelope) as Map<String, dynamic>;
    Map<String, dynamic> inner;
    if (envelope['encrypted'] == true) {
      final ivB64 = envelope['iv']?.toString() ?? '';
      final cipherB64 = envelope['ciphertext']?.toString() ?? '';
      if (ivB64.isEmpty || cipherB64.isEmpty) {
        throw const FormatException('Corrupted encrypted envelope: missing iv or ciphertext.');
      }
      final key = enc.Key.fromBase64(base64Key);
      final iv = enc.IV.fromBase64(ivB64);
      final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
      final decrypted = encrypter.decrypt64(cipherB64, iv: iv);
      inner = jsonDecode(decrypted) as Map<String, dynamic>;
    } else if (envelope['payload'] is Map<String, dynamic>) {
      inner = envelope['payload'] as Map<String, dynamic>;
    } else {
      inner = envelope;
    }

    if (inner['schemaVersion'] == null || inner['collections'] is! Map) {
      throw const FormatException('Invalid shared profile schema: missing schemaVersion or collections.');
    }
    return inner;
  }

  /// Compares local collections against `lastSyncedSnapshots` to stamp adds, edits, and deletes.
  /// Includes a Mass-Delete Safeguard: if a collection with >= 5 synced items suddenly drops to 0,
  /// tombstones are NOT stamped to protect shared family cloud data from accidental local wipes.
  static bool stampLocalChanges({
    required Map<String, Map<String, Map<String, dynamic>>> localCollections,
    required SharedSyncMetadata meta,
    required String authorName,
    required String authorEmail,
    required int nowMs,
    Set<String>? skipDeleteCollections,
  }) {
    bool anyChange = false;

    for (final col in allCollectionKeys) {
      final current = localCollections[col] ?? {};
      final prevSnap = meta.lastSyncedSnapshots[col] ?? {};
      final colMeta = meta.itemMeta.putIfAbsent(col, () => {});
      final colDel = meta.deletedIds.putIfAbsent(col, () => {});

      // Detect adds & edits
      current.forEach((id, itemMap) {
        final canonical = jsonEncode(itemMap);
        if (!prevSnap.containsKey(id) || prevSnap[id] != canonical) {
          colMeta[id] = {
            'updatedAt': nowMs,
            'updatedBy': authorName,
            'updatedByEmail': authorEmail,
          };
          colDel.remove(id);
          anyChange = true;
        }
      });

      // Mass-delete safety guard: never wipe cloud if local box unexpectedly became empty
      final skipDeletes = skipDeleteCollections?.contains(col) == true;
      final massWipeDetected = prevSnap.length >= massDeleteSafetyThreshold && current.isEmpty;
      if (skipDeletes || massWipeDetected) {
        continue;
      }

      // Detect genuine user deletes
      prevSnap.forEach((id, _) {
        if (!current.containsKey(id)) {
          colDel[id] = nowMs;
          anyChange = true;
        }
      });
    }

    return anyChange;
  }

  /// Performs a conflict-free merge of local & remote collections:
  /// - Viewers always strictly mirror remote (read-only safety).
  /// - Editors/Owners merge by UUID + Last-Write-Wins timestamp + Deletion Tombstones.
  /// - Accounts/Wallets use Delta-Safe Balance Merge so concurrent offline expenses stay 100% accurate.
  static ({
    Map<String, Map<String, Map<String, dynamic>>> collections,
    SharedSyncMetadata meta,
  }) merge({
    required Map<String, Map<String, Map<String, dynamic>>> localCollections,
    required SharedSyncMetadata localMeta,
    required Map<String, Map<String, Map<String, dynamic>>> remoteCollections,
    required SharedSyncMetadata remoteMeta,
    required String role, // 'owner', 'editor', 'viewer'
    required String authorName,
    required String authorEmail,
    required String fallbackRemoteAuthor,
    required int nowMs,
  }) {
    final mergedMeta = SharedSyncMetadata();
    final mergedCollections = <String, Map<String, Map<String, dynamic>>>{};

    if (role == 'viewer') {
      for (final col in allCollectionKeys) {
        mergedCollections[col] = {
          for (final e in (remoteCollections[col] ?? {}).entries)
            e.key: Map<String, dynamic>.from(e.value),
        };
      }
      mergedMeta.itemMeta.addAll(remoteMeta.clone().itemMeta);
      mergedMeta.deletedIds.addAll(remoteMeta.clone().deletedIds);
      return (collections: mergedCollections, meta: mergedMeta);
    }

    for (final col in allCollectionKeys) {
      final localMap = localCollections[col] ?? {};
      final remoteMap = remoteCollections[col] ?? {};

      // Merge deletion tombstones (keep newest deletion timestamp per ID)
      final mergedDel = <String, int>{};
      mergedDel.addAll(remoteMeta.deletedIds[col] ?? {});
      (localMeta.deletedIds[col] ?? {}).forEach((id, ts) {
        if (!mergedDel.containsKey(id) || ts > mergedDel[id]!) {
          mergedDel[id] = ts;
        }
      });
      mergedMeta.deletedIds[col] = mergedDel;

      final mergedItems = <String, Map<String, dynamic>>{};
      final mergedItemMeta = <String, Map<String, dynamic>>{};
      final allIds = <String>{...localMap.keys, ...remoteMap.keys};

      for (final id in allIds) {
        final lItem = localMap[id];
        final rItem = remoteMap[id];
        final lMeta = localMeta.itemMeta[col]?[id];
        final rMeta = remoteMeta.itemMeta[col]?[id];
        final lTs = (lMeta?['updatedAt'] as num?)?.toInt() ?? 0;
        final rTs = (rMeta?['updatedAt'] as num?)?.toInt() ?? 0;
        final delTs = mergedDel[id] ?? 0;

        // If deleted at or after the latest edit on both sides -> stays deleted
        if (delTs > 0 && delTs >= lTs && delTs >= rTs) {
          continue;
        }

        if (lItem != null && rItem == null) {
          mergedItems[id] = Map<String, dynamic>.from(lItem);
          mergedItemMeta[id] = lMeta != null
              ? Map<String, dynamic>.from(lMeta)
              : {'updatedAt': nowMs, 'updatedBy': authorName, 'updatedByEmail': authorEmail};
        } else if (rItem != null && lItem == null) {
          mergedItems[id] = Map<String, dynamic>.from(rItem);
          mergedItemMeta[id] = rMeta != null
              ? Map<String, dynamic>.from(rMeta)
              : {'updatedAt': rTs, 'updatedBy': fallbackRemoteAuthor};
        } else if (lItem != null && rItem != null) {
          final localWins = lTs >= rTs;
          final chosen = Map<String, dynamic>.from(localWins ? lItem : rItem);
          final chosenMeta = Map<String, dynamic>.from(
            (localWins ? lMeta : rMeta) ??
                {'updatedAt': localWins ? lTs : rTs, 'updatedBy': authorName, 'updatedByEmail': authorEmail},
          );

          // Delta-Safe Wallet Balance Merge for concurrent offline modifications
          if (col == 'accounts') {
            final lastSyncedBal = localMeta.lastSyncedBalances[id];
            final localBal = (lItem['balance'] as num?)?.toDouble() ?? 0.0;
            final remoteBal = (rItem['balance'] as num?)?.toDouble() ?? 0.0;
            if (lastSyncedBal != null) {
              final localDelta = localBal - lastSyncedBal;
              final remoteDelta = remoteBal - lastSyncedBal;
              if (localDelta.abs() > 0.0001 && remoteDelta.abs() > 0.0001) {
                chosen['balance'] = remoteBal + localDelta;
              } else if (localDelta.abs() > 0.0001) {
                chosen['balance'] = localBal;
              } else {
                chosen['balance'] = remoteBal;
              }
            }
          }

          mergedItems[id] = chosen;
          mergedItemMeta[id] = chosenMeta;
        }
      }

      mergedCollections[col] = mergedItems;
      mergedMeta.itemMeta[col] = mergedItemMeta;
    }

    return (collections: mergedCollections, meta: mergedMeta);
  }

  /// Updates baseline snapshots and wallet balances after a successful sync/join.
  static void updateSnapshotsAndBalances(
    Map<String, Map<String, Map<String, dynamic>>> collections,
    SharedSyncMetadata meta,
  ) {
    meta.lastSyncedSnapshots.clear();
    for (final col in allCollectionKeys) {
      final snap = <String, String>{};
      (collections[col] ?? {}).forEach((id, map) {
        snap[id] = jsonEncode(map);
      });
      meta.lastSyncedSnapshots[col] = snap;
    }

    meta.lastSyncedBalances.clear();
    (collections['accounts'] ?? {}).forEach((id, map) {
      meta.lastSyncedBalances[id] = (map['balance'] as num?)?.toDouble() ?? 0.0;
    });
  }
}
