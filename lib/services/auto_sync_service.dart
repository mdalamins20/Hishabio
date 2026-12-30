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

  // Trigger instant shared sync when switching into a shared profile
  ref.listen(profileManagerProvider, (prev, next) {
    final prevId = prev?.activeProfileId;
    final nextProfile = next.activeProfile;
    if (nextProfile != null && nextProfile.isShared && prevId != nextProfile.id) {
      service.triggerSharedSync(immediate: true);
    }
  });

  ref.onDispose(service.dispose);
  return service;
});

class AutoSyncService {
  final Ref _ref;
  Timer? _syncTimer;
  Timer? _sharedSyncTimer;
  Timer? _sharedPollTimer;
  StreamSubscription? _connectivitySubscription;
  bool _isSyncing = false;
  bool _hasPendingSync = false;
  bool _isSharedSyncing = false;
  bool _hasPendingSharedSync = false;

  AutoSyncService(this._ref) {
    _initConnectivityListener();
    _startSharedProfilePolling();
    // Initial check on startup if active profile is already shared
    Future.microtask(() {
      final active = _ref.read(profileManagerProvider).activeProfile;
      if (active != null && active.isShared) {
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

  /// Lightweight (~200-byte) metadata poll every 25s when viewing a shared profile.
  void _startSharedProfilePolling() {
    _sharedPollTimer?.cancel();
    _sharedPollTimer = Timer.periodic(const Duration(seconds: 25), (_) async {
      if (_isSharedSyncing) return;
      final active = _ref.read(profileManagerProvider).activeProfile;
      if (active == null || !active.isShared) return;

      final conn = await Connectivity().checkConnectivity();
      if (conn.isEmpty || conn.first == ConnectivityResult.none) return;

      final sharedService = _ref.read(sharedProfileServiceProvider);
      final changed = await sharedService.hasRemoteChanges(active);
      if (changed) {
        await syncActiveSharedProfile(pushLocalChanges: true);
      }
    });
  }

  void triggerSharedSync({bool immediate = false}) {
    final active = _ref.read(profileManagerProvider).activeProfile;
    if (active == null || !active.isShared) return;

    _sharedSyncTimer?.cancel();
    _hasPendingSharedSync = true;

    if (immediate) {
      syncActiveSharedProfile(pushLocalChanges: true);
    } else {
      // Fast 2-second debounce so family members see updates almost immediately
      _sharedSyncTimer = Timer(const Duration(seconds: 2), () {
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
      return const SharedSyncResult(success: false, message: 'Google Drive not signed in.');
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
    // Cancel any existing timer to debounce the sync
    _syncTimer?.cancel();
    _hasPendingSync = true;

    if (immediate) {
      _performSync();
    } else {
      // Debounce for 10 seconds to allow multiple quick changes to batch together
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

    // SAFEGUARD 1: Check if auto-backup is enabled
    final autoBackupEnabled = _ref.read(autoBackupProvider);
    if (!autoBackupEnabled) {
      debugPrint('AutoSync: Auto-backup disabled in settings. Sync skipped.');
      _hasPendingSync = false;
      return;
    }

    // SAFEGUARD 2: Never allow an empty database to automatically overwrite cloud backup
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
    _sharedPollTimer?.cancel();
    _connectivitySubscription?.cancel();
  }
}
