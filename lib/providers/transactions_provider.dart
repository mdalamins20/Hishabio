import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/transaction.dart';

import '../services/transaction_service.dart';
import 'accounts_provider.dart';
import 'categories_provider.dart';
import 'profile_manager.dart';
import '../services/hive_helper.dart';

const String transactionsBox = 'transactions';

final transactionServiceProvider = Provider((ref) => TransactionService());

class TransactionsNotifier extends Notifier<List<Transaction>> {


  String get _boxName {
    final profileId = ref.read(profileManagerProvider).activeProfileId;
    return HiveHelper.getBoxName('transactions', profileId);
  }

  @override
  List<Transaction> build() {
    // Watch profile manager to rebuild when profile changes
    final profileState = ref.watch(profileManagerProvider);
    if (!Hive.isBoxOpen(_boxName)) return [];
    final box = Hive.box<Transaction>(_boxName);
    final transactions = box.values.toList()..sort((a, b) => b.date.compareTo(a.date));
    
    // Auto-sync missing categories from existing transactions (skip on read-only viewer profiles)
    if (!(profileState.activeProfile?.isReadOnlyViewer ?? false)) {
      Future.microtask(() {
        if (ref.read(categoriesProvider).isNotEmpty) {
          ref.read(categoriesProvider.notifier).batchProcessCategories(transactions);
        }
      });
    }

    return transactions;
  }
    


  Future<void> addTransaction(Transaction transaction, {String? accountId}) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<Transaction>(_boxName);

    // 1. Always save locally first (Optimistic UI)
    await box.put(transaction.id, transaction);
    state = box.values.toList()..sort((a, b) => b.date.compareTo(a.date));

    // Update account balance (match by exact accountId first, fallback to name)
    final accounts = ref.read(accountsProvider);
    Account? targetAccount;
    if (accountId != null && accountId.isNotEmpty) {
      for (final a in accounts) {
        if (a.id == accountId) {
          targetAccount = a;
          break;
        }
      }
    }
    if (targetAccount == null) {
      try {
        targetAccount = accounts.firstWhere(
          (a) => a.name.trim().toLowerCase() == transaction.account.trim().toLowerCase(),
        );
      } catch (e) {
        if (accounts.isNotEmpty) {
          targetAccount = accounts.length == 1 ? accounts.first : null;
        }
      }
    }

    if (targetAccount != null) {
      final double newBalance = transaction.type == TransactionType.income 
          ? targetAccount.balance + transaction.amount 
          : targetAccount.balance - transaction.amount;
          
      await ref.read(accountsProvider.notifier).updateBalance(targetAccount.id, newBalance);
    }

    ref.invalidate(analyticsTransactionsProvider);
  }

  Future<void> importTransactions(List<Transaction> transactions) async {
    if (transactions.isEmpty || !Hive.isBoxOpen(_boxName)) return;

    final box = Hive.box<Transaction>(_boxName);
    
    final Map<String, Transaction> txMap = {};
    for (var tx in transactions) {
      txMap[tx.id] = tx;
    }
    
    // Batch insert transactions
    await box.putAll(txMap);
    
    // Update State
    state = box.values.toList()..sort((a, b) => b.date.compareTo(a.date));
    
    // Batch create missing categories
    await ref.read(categoriesProvider.notifier).batchProcessCategories(transactions);
    
    // Batch update accounts and create missing ones
    await ref.read(accountsProvider.notifier).batchProcessTransactions(transactions);
    
    ref.invalidate(analyticsTransactionsProvider);
  }

  Future<bool> deleteTransaction(String id) async {
    if (!Hive.isBoxOpen(_boxName)) return false;
    final box = Hive.box<Transaction>(_boxName);
    
    final transaction = box.get(id);
    if (transaction == null) return false;

    final accounts = ref.read(accountsProvider);
    Account? targetAccount;
    bool balanceAdjusted = false;
    
    // Improved matching logic
    try {
      targetAccount = accounts.firstWhere(
        (a) => a.name.trim().toLowerCase() == transaction.account.trim().toLowerCase()
      );
    } catch (e) {
      if (accounts.isNotEmpty) {
        // Fallback to the first account if only one exists or as a last resort
        targetAccount = accounts.length == 1 ? accounts.first : null;
      }
    }

    if (targetAccount != null) {
      final double newBalance = transaction.type == TransactionType.income 
          ? targetAccount.balance - transaction.amount 
          : targetAccount.balance + transaction.amount;
          
      await ref.read(accountsProvider.notifier).updateBalance(targetAccount.id, newBalance);
      balanceAdjusted = true;
    }

    // Always delete records
    await box.delete(id);
    state = box.values.toList()..sort((a, b) => b.date.compareTo(a.date));

    ref.invalidate(analyticsTransactionsProvider);

    return balanceAdjusted;
  }

  Future<void> updateTransaction(Transaction oldTx, Transaction newTx) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<Transaction>(_boxName);

    // 1. Revert old transaction balance impact
    final accounts = ref.read(accountsProvider);
    Account? oldAccount;
    try {
      oldAccount = accounts.firstWhere(
        (a) => a.name.trim().toLowerCase() == oldTx.account.trim().toLowerCase(),
      );
    } catch (_) {}

    if (oldAccount != null) {
      final double revertedBalance = oldTx.type == TransactionType.income
          ? oldAccount.balance - oldTx.amount
          : oldAccount.balance + oldTx.amount;
      await ref.read(accountsProvider.notifier).updateBalance(oldAccount.id, revertedBalance);
    }

    // 2. Apply new transaction balance impact
    final updatedAccounts = ref.read(accountsProvider);
    Account? newAccount;
    try {
      newAccount = updatedAccounts.firstWhere(
        (a) => a.name.trim().toLowerCase() == newTx.account.trim().toLowerCase(),
      );
    } catch (_) {}

    if (newAccount != null) {
      final double newBalance = newTx.type == TransactionType.income
          ? newAccount.balance + newTx.amount
          : newAccount.balance - newTx.amount;
      await ref.read(accountsProvider.notifier).updateBalance(newAccount.id, newBalance);
    }

    // 3. Update transaction record
    await box.put(newTx.id, newTx);
    state = box.values.toList()..sort((a, b) => b.date.compareTo(a.date));

    ref.invalidate(analyticsTransactionsProvider);
  }
}

final transactionsProvider = NotifierProvider<TransactionsNotifier, List<Transaction>>(() {
  return TransactionsNotifier();
});

final totalIncomeProvider = Provider<double>((ref) {
  final transactions = ref.watch(transactionsProvider);
  return transactions
      .where((Transaction t) => t.type == TransactionType.income && !t.isTransfer)
      .fold(0.0, (double sum, Transaction item) => sum + item.amount);
});

final totalExpenseProvider = Provider<double>((ref) {
  final transactions = ref.watch(transactionsProvider);
  return transactions
      .where((Transaction t) => t.type == TransactionType.expense && !t.isTransfer)
      .fold(0.0, (double sum, Transaction item) => sum + item.amount);
});

final transactionsStreamProvider = Provider<AsyncValue<List<Transaction>>>((ref) {
  return AsyncValue.data(ref.watch(transactionsProvider));
});

// Filter state using Notifier (modern Riverpod pattern)
class DashboardFilterNotifier extends Notifier<String> {
  @override
  String build() => 'All';
  void setFilter(String filter) => state = filter;
}
final dashboardFilterProvider = NotifierProvider<DashboardFilterNotifier, String>(DashboardFilterNotifier.new);

class DashboardDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => DateTime.now();
  void setDate(DateTime date) => state = date;
}
final dashboardDateProvider = NotifierProvider<DashboardDateNotifier, DateTime>(DashboardDateNotifier.new);

class DashboardCustomRangeNotifier extends Notifier<DateTimeRange?> {
  @override
  DateTimeRange? build() => null;
  void setRange(DateTimeRange? range) => state = range;
}
final dashboardCustomRangeProvider = NotifierProvider<DashboardCustomRangeNotifier, DateTimeRange?>(DashboardCustomRangeNotifier.new);

// Optimized filtered transactions provider
final filteredTransactionsProvider = Provider<List<Transaction>>((ref) {
  final transactions = ref.watch(transactionsProvider);
  final filterType = ref.watch(dashboardFilterProvider);
  final selectedDate = ref.watch(dashboardDateProvider);
  final customRange = ref.watch(dashboardCustomRangeProvider);

  final filtered = transactions.where((t) {
    if (filterType == 'All') return true;
    if (filterType == 'Daily') {
      return t.date.year == selectedDate.year && 
             t.date.month == selectedDate.month && 
             t.date.day == selectedDate.day;
    }
    if (filterType == 'Monthly') {
      return t.date.year == selectedDate.year && 
             t.date.month == selectedDate.month;
    }
    if (filterType == 'Custom' && customRange != null) {
      return t.date.isAfter(customRange.start.subtract(const Duration(seconds: 1))) && 
             t.date.isBefore(customRange.end.add(const Duration(days: 1)));
    }
    return true;
  }).toList();
  
  return filtered..sort((a, b) => b.date.compareTo(a.date));
});

final analyticsTransactionsProvider = Provider.family<AsyncValue<List<Transaction>>, String?>((ref, profileId) {
  final activeProfileId = ref.watch(profileManagerProvider).activeProfileId;
  
  if (profileId == 'current' || profileId == activeProfileId) {
    final txs = ref.watch(transactionsProvider);
    return AsyncValue.data(txs);
  } else if (profileId == null || profileId == 'all') {
    final profileManager = ref.watch(profileManagerProvider);
    final allProfiles = profileManager.profiles;
    List<Transaction> allTransactions = [];
    
    for (var p in allProfiles) {
      if (p.id == activeProfileId) {
        allTransactions.addAll(ref.watch(transactionsProvider));
      } else {
        final boxName = HiveHelper.getBoxName('transactions', p.id);
        if (Hive.isBoxOpen(boxName)) {
          final box = Hive.box<Transaction>(boxName);
          allTransactions.addAll(box.values);
        }
      }
    }
    allTransactions.sort((a, b) => b.date.compareTo(a.date));
    return AsyncValue.data(allTransactions);
  } else {
    final boxName = HiveHelper.getBoxName('transactions', profileId);
    if (Hive.isBoxOpen(boxName)) {
      final box = Hive.box<Transaction>(boxName);
      final list = box.values.toList()..sort((a, b) => b.date.compareTo(a.date));
      return AsyncValue.data(list);
    }
    return const AsyncValue.data([]);
  }
});
