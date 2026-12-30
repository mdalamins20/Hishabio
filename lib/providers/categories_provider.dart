import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/category_model.dart';
import 'package:uuid/uuid.dart';
import '../models/transaction.dart';
import 'profile_manager.dart';
import '../services/hive_helper.dart';

class CategoriesNotifier extends Notifier<List<CategoryModel>> {
  String get _boxName {
    final profileId = ref.read(profileManagerProvider).activeProfileId;
    return HiveHelper.getBoxName('categories', profileId);
  }

  @override
  List<CategoryModel> build() {
    final profileState = ref.watch(profileManagerProvider);
    if (!Hive.isBoxOpen(_boxName)) return [];
    final box = Hive.box<CategoryModel>(_boxName);
    if (box.isEmpty && !(profileState.activeProfile?.isReadOnlyViewer ?? false)) {
      Future.microtask(() => preseedDefaults());
    }
    return box.values.toList();
  }

  Future<void> addCategory(CategoryModel category) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<CategoryModel>(_boxName);
    await box.put(category.id, category);
    state = [
      ...state.where((cat) => cat.id != category.id),
      category,
    ];
  }

  Future<void> updateCategory(CategoryModel category) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<CategoryModel>(_boxName);
    await box.put(category.id, category);
    state = [
      for (final cat in state)
        if (cat.id == category.id) category else cat
    ];
  }

  Future<void> deleteCategory(String id) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<CategoryModel>(_boxName);
    await box.delete(id);
    state = state.where((cat) => cat.id != id).toList();
  }

  Future<void> preseedDefaults() async {
    if (ref.read(profileManagerProvider).activeProfile?.isReadOnlyViewer ?? false) return;
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<CategoryModel>(_boxName);
    if (box.isEmpty) {
      final defaults = [
        CategoryModel(id: 'cat_food', name: 'Food', iconCodePoint: 0xe532, colorValue: 0xFFFF9800, isIncome: false),
        CategoryModel(id: 'cat_transport', name: 'Transport', iconCodePoint: 0xe1d1, colorValue: 0xFF2196F3, isIncome: false),
        CategoryModel(id: 'cat_shopping', name: 'Shopping', iconCodePoint: 0xe569, colorValue: 0xFF9C27B0, isIncome: false),
        CategoryModel(id: 'cat_salary', name: 'Salary', iconCodePoint: 0xe415, colorValue: 0xFF4CAF50, isIncome: true),
      ];
      for (var cat in defaults) {
        await box.put(cat.id, cat);
      }
      state = defaults;
    }
  }

  Future<void> batchProcessCategories(List<Transaction> transactions) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<CategoryModel>(_boxName);
    final currentCategories = List<CategoryModel>.from(state);
    
    final Map<String, CategoryModel> newCategories = {};
    
    for (var tx in transactions) {
      final name = tx.category.trim();
      final lower = name.toLowerCase();
      if (lower.isEmpty) continue;
      
      final isIncome = tx.type == TransactionType.income;
      
      // Check if exists in state or newCategories map
      bool exists = currentCategories.any((c) => c.name.trim().toLowerCase() == lower && c.isIncome == isIncome) ||
                    newCategories.containsKey('${lower}_$isIncome');
                    
      if (!exists) {
        final newCategory = CategoryModel(
          id: const Uuid().v4(),
          name: name,
          iconCodePoint: 0xf2ba, // Default receipt_long icon
          colorValue: isIncome ? 0xFF4CAF50 : 0xFFF44336, // Green for income, Red for expense
          isIncome: isIncome,
        );
        newCategories['${lower}_$isIncome'] = newCategory;
        currentCategories.add(newCategory);
      }
    }
    
    if (newCategories.isNotEmpty) {
      final updatesMap = <String, CategoryModel>{};
      for (var cat in newCategories.values) {
        updatesMap[cat.id] = cat;
      }
      await box.putAll(updatesMap);
      state = currentCategories;
    }
  }
}

final categoriesProvider = NotifierProvider<CategoriesNotifier, List<CategoryModel>>(() {
  return CategoriesNotifier();
});
