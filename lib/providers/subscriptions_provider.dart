import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/subscription.dart';
import '../services/notification_service.dart';

import '../providers/transactions_provider.dart';
import '../providers/accounts_provider.dart';
import '../models/transaction.dart';
import 'package:uuid/uuid.dart';
import 'dart:async';
import 'profile_manager.dart';
import '../services/hive_helper.dart';

final subscriptionsProvider = NotifierProvider<SubscriptionNotifier, List<Subscription>>(() {
  return SubscriptionNotifier();
});

class SubscriptionNotifier extends Notifier<List<Subscription>> {
  String get _boxName {
    final profileId = ref.read(profileManagerProvider).activeProfileId;
    return HiveHelper.getBoxName('subscriptions', profileId);
  }

  @override
  List<Subscription> build() {
    final profileState = ref.watch(profileManagerProvider);
    if (!Hive.isBoxOpen(_boxName)) return [];
    final subscriptions = Hive.box<Subscription>(_boxName).values.toList();
    if (!(profileState.activeProfile?.isReadOnlyViewer ?? false)) {
      Future.microtask(() => _processAutomaticRenewals(subscriptions));
    }
    return subscriptions;
  }

  Future<void> _processAutomaticRenewals(List<Subscription> subs) async {
    if (ref.read(profileManagerProvider).activeProfile?.isReadOnlyViewer ?? false) return;
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<Subscription>(_boxName);
    bool hasChanges = false;
    
    for (var sub in subs) {
      if (sub.nextRenewal.isBefore(DateTime.now()) && (sub.isActive ?? true)) {
        final accounts = ref.read(accountsProvider);
        if (accounts.isNotEmpty) {
           final account = sub.paymentAccountId != null 
               ? accounts.firstWhere((a) => a.id == sub.paymentAccountId, orElse: () => accounts.first) 
               : accounts.first;
               
           final transaction = Transaction(
             id: const Uuid().v4(),
             title: 'Auto-Renewal: ${sub.title}',
             amount: sub.amount,
             date: DateTime.now(),
             category: sub.category,
             type: TransactionType.expense,
             note: 'Automatic subscription renewal',
             account: account.name,
           );
           
           await ref.read(transactionsProvider.notifier).addTransaction(transaction);
           
           DateTime nextDate;
           if (sub.frequency.toLowerCase() == 'yearly') {
             int year = sub.nextRenewal.year + 1;
             int maxDay = DateTime(year, sub.nextRenewal.month + 1, 0).day;
             int day = sub.nextRenewal.day > maxDay ? maxDay : sub.nextRenewal.day;
             nextDate = DateTime(year, sub.nextRenewal.month, day);
           } else {
             int nextMonth = sub.nextRenewal.month + 1;
             int year = sub.nextRenewal.year;
             if (nextMonth > 12) {
               nextMonth = 1;
               year++;
             }
             int maxDay = DateTime(year, nextMonth + 1, 0).day;
             int day = sub.nextRenewal.day > maxDay ? maxDay : sub.nextRenewal.day;
             nextDate = DateTime(year, nextMonth, day);
           }
           
           final updatedSub = Subscription(
             id: sub.id,
             title: sub.title,
             amount: sub.amount,
             nextRenewal: nextDate,
             frequency: sub.frequency,
             category: sub.category,
             isActive: sub.isActive,
             paymentAccountId: sub.paymentAccountId,
           );
           
           await box.put(sub.id, updatedSub);
           hasChanges = true;
           
           NotificationService.showNotification(
             id: sub.id.hashCode + 1,
             title: 'Subscription Renewed!',
             body: 'Automatically deducted ${sub.amount} for ${sub.title}.',
           );
        }
      }
    }
    
    if (hasChanges) {
      state = box.values.toList();
    }
  }

  Future<void> addSubscription(Subscription subscription) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<Subscription>(_boxName);
    
    // Local first
    await box.put(subscription.id, subscription);
    state = box.values.toList();
    
    _scheduleReminder(subscription);
  }

  Future<void> deleteSubscription(String id) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<Subscription>(_boxName);
    
    // Local first
    await box.delete(id);
    state = state.where((s) => s.id != id).toList();
  }

  Future<void> toggleStatus(String id) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<Subscription>(_boxName);
    final sub = box.get(id);
    if (sub != null) {
      final updated = Subscription(
        id: sub.id,
        title: sub.title,
        amount: sub.amount,
        nextRenewal: sub.nextRenewal,
        frequency: sub.frequency,
        category: sub.category,
        isActive: !(sub.isActive ?? true),
        paymentAccountId: sub.paymentAccountId,
      );
      await box.put(id, updated);
      state = box.values.toList();
    }
  }

  void _scheduleReminder(Subscription sub) {
    final reminderDate = sub.nextRenewal.subtract(const Duration(days: 1));
    if (reminderDate.isAfter(DateTime.now())) {
      NotificationService.showNotification(
        id: sub.id.hashCode,
        title: 'Subscription Renewal Alert!',
        body: 'Your ${sub.title} subscription will renew tomorrow for ${sub.amount}.',
      );
    }
  }
}
