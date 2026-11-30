import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'google_drive_service.dart';
import 'package:flutter/foundation.dart';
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

final autoSyncProvider = Provider<AutoSyncService>((ref) {
  final service = AutoSyncService(ref);
  
  // Listen to all user-generated data providers
  ref.listen(transactionsProvider, (_, _) => service.triggerSync());
  ref.listen(savingsGoalsProvider, (_, _) => service.triggerSync());
  ref.listen(budgetsProvider, (_, _) => service.triggerSync());
  ref.listen(subscriptionsProvider, (_, _) => service.triggerSync());
  ref.listen(notesProvider, (_, _) => service.triggerSync());
  ref.listen(loansProvider, (_, _) => service.triggerSync());
  ref.listen(accountsProvider, (_, _) => service.triggerSync());
  ref.listen(categoriesProvider, (_, _) => service.triggerSync());
  ref.listen(splitBillProvider, (_, _) => service.triggerSync());
  
  return service;
});

class AutoSyncService {
  final Ref _ref;
  Timer? _syncTimer;
  StreamSubscription? _connectivitySubscription;
  bool _isSyncing = false;
  bool _hasPendingSync = false;

  AutoSyncService(this._ref) {
    _initConnectivityListener();
  }

  void _initConnectivityListener() {
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((List<ConnectivityResult> results) {
      if (results.isNotEmpty && results.first != ConnectivityResult.none) {
        if (_hasPendingSync) {
          debugPrint('AutoSync: Device came online, triggering pending sync...');
          triggerSync(immediate: true);
        }
      }
    });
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
      // If already syncing, wait and retry later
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
      _hasPendingSync = false; // Cannot sync if not connected
      return;
    }

    // SAFEGUARD 1: Check if auto-backup is enabled
    final autoBackupEnabled = _ref.read(autoBackupProvider);
    if (!autoBackupEnabled) {
      debugPrint('AutoSync: Auto-backup disabled in settings. Sync skipped.');
      _hasPendingSync = false;
      return;
    }

    // SAFEGUARD 2: Check if local database actually has any records before auto-syncing!
    // Never allow an empty database to automatically trigger cloud backup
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
    _connectivitySubscription?.cancel();
  }
}
