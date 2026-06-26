import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../models/transaction.dart' as model;
import '../../providers/settings_provider.dart';
import '../../providers/general_settings_provider.dart';
import '../../providers/categories_provider.dart';
import '../../providers/budgets_provider.dart';
import '../../providers/transactions_provider.dart';
import '../../providers/accounts_provider.dart';
import '../../services/notification_service.dart';
import '../../models/category_model.dart';
import '../../models/budget_model.dart';

import '../settings/category_management_screen.dart';

class AddTransactionScreen extends ConsumerStatefulWidget {
  const AddTransactionScreen({super.key});

  @override
  ConsumerState<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends ConsumerState<AddTransactionScreen> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  String? _selectedCategoryId;
  String? _selectedAccountId;
  String? _selectedAccountName;
  late model.TransactionType _type = model.TransactionType.expense;
  bool _isInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map<String, dynamic>) {
        _type = args['type'] as model.TransactionType? ?? model.TransactionType.expense;
        final amountArg = args['amount']?.toString() ?? '';
        if (amountArg.isNotEmpty && amountArg != '0') {
          _amountController.text = amountArg;
        }
        _noteController.text = args['title'] ?? '';
      } else if (args != null) {
        _type = args == 'Income' ? model.TransactionType.income : model.TransactionType.expense;
      }
      _isInitialized = true;
    }
  }

  Future<void> _saveTransaction() async {
    final amount = double.tryParse(_amountController.text.replaceAll(',', '')) ?? 0;

    if (amount <= 0) {
      _showError('Please enter a valid amount');
      return;
    }

    if (_selectedAccountId == null || _selectedAccountName == null) {
      _showError('Please select an account');
      return;
    }

    if (_selectedCategoryId == null) {
      _showError('Please select a category');
      return;
    }

    try {
      final categories = ref.read(categoriesProvider);
      final selectedCategory = categories.firstWhere((c) => c.id == _selectedCategoryId);

      final title = _noteController.text.trim().isNotEmpty ? _noteController.text.trim() : selectedCategory.name;

      final transaction = model.Transaction(
        id: const Uuid().v4(),
        title: title,
        amount: amount,
        date: _selectedDate,
        category: selectedCategory.name,
        type: _type,
        note: _noteController.text.trim(),
        account: _selectedAccountName!,
      );

      if (_type == model.TransactionType.expense) {
        _checkBudget(selectedCategory.id, amount);
      }

      await ref.read(transactionsProvider.notifier).addTransaction(transaction);



      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white),
                const SizedBox(width: 12),
                Text(
                  _type == model.TransactionType.income
                      ? 'Income saved successfully!'
                      : 'Expense saved successfully!',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            backgroundColor: _type == model.TransactionType.income ? AppTheme.secondaryColor : const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted) return;
      _showError('Error: $e');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: Colors.white),
            const SizedBox(width: 12),
            Expanded(
              child: Text(message, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        backgroundColor: Colors.orange[800],
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _checkBudget(String categoryId, double amount) {
    final generalSettings = ref.read(generalSettingsProvider);
    if (!generalSettings.budgetAlertsEnabled) return;

    final budgets = ref.read(budgetsProvider);
    final transactions = ref.read(transactionsProvider);

    final budget = budgets.firstWhere(
      (b) => b.categoryId == categoryId && b.month == _selectedDate.month && b.year == _selectedDate.year,
      orElse: () => BudgetModel(id: '', categoryId: '', limitAmount: 0, month: 0, year: 0),
    );

    if (budget.limitAmount > 0) {
      final spent = transactions
          .where((t) => t.category == _getCategoryName(categoryId) &&
                        t.date.month == _selectedDate.month &&
                        t.date.year == _selectedDate.year &&
                        t.type == model.TransactionType.expense)
          .fold(0.0, (sum, t) => sum + t.amount);

      final newSpent = spent + amount;
      final limit = budget.limitAmount;

      if (spent <= limit && newSpent > limit) {
        NotificationService.showNotification(
          id: 203,
          title: 'Budget Exceeded! ⚠️',
          body: 'You have exceeded your 100% budget for ${_getCategoryName(categoryId)}.',
        );
      } else if (spent <= limit * 0.8 && newSpent > limit * 0.8) {
        NotificationService.showNotification(
          id: 202,
          title: 'Budget Warning! 📉',
          body: 'You have reached 80% of your budget for ${_getCategoryName(categoryId)}.',
        );
      } else if (spent <= limit * 0.5 && newSpent > limit * 0.5) {
        NotificationService.showNotification(
          id: 201,
          title: 'Budget Update 📊',
          body: 'You have used 50% of your budget for ${_getCategoryName(categoryId)}.',
        );
      }
    }
  }

  String _getCategoryName(String id) {
    final categories = ref.read(categoriesProvider);
    return categories.firstWhere((c) => c.id == id, orElse: () => CategoryModel(id: '', name: 'Other', iconCodePoint: 0, colorValue: 0)).name;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final currencySymbol = ref.watch(currencyProvider).symbol;
    
    final accounts = ref.watch(accountsProvider);
    if (_selectedAccountId == null && accounts.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        setState(() {
          _selectedAccountId = accounts.first.id;
          _selectedAccountName = accounts.first.name;
        });
      });
    }

    final categories = ref.watch(categoriesProvider).where((c) => c.isIncome == (_type == model.TransactionType.income)).toList();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.close, color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text(
          _type == model.TransactionType.income ? 'ADD INCOME' : 'ADD EXPENSE',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
            color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.notifications_outlined, color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor),
            onPressed: () {},
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(
          children: [
            const SizedBox(height: 16),
            
            // Amount
            Text('AMOUNT', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(currencySymbol, style: TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: isDark ? Colors.white : AppTheme.primaryColor)),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [CurrencyInputFormatter()],
                    style: TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: isDark ? Colors.white : AppTheme.primaryColor, fontFamily: 'Inter'),
                    decoration: const InputDecoration(
                      hintText: '0',
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),

            // Form Fields
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('SELECT ACCOUNT', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                          border: Border.all(color: AppTheme.outlineVariant),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            value: _selectedAccountId,
                            hint: Text('Select Account', style: TextStyle(color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant)),
                            dropdownColor: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                            items: accounts.map((a) => DropdownMenuItem(value: a.id, child: Text(a.name))).toList(),
                            onChanged: (val) {
                              setState(() {
                                _selectedAccountId = val;
                                _selectedAccountName = accounts.firstWhere((a) => a.id == val).name;
                              });
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('CATEGORY', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                          border: Border.all(color: AppTheme.outlineVariant),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            value: _selectedCategoryId,
                            hint: Text('Select Category', style: TextStyle(color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant)),
                            dropdownColor: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                            items: categories.map((cat) => DropdownMenuItem(
                              value: cat.id,
                              child: Row(
                                children: [
                                  // ignore: non_const_argument_for_const_parameter
                                  Icon(IconData(cat.iconCodePoint, fontFamily: 'MaterialIcons'), color: AppTheme.onSurfaceVariant, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(cat.name, overflow: TextOverflow.ellipsis)),
                                ],
                              ),
                            )).toList(),
                            onChanged: (val) {
                              setState(() {
                                _selectedCategoryId = val;
                              });
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const CategoryManagementScreen()));
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.add_circle_outline, color: AppTheme.secondaryColor, size: 14),
                            const SizedBox(width: 4),
                            const Text('Add Category', style: TextStyle(color: AppTheme.secondaryColor, fontSize: 12, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('DATE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      GestureDetector(
                        onTap: () async {
                          final date = await showDatePicker(
                            context: context,
                            initialDate: _selectedDate,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (date != null) {
                            setState(() {
                              final now = DateTime.now();
                              _selectedDate = DateTime(date.year, date.month, date.day, now.hour, now.minute, now.second);
                            });
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                            border: Border.all(color: AppTheme.outlineVariant),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(DateFormat('yyyy-MM-dd').format(_selectedDate), style: TextStyle(color: isDark ? Colors.white : AppTheme.primaryColor)),
                              Icon(Icons.calendar_today, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant, size: 20),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('NOTE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Container(
                        decoration: BoxDecoration(
                          color: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                          border: Border.all(color: AppTheme.outlineVariant),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: TextField(
                          controller: _noteController,
                          style: TextStyle(color: isDark ? Colors.white : AppTheme.primaryColor),
                          decoration: InputDecoration(
                            hintText: 'Add a note...',
                            hintStyle: TextStyle(color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 32),
            
            // Removed Keypad
            
            const SizedBox(height: 32),
            
            // Save Button
            ElevatedButton(
              onPressed: _saveTransaction,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 56),
                backgroundColor: AppTheme.primaryContainer,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.save),
                  SizedBox(width: 8),
                  Text('Save Transaction', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

}
