import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'profile_manager.dart';
import '../services/hive_helper.dart';
import '../models/savings_goal.dart';
import 'dart:async';

final savingsGoalsProvider = NotifierProvider<SavingsGoalsNotifier, List<SavingsGoal>>(() {
  return SavingsGoalsNotifier();
});

class SavingsGoalsNotifier extends Notifier<List<SavingsGoal>> {

  StreamSubscription? _subscription;

  String get _boxName {
    final profileId = ref.read(profileManagerProvider).activeProfileId;
    return HiveHelper.getBoxName('savings_goals', profileId);
  }

  @override
  List<SavingsGoal> build() {
    ref.watch(profileManagerProvider);
    
    ref.onDispose(() => _subscription?.cancel());
    if (!Hive.isBoxOpen(_boxName)) return [];
    final box = Hive.box<SavingsGoal>(_boxName);
    _subscription = box.watch().listen((_) {
      if (Hive.isBoxOpen(_boxName)) {
        state = box.values.toList();
      }
    });
    
    return box.values.toList();
  }

  Future<void> addGoal(SavingsGoal goal) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<SavingsGoal>(_boxName);
    
    // Local first
    await box.put(goal.id, goal);
    state = box.values.toList();
  }

  Future<void> updateGoal(SavingsGoal goal) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<SavingsGoal>(_boxName);
    
    // Local first
    await box.put(goal.id, goal);
    state = box.values.toList();
  }

  Future<void> deleteGoal(String id) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<SavingsGoal>(_boxName);
    
    // Local first
    await box.delete(id);
    state = box.values.toList();
  }

  Future<void> addContribution(String id, double amount) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<SavingsGoal>(_boxName);
    final goal = box.get(id);
    if (goal != null) {
      final updatedGoal = goal.copyWith(currentAmount: goal.currentAmount + amount);
      await updateGoal(updatedGoal);
    }
  }
}
