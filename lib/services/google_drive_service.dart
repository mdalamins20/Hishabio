import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';

import '../providers/transactions_provider.dart';
import '../providers/savings_provider.dart';
import '../providers/budgets_provider.dart';
import '../providers/subscriptions_provider.dart';
import '../providers/notes_provider.dart';
import '../providers/loans_provider.dart';
import '../providers/split_bill_provider.dart';
import '../providers/accounts_provider.dart';
import '../providers/categories_provider.dart';

import '../models/transaction.dart';
import '../models/savings_goal.dart';
import '../models/budget_model.dart';
import '../models/subscription.dart';
import '../models/note_model.dart';
import '../models/loan.dart';
import '../models/category_model.dart';
import '../models/sync_log_model.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../services/hive_helper.dart';
import '../providers/profile_manager.dart';
import '../providers/sync_logs_provider.dart';

final googleDriveServiceProvider = Provider((ref) => GoogleDriveService(ref));

class GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _client = http.Client();

  GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _client.send(request..headers.addAll(_headers));
  }

  @override
  void close() {
    _client.close();
    super.close();
  }
}

class GoogleDriveService {
  final Ref _ref;
  String? lastError;

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    clientId: kIsWeb ? '647392620447-l7r9fp6698vkeftbf7gf1an5i7dk70mb.apps.googleusercontent.com' : null,
    serverClientId: kIsWeb ? null : '647392620447-fn3fhg5ijqh4q6i2a69ld7k21235lg9v.apps.googleusercontent.com',
    scopes: [
      drive.DriveApi.driveFileScope,
      drive.DriveApi.driveAppdataScope,
    ],
  );

  GoogleDriveService(this._ref);

  Future<GoogleSignInAccount?> signIn() async {
    lastError = null;
    try {
      final account = await _googleSignIn.signIn();
      if (account == null) {
        lastError = 'Sign-in cancelled by user.';
      }
      return account;
    } catch (e, stack) {
      debugPrint('Google Sign-In Error: $e\n$stack');
      lastError = e.toString();
      return null;
    }
  }

  Future<void> signOut() async {
    await _googleSignIn.signOut();
  }

  Future<GoogleSignInAccount?> get currentUser async {
    return _googleSignIn.currentUser ?? await _googleSignIn.signInSilently();
  }

  Future<drive.DriveApi?> _getDriveApi() async {
    final account = await currentUser;
    if (account == null) {
      lastError = 'No Google account is currently signed in.';
      return null;
    }

    try {
      final authHeaders = await account.authHeaders;
      final client = GoogleAuthClient(authHeaders);
      return drive.DriveApi(client);
    } catch (e) {
      lastError = 'Authentication header error: $e';
      return null;
    }
  }

  Future<bool> backupData({bool forceFullSync = false}) async {
    try {
      final driveApi = await _getDriveApi();
      if (driveApi == null) return false;

      final settingsBox = Hive.box('settings');
      final String? previousDataString = forceFullSync ? null : settingsBox.get('last_backup_cache');
      final Map<String, dynamic>? previousData = previousDataString != null ? jsonDecode(previousDataString) : null;

      final profiles = _ref.read(profileManagerProvider).profiles;
      final Map<String, dynamic> allProfilesData = {};
      final Map<String, List<String>> logDetails = {};
      
      List<String> getDelta(List<Map<String, dynamic>> current, List<dynamic>? previous, String Function(Map<String, dynamic>) getLabel) {
        if (previous == null || previous.isEmpty) return current.map(getLabel).toList();
        final previousSet = previous.map((e) => jsonEncode(e)).toSet();
        final List<String> delta = [];
        for (var item in current) {
          if (!previousSet.contains(jsonEncode(item))) {
            delta.add(getLabel(item));
          }
        }
        return delta;
      }
      
      logDetails['Profiles'] = profiles.map((p) => p.name).toList();

      for (var profile in profiles) {
        final pId = profile.id;
        final pName = profile.name;
        
        // Ensure boxes are open for this profile
        await HiveHelper.openProfileBoxes(pId);
        
        final txs = Hive.box<Transaction>(HiveHelper.getBoxName('transactions', pId)).values.toList();
        final savs = Hive.box<SavingsGoal>(HiveHelper.getBoxName('savings_goals', pId)).values.toList();
        final buds = Hive.box<BudgetModel>(HiveHelper.getBoxName('budgets', pId)).values.toList();
        final subs = Hive.box<Subscription>(HiveHelper.getBoxName('subscriptions', pId)).values.toList();
        final nots = Hive.box<NoteModel>(HiveHelper.getBoxName('notes', pId)).values.toList();
        final lons = Hive.box(HiveHelper.getBoxName('loans', pId)).values.map((e) => Loan.fromMap(Map<String, dynamic>.from(e))).toList();
        final accs = Hive.box(HiveHelper.getBoxName('accounts', pId)).values.map((e) => Account.fromMap(e)).toList();
        final cats = Hive.box<CategoryModel>(HiveHelper.getBoxName('categories', pId)).values.toList();
        
        final txsMaps = txs.map((e) => e.toMap()).toList();
        final savsMaps = savs.map((e) => e.toMap()).toList();
        final budsMaps = buds.map((e) => e.toJson()).toList();
        final subsMaps = subs.map((e) => e.toMap()).toList();
        final notsMaps = nots.map((e) => e.toJson()).toList();
        final lonsMaps = lons.map((e) => e.toMap()).toList();
        final accsMaps = accs.map((e) => e.toMap()).toList();
        final catsMaps = cats.map((e) => e.toJson()).toList();
        
        final splitMembers = (Hive.box(HiveHelper.getBoxName('split_bill_data', pId)).get('members', defaultValue: []) as List)
                .map((e) => Map<String, dynamic>.from(e)).toList();
        final splitExpenses = (Hive.box(HiveHelper.getBoxName('split_bill_data', pId)).get('expenses', defaultValue: []) as List)
                .map((e) => Map<String, dynamic>.from(e)).toList();

        final prevProfileData = previousData?['data']?[pId] as Map<String, dynamic>?;

        final newTxs = getDelta(txsMaps, prevProfileData?['transactions'] as List?, (m) => "${m['category'] ?? 'Category'}: ${m['amount']} (${m['title'] ?? 'Title'})");
        if (newTxs.isNotEmpty) logDetails['Transactions ($pName)'] = newTxs;

        final newSavs = getDelta(savsMaps, prevProfileData?['savings'] as List?, (m) => m['title']?.toString() ?? 'Savings');
        if (newSavs.isNotEmpty) logDetails['Savings ($pName)'] = newSavs;

        final newBuds = getDelta(budsMaps, prevProfileData?['budgets'] as List?, (m) => m['categoryId']?.toString() ?? 'Budget');
        if (newBuds.isNotEmpty) logDetails['Budgets ($pName)'] = newBuds;

        final newSubs = getDelta(subsMaps, prevProfileData?['subscriptions'] as List?, (m) => m['title']?.toString() ?? 'Subscription');
        if (newSubs.isNotEmpty) logDetails['Subscriptions ($pName)'] = newSubs;

        final newNots = getDelta(notsMaps, prevProfileData?['notes'] as List?, (m) => m['title']?.toString() ?? 'Note');
        if (newNots.isNotEmpty) logDetails['Notes ($pName)'] = newNots;

        final newLons = getDelta(lonsMaps, prevProfileData?['loans'] as List?, (m) => "${m['personName']} (${m['amount']})");
        if (newLons.isNotEmpty) logDetails['Loans ($pName)'] = newLons;

        final newAccs = getDelta(accsMaps, prevProfileData?['accounts'] as List?, (m) => m['name']?.toString() ?? 'Account');
        if (newAccs.isNotEmpty) logDetails['Accounts ($pName)'] = newAccs;

        final newCats = getDelta(catsMaps, prevProfileData?['categories'] as List?, (m) => m['name']?.toString() ?? 'Category');
        if (newCats.isNotEmpty) logDetails['Categories ($pName)'] = newCats;
        
        final newSplitExp = getDelta(splitExpenses, prevProfileData?['splitBill']?['expenses'] as List?, (m) => m['title']?.toString() ?? 'Expense');
        if (newSplitExp.isNotEmpty) logDetails['SplitBill Exp ($pName)'] = newSplitExp;

        allProfilesData[pId] = {
          "transactions": txsMaps,
          "savings": savsMaps,
          "budgets": budsMaps,
          "subscriptions": subsMaps,
          "notes": notsMaps,
          "loans": lonsMaps,
          "accounts": accsMaps,
          "categories": catsMaps,
          "splitBill": {
            "members": splitMembers,
            "expenses": splitExpenses,
          }
        };
      }

      final data = {
        "version": 2,
        "profiles": profiles.map((p) => p.toJson()).toList(),
        "data": allProfilesData,
      };

      int totalLocalRecords = 0;
      for (var pId in allProfilesData.keys) {
        final p = allProfilesData[pId] as Map<String, dynamic>;
        totalLocalRecords += (p['transactions'] as List? ?? []).length;
        totalLocalRecords += (p['savings'] as List? ?? []).length;
        totalLocalRecords += (p['budgets'] as List? ?? []).length;
        totalLocalRecords += (p['subscriptions'] as List? ?? []).length;
        totalLocalRecords += (p['notes'] as List? ?? []).length;
        totalLocalRecords += (p['loans'] as List? ?? []).length;
      }

      final List<int> bytes = await compute(_encodeJsonToBytes, data);
      final stream = Stream<List<int>>.fromIterable([bytes]);

      // Check if backup file already exists (search both current and legacy names)
      drive.FileList? fileList;
      try {
        fileList = await driveApi.files.list(
          q: "trashed = false and (name = 'hishabio_backup.json' or name = 'smartwallet_backup.json' or name = 'smart_wallet_backup.json')",
          spaces: 'drive',
          orderBy: 'modifiedTime desc',
          $fields: 'files(id, name)',
        );
      } catch (e) {
        debugPrint('Backup existing file search error: $e');
      }

      // CRITICAL DATA LOSS PREVENTION (ANTI-WIPE GUARD):
      // If local database has ZERO records and cloud already has an existing backup file,
      // NEVER overwrite the cloud backup! This prevents empty app state from wiping remote user data.
      if (totalLocalRecords == 0 && fileList != null && fileList.files != null && fileList.files!.isNotEmpty) {
        debugPrint('CRITICAL SAFEGUARD: Aborting backup. Local data has 0 records and cloud file exists. Overwrite blocked!');
        lastError = 'Backup prevented: Local database has no records. Cloud backup protected.';
        return false;
      }

      final media = drive.Media(stream, bytes.length, contentType: 'application/json');

      if (fileList != null && fileList.files != null && fileList.files!.isNotEmpty) {
        // Update existing file with permanent revision preservation
        final fileId = fileList.files!.first.id!;
        await driveApi.files.update(
          drive.File()..name = 'hishabio_backup.json',
          fileId,
          uploadMedia: media,
          keepRevisionForever: true,
        );
      } else {
        // Create new file
        final file = drive.File()
          ..name = 'hishabio_backup.json'
          ..mimeType = 'application/json';
        
        await driveApi.files.create(
          file,
          uploadMedia: media,
        );
      }

      // Update cache
      settingsBox.put('last_backup_cache', jsonEncode(data));

      // Only create a log if there are actual changes (Delta)
      if (logDetails.isNotEmpty) {
        final log = SyncLogModel(
          timestamp: DateTime.now(),
          operationType: 'Backup',
          isSuccess: true,
          details: logDetails,
        );
        await _ref.read(syncLogsProvider.notifier).addLog(log);
      }

      return true;
    } catch (e) {
      debugPrint('Backup Error: $e');
      final log = SyncLogModel(
        timestamp: DateTime.now(),
        operationType: 'Backup',
        isSuccess: false,
        details: {'Error': [e.toString()]},
      );
      await _ref.read(syncLogsProvider.notifier).addLog(log);
      return false;
    }
  }

  Future<Map<String, dynamic>?> downloadBackup() async {
    lastError = null;
    try {
      final driveApi = await _getDriveApi();
      if (driveApi == null) {
        lastError = 'Drive API access could not be initialized.';
        return null;
      }

      drive.FileList? fileList;

      // Queries to try
      final queryCandidates = [
        "trashed = false and (name = 'hishabio_backup.json' or name = 'smartwallet_backup.json' or name = 'smart_wallet_backup.json')",
        "trashed = false and (name contains 'backup' or name contains 'Backup') and (mimeType = 'application/json' or name contains '.json')",
      ];

      // 1. Search in Drive
      for (var query in queryCandidates) {
        try {
          final result = await driveApi.files.list(
            q: query,
            spaces: 'drive',
            orderBy: 'modifiedTime desc',
            $fields: 'files(id, name, modifiedTime, size)',
          );
          if (result.files != null && result.files!.isNotEmpty) {
            fileList = result;
            break;
          }
        } catch (e) {
          debugPrint('Drive space search query ($query) error: $e');
        }
      }

      // 2. Search in appDataFolder if not found in Drive
      if (fileList == null || fileList.files == null || fileList.files!.isEmpty) {
        for (var query in queryCandidates) {
          try {
            final result = await driveApi.files.list(
              q: query,
              spaces: 'appDataFolder',
              orderBy: 'modifiedTime desc',
              $fields: 'files(id, name, modifiedTime, size)',
            );
            if (result.files != null && result.files!.isNotEmpty) {
              fileList = result;
              break;
            }
          } catch (e) {
            debugPrint('appDataFolder space search error: $e');
          }
        }
      }

      if (fileList == null || fileList.files == null || fileList.files!.isEmpty) {
        lastError = 'No backup file found in Google Drive.';
        debugPrint('downloadBackup: No backup file found in drive or appDataFolder.');
        return null;
      }

      final targetFile = fileList.files!.first;
      debugPrint('Found backup file: ${targetFile.name} (id: ${targetFile.id}, modified: ${targetFile.modifiedTime})');

      final drive.Media media = await driveApi.files.get(
        targetFile.id!, 
        downloadOptions: drive.DownloadOptions.fullMedia
      ) as drive.Media;
      
      final List<int> bytes = [];
      await for (var chunk in media.stream) {
        bytes.addAll(chunk);
      }
      
      Map<String, dynamic>? bestData;
      int maxRecords = 0;

      if (bytes.isNotEmpty) {
        try {
          final data = await compute(_decodeBytesToJson, bytes);
          final recordCount = _countRecordsInJson(data);
          debugPrint('downloadBackup: Head file has $recordCount records.');
          if (recordCount > 0) {
            bestData = data;
            maxRecords = recordCount;
          }
        } catch (e) {
          debugPrint('Error decoding head backup file: $e');
        }
      }

      // Check Google Drive revisions to find the richest, most complete backup
      // (in case the head file was overwritten by an empty sync or was only partial)
      debugPrint('Checking Google Drive revision history for the richest complete backup...');
      try {
        final revList = await driveApi.revisions.list(
          targetFile.id!,
          $fields: 'revisions(id, modifiedTime, size)',
        );
        if (revList.revisions != null && revList.revisions!.isNotEmpty) {
          final sortedRevisions = revList.revisions!.reversed.toList();
          for (var rev in sortedRevisions) {
            if (rev.id == null) continue;
            try {
              final revMedia = await driveApi.revisions.get(
                targetFile.id!,
                rev.id!,
                downloadOptions: drive.DownloadOptions.fullMedia,
              ) as drive.Media;

              final List<int> revBytes = [];
              await for (var chunk in revMedia.stream) {
                revBytes.addAll(chunk);
              }
              if (revBytes.isNotEmpty) {
                final revData = await compute(_decodeBytesToJson, revBytes);
                final revCount = _countRecordsInJson(revData);
                debugPrint('Revision ${rev.id} (${rev.modifiedTime}) has $revCount records.');
                if (revCount > maxRecords) {
                  maxRecords = revCount;
                  bestData = revData;
                  debugPrint('Found richer backup with $maxRecords records in revision ${rev.id}!');
                }
              }
            } catch (revErr) {
              debugPrint('Error reading revision ${rev.id}: $revErr');
            }
          }
        }
      } catch (revListErr) {
        debugPrint('Revision search failed: $revListErr');
      }

      if (bestData != null) {
        debugPrint('downloadBackup: Returning best backup with $maxRecords total records.');
        return bestData;
      }

      if (bytes.isNotEmpty) {
        return await compute(_decodeBytesToJson, bytes);
      }

      lastError = 'Backup file is empty and no previous revision with data was found.';
      return null;
    } catch (e, stack) {
      debugPrint('Restore Download Error: $e\n$stack');
      lastError = 'Download error: $e';
      return null;
    }
  }

  int _countRecordsInJson(Map<String, dynamic> data) {
    int count = 0;
    try {
      if (data['version'] == 2 && data.containsKey('data') && data['data'] is Map) {
        final allProfilesData = data['data'] as Map;
        for (var pData in allProfilesData.values) {
          if (pData is Map) {
            count += (pData['transactions'] as List? ?? []).length;
            count += (pData['savings'] as List? ?? pData['savings_goals'] as List? ?? []).length;
            count += (pData['budgets'] as List? ?? []).length;
            count += (pData['subscriptions'] as List? ?? []).length;
            count += (pData['notes'] as List? ?? []).length;
            count += (pData['loans'] as List? ?? []).length;
            count += (pData['accounts'] as List? ?? pData['wallets'] as List? ?? []).length;
            count += (pData['categories'] as List? ?? []).length;
          }
        }
      } else {
        // Single profile or legacy
        count += (data['transactions'] as List? ?? []).length;
        count += (data['savings'] as List? ?? data['savings_goals'] as List? ?? []).length;
        count += (data['budgets'] as List? ?? []).length;
        count += (data['subscriptions'] as List? ?? []).length;
        count += (data['notes'] as List? ?? []).length;
        count += (data['loans'] as List? ?? []).length;
        count += (data['accounts'] as List? ?? data['wallets'] as List? ?? []).length;
        count += (data['categories'] as List? ?? []).length;
      }
    } catch (_) {}
    return count;
  }

  Future<bool> restoreDataFromJson(Map<String, dynamic> data) async {
    lastError = null;
    try {
      final Map<String, List<String>> logDetails = {};
      final profilesBox = Hive.box(appProfilesBox);
      
      if (data['version'] == 2 && data.containsKey('profiles') && data.containsKey('data')) {
        // Multi-profile format
        final profilesList = (data['profiles'] as List)
            .map((e) => ProfileInfo.fromJson(e as Map<dynamic, dynamic>))
            .toList();

        await profilesBox.put(profilesKey, profilesList.map((e) => e.toJson()).toList());
        if (profilesList.isNotEmpty) {
          await profilesBox.put(currentProfileKey, profilesList.first.id);
        }
        
        logDetails['Profiles'] = profilesList.map((e) => e.name).toList();
        
        // Restore each profile's data
        final allData = data['data'] as Map<String, dynamic>;
        for (var pId in allData.keys) {
          final pData = allData[pId] as Map<String, dynamic>;
          await _restoreSingleProfile(pData, pId, logDetails);
        }
      } else {
        // Old logic for backward compatibility (single profile or exported JSON)
        final currentProfiles = profilesBox.get(profilesKey) as List<dynamic>?;
        String activeProfileId = profilesBox.get(currentProfileKey, defaultValue: 'default');

        if (currentProfiles == null || currentProfiles.isEmpty) {
          final defaultProfile = ProfileInfo(
            id: activeProfileId,
            name: 'My Profile',
          );
          await profilesBox.put(profilesKey, [defaultProfile.toJson()]);
          await profilesBox.put(currentProfileKey, activeProfileId);
        }

        final pData = (data.containsKey('data') && data['data'] is Map)
            ? (data['data'] as Map<String, dynamic>)
            : data;

        await _restoreSingleProfile(pData, activeProfileId, logDetails);
      }

      // Reload profile notifier immediately
      await _ref.read(profileManagerProvider.notifier).reload();

      // Invalidate providers to force a UI refresh
      _ref.invalidate(profileManagerProvider);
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

      final log = SyncLogModel(
        timestamp: DateTime.now(),
        operationType: 'Restore',
        isSuccess: true,
        details: logDetails,
      );
      await _ref.read(syncLogsProvider.notifier).addLog(log);

      return true;
    } catch (e, stack) {
      debugPrint('Restore Data Parsing Error: $e\n$stack');
      lastError = 'Restore error: $e';
      final log = SyncLogModel(
        timestamp: DateTime.now(),
        operationType: 'Restore',
        isSuccess: false,
        details: {'Error': [e.toString()]},
      );
      await _ref.read(syncLogsProvider.notifier).addLog(log);
      return false;
    }
  }

  Future<void> _restoreSingleProfile(Map<String, dynamic> pData, String pId, Map<String, List<String>> logDetails) async {
    await HiveHelper.openProfileBoxes(pId);
    
    // 1. Transactions
    if (pData.containsKey('transactions') && pData['transactions'] is List) {
      try {
        final box = Hive.box<Transaction>(HiveHelper.getBoxName('transactions', pId));
        final Map<String, Transaction> map = {};
        for (var e in (pData['transactions'] as List)) {
          try {
            final m = Map<String, dynamic>.from(e as Map);
            final t = Transaction(
              id: m['id']?.toString() ?? '',
              title: m['title']?.toString() ?? 'Transaction',
              amount: (m['amount'] as num?)?.toDouble() ?? 0.0,
              date: m['date'] != null ? DateTime.tryParse(m['date'].toString()) ?? DateTime.now() : DateTime.now(),
              type: (m['type']?.toString().toLowerCase().contains('income') ?? false)
                  ? TransactionType.income
                  : TransactionType.expense,
              category: m['category']?.toString() ?? 'General',
              account: m['account']?.toString() ?? 'Cash',
              note: m['note']?.toString() ?? '',
            );
            map[t.id] = t;
          } catch (err) {
            debugPrint('Error parsing transaction: $err');
          }
        }
        await box.clear();
        await box.putAll(map);
        if (map.isNotEmpty) logDetails['Transactions ($pId)'] = map.values.map<String>((e) => "${e.account}: ${e.amount}").toList();
      } catch (err) {
        debugPrint('Transactions restore error: $err');
      }
    }

    // 2. Savings Goals
    final savingsData = pData['savings'] ?? pData['savings_goals'];
    if (savingsData != null && savingsData is List) {
      try {
        final box = Hive.box<SavingsGoal>(HiveHelper.getBoxName('savings_goals', pId));
        final Map<String, SavingsGoal> map = {};
        for (var e in savingsData) {
          try {
            final m = Map<String, dynamic>.from(e as Map);
            final s = SavingsGoal(
              id: m['id']?.toString(),
              title: m['title']?.toString() ?? 'Goal',
              targetAmount: (m['targetAmount'] as num?)?.toDouble() ?? 0.0,
              currentAmount: (m['currentAmount'] as num?)?.toDouble() ?? 0.0,
              categoryIcon: m['categoryIcon']?.toString() ?? 'savings',
              colorHex: (m['colorHex'] is int) ? m['colorHex'] as int : (int.tryParse(m['colorHex']?.toString() ?? '') ?? 0xFF2196F3),
              deadline: m['deadline'] != null ? DateTime.tryParse(m['deadline'].toString()) : null,
              createdAt: m['createdAt'] != null ? DateTime.tryParse(m['createdAt'].toString()) : null,
            );
            map[s.id] = s;
          } catch (err) {
            debugPrint('Error parsing savings goal: $err');
          }
        }
        await box.clear();
        await box.putAll(map);
        if (map.isNotEmpty) logDetails['Savings ($pId)'] = map.values.map<String>((e) => e.title).toList();
      } catch (err) {
        debugPrint('Savings restore error: $err');
      }
    }

    // 3. Budgets
    if (pData.containsKey('budgets') && pData['budgets'] is List) {
      try {
        final box = Hive.box<BudgetModel>(HiveHelper.getBoxName('budgets', pId));
        final Map<String, BudgetModel> map = {};
        for (var e in (pData['budgets'] as List)) {
          try {
            final m = Map<String, dynamic>.from(e as Map);
            final b = BudgetModel(
              id: m['id']?.toString(),
              categoryId: m['categoryId']?.toString() ?? '',
              limitAmount: (m['limitAmount'] as num?)?.toDouble() ?? 0.0,
              month: (m['month'] as num?)?.toInt() ?? DateTime.now().month,
              year: (m['year'] as num?)?.toInt() ?? DateTime.now().year,
            );
            map[b.id] = b;
          } catch (err) {
            debugPrint('Error parsing budget: $err');
          }
        }
        await box.clear();
        await box.putAll(map);
        if (map.isNotEmpty) logDetails['Budgets ($pId)'] = map.values.map<String>((e) => e.categoryId).toList();
      } catch (err) {
        debugPrint('Budgets restore error: $err');
      }
    }

    // 4. Subscriptions
    if (pData.containsKey('subscriptions') && pData['subscriptions'] is List) {
      try {
        final box = Hive.box<Subscription>(HiveHelper.getBoxName('subscriptions', pId));
        final Map<String, Subscription> map = {};
        for (var e in (pData['subscriptions'] as List)) {
          try {
            final m = Map<String, dynamic>.from(e as Map);
            final s = Subscription(
              id: m['id']?.toString() ?? '',
              title: m['title']?.toString() ?? 'Subscription',
              amount: (m['amount'] as num?)?.toDouble() ?? 0.0,
              nextRenewal: m['nextRenewal'] != null ? DateTime.tryParse(m['nextRenewal'].toString()) ?? DateTime.now() : DateTime.now(),
              frequency: m['frequency']?.toString() ?? 'Monthly',
              category: m['category']?.toString() ?? 'Entertainment',
              isActive: m['isActive'] as bool? ?? true,
              paymentAccountId: m['paymentAccountId']?.toString(),
            );
            map[s.id] = s;
          } catch (err) {
            debugPrint('Error parsing subscription: $err');
          }
        }
        await box.clear();
        await box.putAll(map);
        if (map.isNotEmpty) logDetails['Subscriptions ($pId)'] = map.values.map<String>((e) => e.title).toList();
      } catch (err) {
        debugPrint('Subscriptions restore error: $err');
      }
    }

    // 5. Notes
    if (pData.containsKey('notes') && pData['notes'] is List) {
      try {
        final box = Hive.box<NoteModel>(HiveHelper.getBoxName('notes', pId));
        final Map<String, NoteModel> map = {};
        for (var e in (pData['notes'] as List)) {
          try {
            final m = Map<String, dynamic>.from(e as Map);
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
            map[n.id] = n;
          } catch (err) {
            debugPrint('Error parsing note: $err');
          }
        }
        await box.clear();
        await box.putAll(map);
        if (map.isNotEmpty) logDetails['Notes ($pId)'] = map.values.map<String>((e) => e.title).toList();
      } catch (err) {
        debugPrint('Notes restore error: $err');
      }
    }

    // 6. Loans
    if (pData.containsKey('loans') && pData['loans'] is List) {
      try {
        final box = Hive.box(HiveHelper.getBoxName('loans', pId));
        final Map<String, dynamic> map = {};
        for (var e in (pData['loans'] as List)) {
          try {
            final m = Map<String, dynamic>.from(e as Map);
            final l = Loan(
              id: m['id']?.toString() ?? '',
              personName: m['personName']?.toString() ?? 'Unknown',
              personPhone: m['personPhone']?.toString() ?? '',
              amount: (m['amount'] as num?)?.toDouble() ?? 0.0,
              dueDate: m['dueDate'] != null ? DateTime.tryParse(m['dueDate'].toString()) ?? DateTime.now() : DateTime.now(),
              type: (m['type']?.toString().toUpperCase() == 'LENT') ? LoanType.lent : LoanType.borrowed,
              isPaid: m['isPaid'] == true,
              accountId: m['accountId']?.toString(),
              note: m['note']?.toString(),
            );
            map[l.id] = l.toMap();
          } catch (err) {
            debugPrint('Error parsing loan: $err');
          }
        }
        await box.clear();
        await box.putAll(map);
        if (map.isNotEmpty) logDetails['Loans ($pId)'] = map.values.map<String>((e) => "${e['personName']} (${e['amount']})").toList();
      } catch (err) {
        debugPrint('Loans restore error: $err');
      }
    }

    // 7. Accounts / Wallets
    final accountsData = pData['accounts'] ?? pData['wallets'];
    final accBox = Hive.box(HiveHelper.getBoxName('accounts', pId));
    final Map<String, dynamic> accMap = {};
    if (accountsData != null && accountsData is List && accountsData.isNotEmpty) {
      try {
        for (var e in accountsData) {
          try {
            final m = Map<String, dynamic>.from(e as Map);
            final a = Account(
              id: m['id']?.toString() ?? '',
              name: m['name']?.toString() ?? 'Account',
              balance: (m['balance'] as num?)?.toDouble() ?? 0.0,
              color: m['color']?.toString() ?? '#10B981',
              type: m['type']?.toString() ?? 'CASH',
            );
            accMap[a.id] = a.toMap();
          } catch (err) {
            debugPrint('Error parsing account: $err');
          }
        }
        await accBox.clear();
        await accBox.putAll(accMap);
        if (accMap.isNotEmpty) logDetails['Accounts ($pId)'] = accMap.values.map<String>((e) => e['name']?.toString() ?? 'Account').toList();
      } catch (err) {
        debugPrint('Accounts restore error: $err');
      }
    }
    
    // If accounts was empty in backup, automatically reconstruct accounts and compute balances from transactions!
    if (accMap.isEmpty) {
      try {
        final txBox = Hive.box<Transaction>(HiveHelper.getBoxName('transactions', pId));
        final txList = txBox.values.toList();
        if (txList.isNotEmpty) {
          debugPrint('Accounts empty in backup. Auto-generating accounts from transactions...');
          final accountBalances = <String, double>{};
          final accountNames = <String, String>{};
          for (var tx in txList) {
            final name = tx.account.trim();
            final lower = name.toLowerCase();
            if (lower.isEmpty) continue;
            accountNames[lower] = name;
            final change = tx.type == TransactionType.income ? tx.amount : -tx.amount;
            accountBalances[lower] = (accountBalances[lower] ?? 0.0) + change;
          }
          final Map<String, dynamic> generatedAccs = {};
          for (var entry in accountBalances.entries) {
            final origName = accountNames[entry.key]!;
            final id = const Uuid().v4();
            final acc = Account(
              id: id,
              name: origName,
              balance: entry.value,
              color: '#10B981',
              type: 'CASH',
            );
            generatedAccs[id] = acc.toMap();
          }
          if (generatedAccs.isNotEmpty) {
            await accBox.clear();
            await accBox.putAll(generatedAccs);
            logDetails['Auto Accounts ($pId)'] = generatedAccs.values.map<String>((e) => "${e['name']}: ${e['balance']}").toList();
          }
        } else {
          // If no transactions either, create a default Cash account
          final id = const Uuid().v4();
          final defaultAcc = Account(
            id: id,
            name: 'Cash',
            balance: 0.0,
            color: '#10B981',
            type: 'CASH',
          );
          await accBox.put(id, defaultAcc.toMap());
        }
      } catch (err) {
        debugPrint('Auto-generating accounts error: $err');
      }
    }

    // 8. Categories
    final catBox = Hive.box<CategoryModel>(HiveHelper.getBoxName('categories', pId));
    final Map<String, CategoryModel> catMap = {};
    if (pData.containsKey('categories') && pData['categories'] is List && (pData['categories'] as List).isNotEmpty) {
      try {
        for (var e in (pData['categories'] as List)) {
          try {
            final m = Map<String, dynamic>.from(e as Map);
            final c = CategoryModel(
              id: m['id']?.toString() ?? '',
              name: m['name']?.toString() ?? 'Category',
              iconCodePoint: (m['iconCodePoint'] as num?)?.toInt() ?? 0xe532,
              colorValue: (m['colorValue'] as num?)?.toInt() ?? 0xFFFF9800,
              isIncome: m['isIncome'] == true,
            );
            catMap[c.id] = c;
          } catch (err) {
            debugPrint('Error parsing category: $err');
          }
        }
        await catBox.clear();
        await catBox.putAll(catMap);
        if (catMap.isNotEmpty) logDetails['Categories ($pId)'] = catMap.values.map<String>((e) => e.name).toList();
      } catch (err) {
        debugPrint('Categories restore error: $err');
      }
    }
    
    // If categories was empty, preseed defaults and sync from transactions!
    if (catMap.isEmpty) {
      try {
        final defaults = [
          CategoryModel(id: 'cat_food', name: 'Food', iconCodePoint: 0xe532, colorValue: 0xFFFF9800, isIncome: false),
          CategoryModel(id: 'cat_transport', name: 'Transport', iconCodePoint: 0xe1d1, colorValue: 0xFF2196F3, isIncome: false),
          CategoryModel(id: 'cat_shopping', name: 'Shopping', iconCodePoint: 0xe569, colorValue: 0xFF9C27B0, isIncome: false),
          CategoryModel(id: 'cat_salary', name: 'Salary', iconCodePoint: 0xe415, colorValue: 0xFF4CAF50, isIncome: true),
        ];
        for (var cat in defaults) {
          await catBox.put(cat.id, cat);
          catMap[cat.id] = cat;
        }

        final txBox = Hive.box<Transaction>(HiveHelper.getBoxName('transactions', pId));
        final txList = txBox.values.toList();
        for (var tx in txList) {
          final name = tx.category.trim();
          final lower = name.toLowerCase();
          if (lower.isEmpty) continue;
          final isIncome = tx.type == TransactionType.income;
          bool exists = catMap.values.any((c) => c.name.trim().toLowerCase() == lower && c.isIncome == isIncome);
          if (!exists) {
            final newId = const Uuid().v4();
            final newCat = CategoryModel(
              id: newId,
              name: name,
              iconCodePoint: isIncome ? 0xe415 : 0xe532,
              colorValue: isIncome ? 0xFF4CAF50 : 0xFF2196F3,
              isIncome: isIncome,
            );
            await catBox.put(newId, newCat);
            catMap[newId] = newCat;
          }
        }
      } catch (err) {
        debugPrint('Categories preseed error: $err');
      }
    }

    // 9. Split Bill
    final splitData = pData['splitBill'] ?? pData['split_bill'];
    if (splitData != null && splitData is Map) {
      try {
        final mData = Map<String, dynamic>.from(splitData);
        final members = (mData['members'] as List?) ?? [];
        final expenses = (mData['expenses'] as List?) ?? [];
        
        final box = Hive.box(HiveHelper.getBoxName('split_bill_data', pId));
        await box.put('members', members);
        await box.put('expenses', expenses);
        if (expenses.isNotEmpty) logDetails['SplitBill Expenses ($pId)'] = expenses.map<String>((e) => e['title']?.toString() ?? 'Expense').toList();
      } catch (err) {
        debugPrint('SplitBill restore error: $err');
      }
    }
  }
}

// Top-level functions for background isolate processing to prevent UI jank
List<int> _encodeJsonToBytes(Map<String, dynamic> data) {
  final jsonString = jsonEncode(data);
  return utf8.encode(jsonString);
}

Map<String, dynamic> _decodeBytesToJson(List<int> bytes) {
  final jsonString = utf8.decode(bytes);
  return jsonDecode(jsonString) as Map<String, dynamic>;
}
