import 'dart:convert';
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
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    clientId: '647392620447-l7r9fp6698vkeftbf7gf1an5i7dk70mb.apps.googleusercontent.com',
    scopes: kIsWeb ? [] : [drive.DriveApi.driveFileScope],
  );

  GoogleDriveService(this._ref);

  Future<GoogleSignInAccount?> signIn() async {
    try {
      final account = await _googleSignIn.signIn();
      if (account != null && kIsWeb) {
        final canAccess = await _googleSignIn.canAccessScopes([drive.DriveApi.driveFileScope]);
        if (!canAccess) {
          final granted = await _googleSignIn.requestScopes([drive.DriveApi.driveFileScope]);
          if (!granted) {
            return null;
          }
        }
      }
      return account;
    } catch (e) {
      debugPrint('Google Sign-In Error: $e');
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
    if (account == null) return null;

    if (kIsWeb) {
      final canAccess = await _googleSignIn.canAccessScopes([drive.DriveApi.driveFileScope]);
      if (!canAccess) {
        final granted = await _googleSignIn.requestScopes([drive.DriveApi.driveFileScope]);
        if (!granted) return null;
      }
    }

    final authHeaders = await account.authHeaders;
    final client = GoogleAuthClient(authHeaders);
    return drive.DriveApi(client);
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

      final List<int> bytes = await compute(_encodeJsonToBytes, data);
      final stream = Stream<List<int>>.fromIterable([bytes]);

      // Check if backup file already exists
      final fileList = await driveApi.files.list(
        q: "name = 'hishabio_backup.json' and trashed = false",
        spaces: 'drive',
      );

      final media = drive.Media(stream, bytes.length, contentType: 'application/json');

      if (fileList.files != null && fileList.files!.isNotEmpty) {
        // Update existing file
        final fileId = fileList.files!.first.id!;
        await driveApi.files.update(
          drive.File(),
          fileId,
          uploadMedia: media,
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

      // If nothing changed, we can skip logging, but since Google Drive overwrites, we still upload the latest.
      // Wait, if we want, we can skip upload entirely to save bandwidth! But the user just wanted log delta.
      // Let's still upload because Drive sync doesn't hurt.
      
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
    try {
      final driveApi = await _getDriveApi();
      if (driveApi == null) return null;

      final fileList = await driveApi.files.list(
        q: "name = 'hishabio_backup.json' and trashed = false",
        spaces: 'drive',
      );

      if (fileList.files == null || fileList.files!.isEmpty) {
        return null;
      }

      final fileId = fileList.files!.first.id!;
      final drive.Media media = await driveApi.files.get(fileId, downloadOptions: drive.DownloadOptions.fullMedia) as drive.Media;
      
      final List<int> bytes = [];
      await for (var chunk in media.stream) {
        bytes.addAll(chunk);
      }
      
      return await compute(_decodeBytesToJson, bytes);
    } catch (e) {
      debugPrint('Restore Error: $e');
      return null;
    }
  }

  Future<bool> restoreDataFromJson(Map<String, dynamic> data) async {
    try {
      final Map<String, List<String>> logDetails = {};
      
      if (data['version'] == 2 && data.containsKey('profiles') && data.containsKey('data')) {
        // Restore profiles metadata
        final profilesList = (data['profiles'] as List).map((e) => ProfileInfo.fromJson(e)).toList();
        final profilesBox = Hive.box('app_profiles');
        await profilesBox.put('all_profiles', profilesList.map((e) => e.toJson()).toList());
        if (profilesList.isNotEmpty) {
          await profilesBox.put('current_profile_id', profilesList.first.id);
        }
        
        logDetails['Profiles'] = profilesList.map((e) => e.name).toList();
        
        // Restore each profile's data
        final allData = data['data'] as Map<String, dynamic>;
        for (var pId in allData.keys) {
          final pData = allData[pId] as Map<String, dynamic>;
          await _restoreSingleProfile(pData, pId, logDetails);
        }
      } else {
        // Old logic for backward compatibility (single profile)
        final profileId = _ref.read(profileManagerProvider).activeProfileId;
        await _restoreSingleProfile(data, profileId, logDetails);
      }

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
    } catch (e) {
      debugPrint('Restore Data Parsing Error: $e');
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
    
    if (pData.containsKey('transactions')) {
      final box = Hive.box<Transaction>(HiveHelper.getBoxName('transactions', pId));
      final Map<String, Transaction> map = {};
      for (var e in pData['transactions']) {
         final t = Transaction.fromMap(Map<String, dynamic>.from(e));
         map[t.id] = t;
      }
      await box.clear();
      await box.putAll(map);
      if (map.isNotEmpty) logDetails['Transactions ($pId)'] = map.values.map<String>((e) => "${e.account}: ${e.amount}").toList();
    }

    if (pData.containsKey('savings')) {
      final box = Hive.box<SavingsGoal>(HiveHelper.getBoxName('savings_goals', pId));
      final Map<String, SavingsGoal> map = {};
      for (var e in pData['savings']) {
         final s = SavingsGoal.fromMap(Map<String, dynamic>.from(e));
         map[s.id] = s;
      }
      await box.clear();
      await box.putAll(map);
      if (map.isNotEmpty) logDetails['Savings ($pId)'] = map.values.map<String>((e) => e.title).toList();
    }

    if (pData.containsKey('budgets')) {
      final box = Hive.box<BudgetModel>(HiveHelper.getBoxName('budgets', pId));
      final Map<String, BudgetModel> map = {};
      for (var e in pData['budgets']) {
         final b = BudgetModel.fromJson(Map<String, dynamic>.from(e));
         map[b.id] = b;
      }
      await box.clear();
      await box.putAll(map);
      if (map.isNotEmpty) logDetails['Budgets ($pId)'] = map.values.map<String>((e) => e.categoryId).toList();
    }

    if (pData.containsKey('subscriptions')) {
      final box = Hive.box<Subscription>(HiveHelper.getBoxName('subscriptions', pId));
      final Map<String, Subscription> map = {};
      for (var e in pData['subscriptions']) {
         final s = Subscription.fromMap(Map<String, dynamic>.from(e));
         map[s.id] = s;
      }
      await box.clear();
      await box.putAll(map);
      if (map.isNotEmpty) logDetails['Subscriptions ($pId)'] = map.values.map<String>((e) => e.title).toList();
    }

    if (pData.containsKey('notes')) {
      final box = Hive.box<NoteModel>(HiveHelper.getBoxName('notes', pId));
      final Map<String, NoteModel> map = {};
      for (var e in pData['notes']) {
         final n = NoteModel.fromJson(Map<String, dynamic>.from(e));
         map[n.id] = n;
      }
      await box.clear();
      await box.putAll(map);
      if (map.isNotEmpty) logDetails['Notes ($pId)'] = map.values.map<String>((e) => e.title).toList();
    }

    if (pData.containsKey('loans')) {
      final box = Hive.box(HiveHelper.getBoxName('loans', pId));
      final Map<String, Loan> map = {};
      for (var e in pData['loans']) {
         final l = Loan.fromMap(Map<String, dynamic>.from(e));
         map[l.id] = l;
      }
      await box.clear();
      await box.putAll(map);
      if (map.isNotEmpty) logDetails['Loans ($pId)'] = map.values.map<String>((e) => "${e.personName} (${e.amount})").toList();
    }

    if (pData.containsKey('accounts')) {
      final box = Hive.box(HiveHelper.getBoxName('accounts', pId));
      final Map<String, dynamic> map = {};
      for (var e in pData['accounts']) {
         final a = Account.fromMap(e);
         map[a.id] = a.toMap();
      }
      await box.clear();
      await box.putAll(map);
      if (map.isNotEmpty) logDetails['Accounts ($pId)'] = map.values.map<String>((e) => e['name']?.toString() ?? 'Account').toList();
    }

    if (pData.containsKey('categories')) {
      final box = Hive.box<CategoryModel>(HiveHelper.getBoxName('categories', pId));
      final Map<String, CategoryModel> map = {};
      for (var e in pData['categories']) {
         final c = CategoryModel.fromJson(Map<String, dynamic>.from(e));
         map[c.id] = c;
      }
      await box.clear();
      await box.putAll(map);
      if (map.isNotEmpty) logDetails['Categories ($pId)'] = map.values.map<String>((e) => e.name).toList();
    }

    if (pData.containsKey('splitBill')) {
      final splitData = pData['splitBill'] as Map<String, dynamic>;
      final members = (splitData['members'] as List?) ?? [];
      final expenses = (splitData['expenses'] as List?) ?? [];
      
      final box = Hive.box(HiveHelper.getBoxName('split_bill_data', pId));
      await box.put('members', members);
      await box.put('expenses', expenses);
      if (expenses.isNotEmpty) logDetails['SplitBill Expenses ($pId)'] = expenses.map<String>((e) => e['title']?.toString() ?? 'Expense').toList();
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
