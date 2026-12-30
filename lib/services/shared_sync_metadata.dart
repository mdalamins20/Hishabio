import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';

/// Stores per-profile conflict-free sync metadata without modifying existing Hive adapters.
/// Tracks item timestamps, "added/updated by" attribution, deletion tombstones,
/// last synced snapshots (for exact local change detection), and last synced wallet balances.
class SharedSyncMetadata {
  /// collection -> itemId -> { "updatedAt": int, "updatedBy": String, "updatedByEmail": String }
  final Map<String, Map<String, Map<String, dynamic>>> itemMeta;

  /// collection -> itemId -> deletedTimestampMs
  final Map<String, Map<String, int>> deletedIds;

  /// collection -> itemId -> canonical JSON string at last sync
  final Map<String, Map<String, String>> lastSyncedSnapshots;

  /// accountId -> balance at last sync (for Delta-Safe concurrent wallet balance merge)
  final Map<String, double> lastSyncedBalances;

  SharedSyncMetadata({
    Map<String, Map<String, Map<String, dynamic>>>? itemMeta,
    Map<String, Map<String, int>>? deletedIds,
    Map<String, Map<String, String>>? lastSyncedSnapshots,
    Map<String, double>? lastSyncedBalances,
  })  : itemMeta = itemMeta ?? {},
        deletedIds = deletedIds ?? {},
        lastSyncedSnapshots = lastSyncedSnapshots ?? {},
        lastSyncedBalances = lastSyncedBalances ?? {};

  static final Map<String, SharedSyncMetadata> _cache = {};

  static String _storageKey(String profileId) => 'shared_sync_meta_$profileId';

  static SharedSyncMetadata _loadCached(String profileId) {
    final cached = _cache[profileId];
    if (cached != null) return cached;
    try {
      final box = Hive.box('settings');
      final raw = box.get(_storageKey(profileId));
      if (raw is String && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final parsed = SharedSyncMetadata.fromJson(decoded);
        _cache[profileId] = parsed;
        return parsed;
      }
    } catch (_) {}
    final empty = SharedSyncMetadata();
    _cache[profileId] = empty;
    return empty;
  }

  /// Returns an isolated deep clone so aborted/failed syncs never mutate cached RAM state.
  static SharedSyncMetadata load(String profileId) => _loadCached(profileId).clone();

  SharedSyncMetadata clone() => SharedSyncMetadata.fromJson(toJson());

  Future<void> save(String profileId) async {
    _cache[profileId] = clone();
    final box = Hive.box('settings');
    await box.put(_storageKey(profileId), jsonEncode(toJson()));
  }

  static Future<void> clear(String profileId) async {
    _cache.remove(profileId);
    final box = Hive.box('settings');
    await box.delete(_storageKey(profileId));
  }

  /// Fast O(1) read-only author lookup from memory cache for 120 FPS list rendering.
  static String? getUpdatedBy(String profileId, String collection, String itemId) {
    final meta = _loadCached(profileId);
    final info = meta.itemMeta[collection]?[itemId];
    final name = info?['updatedBy']?.toString().trim();
    if (name == null || name.isEmpty) return null;
    return name;
  }

  /// Fast lookup map of itemId -> updatedBy for rendering lists without repeated JSON decoding.
  static Map<String, String> getCollectionAuthors(String profileId, String collection) {
    final meta = _loadCached(profileId);
    final col = meta.itemMeta[collection];
    if (col == null || col.isEmpty) return const {};
    final result = <String, String>{};
    col.forEach((id, info) {
      final name = info['updatedBy']?.toString().trim();
      if (name != null && name.isNotEmpty) {
        result[id] = name;
      }
    });
    return result;
  }

  factory SharedSyncMetadata.fromJson(Map<String, dynamic> json) {
    final itemMeta = <String, Map<String, Map<String, dynamic>>>{};
    if (json['itemMeta'] is Map) {
      (json['itemMeta'] as Map).forEach((col, items) {
        if (items is Map) {
          final colMap = <String, Map<String, dynamic>>{};
          items.forEach((id, info) {
            if (info is Map) {
              colMap[id.toString()] = Map<String, dynamic>.from(info);
            }
          });
          itemMeta[col.toString()] = colMap;
        }
      });
    }

    final deletedIds = <String, Map<String, int>>{};
    if (json['deletedIds'] is Map) {
      (json['deletedIds'] as Map).forEach((col, items) {
        if (items is Map) {
          final colMap = <String, int>{};
          items.forEach((id, ts) {
            if (ts is num) colMap[id.toString()] = ts.toInt();
          });
          deletedIds[col.toString()] = colMap;
        }
      });
    }

    final lastSyncedSnapshots = <String, Map<String, String>>{};
    if (json['lastSyncedSnapshots'] is Map) {
      (json['lastSyncedSnapshots'] as Map).forEach((col, items) {
        if (items is Map) {
          final colMap = <String, String>{};
          items.forEach((id, hash) {
            colMap[id.toString()] = hash.toString();
          });
          lastSyncedSnapshots[col.toString()] = colMap;
        }
      });
    }

    final lastSyncedBalances = <String, double>{};
    if (json['lastSyncedBalances'] is Map) {
      (json['lastSyncedBalances'] as Map).forEach((id, bal) {
        if (bal is num) lastSyncedBalances[id.toString()] = bal.toDouble();
      });
    }

    return SharedSyncMetadata(
      itemMeta: itemMeta,
      deletedIds: deletedIds,
      lastSyncedSnapshots: lastSyncedSnapshots,
      lastSyncedBalances: lastSyncedBalances,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'itemMeta': itemMeta,
      'deletedIds': deletedIds,
      'lastSyncedSnapshots': lastSyncedSnapshots,
      'lastSyncedBalances': lastSyncedBalances,
    };
  }
}
