import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'google_drive_service.dart';
import 'shared_profile_service.dart';
import '../providers/profile_manager.dart';
import '../providers/settings_provider.dart';
import '../providers/transactions_provider.dart';
import '../providers/savings_provider.dart';
import '../providers/budgets_provider.dart';
import '../providers/subscriptions_provider.dart';
import '../providers/notes_provider.dart';
import '../providers/loans_provider.dart';
import '../providers/accounts_provider.dart';
import '../providers/categories_provider.dart';
import '../providers/split_bill_provider.dart';

/// Indicates whether a shared family profile is currently syncing in the background.
final sharedSyncInProgressProvider = StateProvider<bool>((ref) => false);

final autoSyncProvider = Provider<AutoSyncService>((ref) {
  final service = AutoSyncService(ref);

  void onDataChanged() {
    if (ref.read(sharedProfileServiceProvider).isApplyingRemoteSync) return;
    service.triggerSync();
    service.triggerSharedSync();
  }

  // Listen to all user-generated data providers
  ref.listen(transactionsProvider, (_, _) => onDataChanged());
  ref.listen(savingsGoalsProvider, (_, _) => onDataChanged());
  ref.listen(budgetsProvider, (_, _) => onDataChanged());
  ref.listen(subscriptionsProvider, (_, _) => onDataChanged());
  ref.listen(notesProvider, (_, _) => onDataChanged());
  ref.listen(loansProvider, (_, _) => onDataChanged());
  ref.listen(accountsProvider, (_, _) => onDataChanged());
  ref.listen(categoriesProvider, (_, _) => onDataChanged());
  ref.listen(splitBillProvider, (_, _) => onDataChanged());

  // Re-bind true real-time Firestore listener whenever the active profile switches or sharing toggles
  ref.listen(profileManagerProvider, (prev, next) {
    final prevProfile = prev?.activeProfile;
    final nextProfile = next.activeProfile;
    final shareTargetChanged = prevProfile?.id != nextProfile?.id ||
        prevProfile?.isShared != nextProfile?.isShared ||
        prevProfile?.sharedFileId != nextProfile?.sharedFileId;
    if (shareTargetChanged) {
      service.bindRealtimeSharedListener(nextProfile);
      if (nextProfile != null && nextProfile.isShared) {
        service.triggerSharedSync(immediate: true);
      }
    }
  });

  ref.onDispose(service.dispose);
  return service;
});

class AutoSyncService {
  final Ref _ref;
  Timer? _syncTimer;
  Timer? _sharedSyncTimer;
  StreamSubscription? _connectivitySubscription;
  StreamSubscription? _realtimeSharedSub;
  bool _isSyncing = false;
  bool _hasPendingSync = false;
  bool _isSharedSyncing = false;
  bool _hasPendingSharedSync = false;

  AutoSyncService(this._ref) {
    _initConnectivityListener();
    Future.microtask(() {
      final active = _ref.read(profileManagerProvider).activeProfile;
      if (active != null && active.isShared) {
        bindRealtimeSharedListener(active);
        triggerSharedSync(immediate: true);
      }
    });
  }

  void _initConnectivityListener() {
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((List<ConnectivityResult> results) {
      if (results.isNotEmpty && results.first != ConnectivityResult.none) {
        if (_hasPendingSync) {
          debugPrint('AutoSync: Device came online, triggering pending backup...');
          triggerSync(immediate: true);
        }
        if (_hasPendingSharedSync) {
          debugPrint('AutoSync: Device came online, syncing pending shared profile...');
          triggerSharedSync(immediate: true);
        }
      }
    });
  }

  /// Subscribes to Firestore single-document real-time snapshots for instant ~0.5s live updates (0 idle reads!).
  Future<void> bindRealtimeSharedListener(ProfileInfo? active) async {
    await _realtimeSharedSub?.cancel();
    _realtimeSharedSub = null;

    if (active == null || !active.isShared || active.sharedFileId == null) return;

    final sharedService = _ref.read(sharedProfileServiceProvider);
    // Ensure Firebase Auth is bridged silently before opening listener
    await sharedService.currentUser;
    final stream = sharedService.watchRemoteDocument(active);
    if (stream == null) return;

    _realtimeSharedSub = stream.listen(
      (snapshot) {
        if (_isSharedSyncing || !snapshot.exists || snapshot.data() == null) return;
        final currentActive = _ref.read(profileManagerProvider).activeProfile;
        if (currentActive == null || currentActive.sharedFileId != active.sharedFileId) return;

        final remoteRev = ((snapshot.data()!['revision'] as num?)?.toInt() ?? 0).toString();
        if (remoteRev != currentActive.lastRemoteModifiedTime) {
          debugPrint('AutoSync Realtime: Remote revision changed ($remoteRev), syncing live...');
          syncActiveSharedProfile(pushLocalChanges: false);
        }
      },
      onError: (e) {
        debugPrint('AutoSync Realtime listener error: $e');
      },
    );
  }

  void triggerSharedSync({bool immediate = false}) {
    final active = _ref.read(profileManagerProvider).activeProfile;
    if (active == null || !active.isShared) return;

    _sharedSyncTimer?.cancel();
    _hasPendingSharedSync = true;

    if (immediate) {
      syncActiveSharedProfile(pushLocalChanges: true);
    } else {
      // 3-second debounce batches rapid edits into a single Firestore write
      _sharedSyncTimer = Timer(const Duration(seconds: 3), () {
        syncActiveSharedProfile(pushLocalChanges: true);
      });
    }
  }

  Future<SharedSyncResult?> syncActiveSharedProfile({bool pushLocalChanges = true}) async {
    final active = _ref.read(profileManagerProvider).activeProfile;
    if (active == null || !active.isShared) return null;

    if (_isSharedSyncing) {
      _hasPendingSharedSync = true;
      return null;
    }

    final connectivityResult = await Connectivity().checkConnectivity();
    if (connectivityResult.isEmpty || connectivityResult.first == ConnectivityResult.none) {
      _hasPendingSharedSync = true;
      return const SharedSyncResult(success: false, message: 'Offline — changes will sync when online.');
    }

    final sharedService = _ref.read(sharedProfileServiceProvider);
    final account = await sharedService.currentUser;
    if (account == null) {
      _hasPendingSharedSync = false;
      return const SharedSyncResult(success: false, message: 'Sign in with Google to sync shared profiles.');
    }

    try {
      _isSharedSyncing = true;
      _ref.read(sharedSyncInProgressProvider.notifier).state = true;
      final result = await sharedService.syncSharedProfile(
        active,
        pushLocalChanges: pushLocalChanges,
      );
      if (result.success) {
        _hasPendingSharedSync = false;
      }
      return result;
    } catch (e) {
      debugPrint('AutoSync Shared Error: $e');
      _hasPendingSharedSync = true;
      return SharedSyncResult(success: false, message: 'Sync error: $e');
    } finally {
      _isSharedSyncing = false;
      _ref.read(sharedSyncInProgressProvider.notifier).state = false;
    }
  }

  void triggerSync({bool immediate = false}) {
    _syncTimer?.cancel();
    _hasPendingSync = true;

    if (immediate) {
      _performSync();
    } else {
      _syncTimer = Timer(const Duration(seconds: 10), _performSync);
    }
  }

  Future<void> _performSync() async {
    if (_isSyncing) {
      triggerSync(immediate: false);
      return;
    }

    final connectivityResult = await Connectivity().checkConnectivity();
    if (connectivityResult.isEmpty || connectivityResult.first == ConnectivityResult.none) {
      debugPrint('AutoSync: No internet connection. Sync deferred.');
      _hasPendingSync = true;
      return;
    }

    final driveService = _ref.read(googleDriveServiceProvider);
    final account = await driveService.currentUser;

    if (account == null) {
      debugPrint('AutoSync: Google Drive not connected. Sync skipped.');
      _hasPendingSync = false;
      return;
    }

    final autoBackupEnabled = _ref.read(autoBackupProvider);
    if (!autoBackupEnabled) {
      debugPrint('AutoSync: Auto-backup disabled in settings. Sync skipped.');
      _hasPendingSync = false;
      return;
    }

    final txs = _ref.read(transactionsProvider);
    final savs = _ref.read(savingsGoalsProvider);
    final buds = _ref.read(budgetsProvider);
    final subs = _ref.read(subscriptionsProvider);
    final nots = _ref.read(notesProvider);
    final lons = _ref.read(loansProvider);

    final totalItems = txs.length + savs.length + buds.length + subs.length + nots.length + lons.length;
    if (totalItems == 0) {
      debugPrint('AutoSync SAFEGUARD: Local data is empty (0 user records). Auto-sync blocked to protect cloud backup.');
      _hasPendingSync = false;
      return;
    }

    try {
      _isSyncing = true;
      debugPrint('AutoSync: Starting background backup...');

      final success = await driveService.backupData();

      if (success) {
        debugPrint('AutoSync: Backup successful.');
        _hasPendingSync = false;
      } else {
        debugPrint('AutoSync: Backup failed, will retry later.');
        _hasPendingSync = true;
      }
    } catch (e) {
      debugPrint('AutoSync Error: $e');
      _hasPendingSync = true;
    } finally {
      _isSyncing = false;
    }
  }

  void dispose() {
    _syncTimer?.cancel();
    _sharedSyncTimer?.cancel();
    _realtimeSharedSub?.cancel();
    _connectivitySubscription?.cancel();
  }
}
