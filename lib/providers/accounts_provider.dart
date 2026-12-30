import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';
import 'dart:async';
import 'profile_manager.dart';
import '../services/hive_helper.dart';
import '../models/transaction.dart';

const String accountsBox = 'accounts';

class Account {
  final String id;
  final String name;
  final double balance;
  final String color;
  final String type;
  final int sortOrder;

  Account({
    required this.id,
    required this.name,
    required this.balance,
    required this.color,
    required this.type,
    this.sortOrder = 0,
  });

  Account copyWith({
    String? id,
    String? name,
    double? balance,
    String? color,
    String? type,
    int? sortOrder,
  }) {
    return Account(
      id: id ?? this.id,
      name: name ?? this.name,
      balance: balance ?? this.balance,
      color: color ?? this.color,
      type: type ?? this.type,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'balance': balance,
    'color': color,
    'type': type,
    'sortOrder': sortOrder,
  };

  factory Account.fromMap(Map<dynamic, dynamic> map) {
    return Account(
      id: map['id'] ?? '',
      name: map['name'] ?? '',
      balance: (map['balance'] ?? 0).toDouble(),
      color: map['color'] ?? '#10B981',
      type: map['type'] ?? 'CASH',
      sortOrder: (map['sortOrder'] as num?)?.toInt() ?? 9999,
    );
  }
}

class AccountsNotifier extends Notifier<List<Account>> {
  String get _boxName {
    final profileId = ref.read(profileManagerProvider).activeProfileId;
    return HiveHelper.getBoxName('accounts', profileId);
  }

  @override
  List<Account> build() {
    ref.watch(profileManagerProvider);
            
    if (!Hive.isBoxOpen(_boxName)) {
      return [];
    }
    final box = Hive.box(_boxName);
    final accounts = box.values
        .map((e) => Account.fromMap(Map<String, dynamic>.from(e)))
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    
    if (accounts.isEmpty) {
      Future.microtask(() => _preseedOrSyncFromTransactions());
    }
    return accounts;
  }

  Future<void> _preseedOrSyncFromTransactions() async {
    if (ref.read(profileManagerProvider).activeProfile?.isReadOnlyViewer ?? false) return;
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box(_boxName);
    if (box.isNotEmpty) return;

    final profileId = ref.read(profileManagerProvider).activeProfileId;
    final txBoxName = HiveHelper.getBoxName('transactions', profileId);
    
    if (Hive.isBoxOpen(txBoxName)) {
      final txBox = Hive.box<Transaction>(txBoxName);
      final txList = txBox.values.toList();
      if (txList.isNotEmpty) {
        await batchProcessTransactions(txList);
        return;
      }
    }

    // Default "Cash" wallet with 0.0 balance
    final defaultAccount = Account(
      id: const Uuid().v4(),
      name: 'Cash',
      balance: 0.0,
      color: '#10B981',
      type: 'CASH',
      sortOrder: 0,
    );
    await box.put(defaultAccount.id, defaultAccount.toMap());
    state = [defaultAccount];
  }

  Future<void> addAccount(String name, double balance, String color, String type) async {
    final box = Hive.box(_boxName);
    final id = const Uuid().v4();
    final nextOrder = state.isEmpty
        ? 0
        : state.map((a) => a.sortOrder == 9999 ? state.length : a.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
    final newAccount = Account(
      id: id,
      name: name,
      balance: balance,
      color: color,
      type: type,
      sortOrder: nextOrder,
    );
    
    // Local first
    await box.put(id, newAccount.toMap());
    state = [...state, newAccount];
  }

  Future<void> reorderAccounts(int oldIndex, int newIndex) async {
    if (oldIndex == newIndex ||
        oldIndex < 0 ||
        newIndex < 0 ||
        oldIndex >= state.length ||
        newIndex >= state.length) {
      return;
    }

    final updatedList = List<Account>.from(state);
    final movedItem = updatedList.removeAt(oldIndex);
    updatedList.insert(newIndex, movedItem);

    final box = Hive.box(_boxName);
    final Map<String, dynamic> boxUpdates = {};
    final List<Account> reindexed = [];

    for (int i = 0; i < updatedList.length; i++) {
      final acc = updatedList[i].copyWith(sortOrder: i);
      reindexed.add(acc);
      boxUpdates[acc.id] = acc.toMap();
    }

    state = reindexed;
    await box.putAll(boxUpdates);
  }

  Future<void> updateBalance(String accountId, double newBalance) async {
    final box = Hive.box(_boxName);
    final accountMap = box.get(accountId);
    if (accountMap != null) {
      final updatedMap = Map<String, dynamic>.from(accountMap);
      updatedMap['balance'] = newBalance;
      
      // Local first
      await box.put(accountId, updatedMap);
      final updatedAccount = Account.fromMap(updatedMap);
      state = [
        for (final acc in state)
          if (acc.id == accountId) updatedAccount else acc
      ];
    }
  }

  Future<void> updateAccount(Account updatedAccount) async {
    final box = Hive.box(_boxName);
    await box.put(updatedAccount.id, updatedAccount.toMap());
    state = [
      for (final acc in state)
        if (acc.id == updatedAccount.id) updatedAccount else acc
    ];
  }

  Future<void> deleteAccount(String accountId) async {
    final box = Hive.box(_boxName);
    
    // Local first
    await box.delete(accountId);
    state = state.where((acc) => acc.id != accountId).toList();
  }

  Future<void> batchProcessTransactions(List<Transaction> transactions) async {
    final box = Hive.box(_boxName);
    final currentAccounts = List<Account>.from(state);
    
    final accountBalances = <String, double>{};
    final accountNames = <String, String>{};
    
    for (var tx in transactions) {
      final name = tx.account.trim();
      final lower = name.toLowerCase();
      if (lower.isEmpty) continue; // Skip if no account specified
      
      accountNames[lower] = name;
      final change = tx.type == TransactionType.income ? tx.amount : -tx.amount;
      accountBalances[lower] = (accountBalances[lower] ?? 0.0) + change;
    }

    if (accountBalances.isEmpty && currentAccounts.isEmpty) {
      final defaultAccount = Account(
        id: const Uuid().v4(),
        name: 'Cash',
        balance: 0.0,
        color: '#10B981',
        type: 'CASH',
      );
      await box.put(defaultAccount.id, defaultAccount.toMap());
      state = [defaultAccount];
      return;
    }
    
    final Map<String, dynamic> boxUpdates = {};
    bool updated = false;
    
    for (var lower in accountBalances.keys) {
      final originalName = accountNames[lower]!;
      final netChange = accountBalances[lower]!;
      
      Account? existing;
      try {
        existing = currentAccounts.firstWhere((a) => a.name.trim().toLowerCase() == lower);
      } catch (_) {
        existing = null;
      }
      
      if (existing != null) {
        final newBalance = existing.balance + netChange;
        final map = existing.toMap();
        map['balance'] = newBalance;
        boxUpdates[existing.id] = map;
        
        final index = currentAccounts.indexWhere((a) => a.id == existing!.id);
        currentAccounts[index] = Account.fromMap(map);
        updated = true;
      } else {
        final id = const Uuid().v4();
        final newAccount = Account(
          id: id, 
          name: originalName, 
          balance: netChange, 
          color: '#10B981', 
          type: 'CASH'
        );
        boxUpdates[id] = newAccount.toMap();
        currentAccounts.add(newAccount);
        updated = true;
      }
    }
    
    if (updated) {
      await box.putAll(boxUpdates);
      state = currentAccounts;
    }
  }
}

final accountsProvider = NotifierProvider<AccountsNotifier, List<Account>>(() {
  return AccountsNotifier();
});

final totalBalanceProvider = Provider<double>((ref) {
  final accounts = ref.watch(accountsProvider);
  return accounts.fold(0.0, (total, acc) => total + acc.balance);
});

final accountsStreamProvider = Provider<AsyncValue<List<Account>>>((ref) {
  return AsyncValue.data(ref.watch(accountsProvider));
});
