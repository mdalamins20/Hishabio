import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter/foundation.dart';
import '../models/expense_model.dart';
import '../models/transaction.dart';
import '../models/savings_goal.dart';
import '../models/subscription.dart';
import '../models/note_model.dart';
import '../models/category_model.dart';
import '../models/budget_model.dart';
import '../services/security_service.dart';

class HiveHelper {
  static String getBoxName(String baseName, String profileId) {
    if (profileId == 'default') return baseName;
    return '${baseName}_$profileId';
  }

  static Future<void> openProfileBoxes(String profileId) async {
    try {
      final encryptionCipher = await SecurityService.getEncryptionCipher();
      
      // Close existing boxes to prevent memory leaks if switching
      // Note: We avoid closing global boxes like settings.
      // For simplicity, we just open the new ones. Hive handles multiple opened boxes.

      await Hive.openBox<ExpenseModel>(getBoxName('expenses', profileId), encryptionCipher: encryptionCipher);
      await Hive.openBox<Transaction>(getBoxName('transactions', profileId), encryptionCipher: encryptionCipher);
      await Hive.openBox(getBoxName('accounts', profileId), encryptionCipher: encryptionCipher);
      await Hive.openBox(getBoxName('loans', profileId), encryptionCipher: encryptionCipher);
      await Hive.openBox<SavingsGoal>(getBoxName('savings_goals', profileId), encryptionCipher: encryptionCipher);
      await Hive.openBox<Subscription>(getBoxName('subscriptions', profileId), encryptionCipher: encryptionCipher);
      await Hive.openBox<NoteModel>(getBoxName('notes', profileId), encryptionCipher: encryptionCipher);
      await Hive.openBox<CategoryModel>(getBoxName('categories', profileId), encryptionCipher: encryptionCipher);
      await Hive.openBox<BudgetModel>(getBoxName('budgets', profileId), encryptionCipher: encryptionCipher);
      await Hive.openBox(getBoxName('split_bill_data', profileId), encryptionCipher: encryptionCipher);
      
    } catch (e) {
      debugPrint('Hive Box opening failed for profile $profileId: $e');
    }
  }
}
