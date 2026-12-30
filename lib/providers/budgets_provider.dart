import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/budget_model.dart';
import 'dart:async';
import 'profile_manager.dart';
import '../services/hive_helper.dart';

class BudgetsNotifier extends Notifier<List<BudgetModel>> {
  String get _boxName {
    final profileId = ref.read(profileManagerProvider).activeProfileId;
    return HiveHelper.getBoxName('budgets', profileId);
  }

  @override
  List<BudgetModel> build() {
    ref.watch(profileManagerProvider);
    if (!Hive.isBoxOpen(_boxName)) return [];
    final box = Hive.box<BudgetModel>(_boxName);
    return box.values.toList();
  }

  Future<void> setBudget(BudgetModel budget) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<BudgetModel>(_boxName);
    
    // Local first
    await box.put(budget.id, budget);
    state = box.values.toList();
  }

  Future<void> deleteBudget(String id) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<BudgetModel>(_boxName);
    
    // Local first
    await box.delete(id);
    state = box.values.toList();
  }

  BudgetModel? getBudgetForCategory(String categoryId, int month, int year) {
    try {
      return state.firstWhere((b) => b.categoryId == categoryId && b.month == month && b.year == year);
    } catch (_) {
      return null;
    }
  }
}

final budgetsProvider = NotifierProvider<BudgetsNotifier, List<BudgetModel>>(() {
  return BudgetsNotifier();
});
