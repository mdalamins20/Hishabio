import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../models/transaction.dart' as model;
import '../../providers/settings_provider.dart';
import '../../providers/categories_provider.dart';
import '../../providers/transactions_provider.dart';
import '../../providers/accounts_provider.dart';

import '../settings/category_management_screen.dart';

class AddTransactionScreen extends ConsumerStatefulWidget {
  final model.Transaction? existingTransaction;

  const AddTransactionScreen({super.key, this.existingTransaction});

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
      if (widget.existingTransaction != null) {
        final tx = widget.existingTransaction!;
        _type = tx.type;
        _amountController.text = tx.amount == tx.amount.roundToDouble()
            ? tx.amount.toInt().toString()
            : tx.amount.toString();
        _noteController.text = tx.note.isNotEmpty ? tx.note : tx.title;
        _selectedDate = tx.date;
        _selectedAccountName = tx.account;

        final accounts = ref.read(accountsProvider);
        final matchAcc = accounts.where((a) => a.name.toLowerCase() == tx.account.toLowerCase());
        if (matchAcc.isNotEmpty) {
          _selectedAccountId = matchAcc.first.id;
        }

        final categories = ref.read(categoriesProvider);
        final isIncomeTx = _type == model.TransactionType.income;
        final matchCat = categories.where(
          (c) => c.name.toLowerCase() == tx.category.toLowerCase() && c.isIncome == isIncomeTx,
        );
        if (matchCat.isNotEmpty) {
          _selectedCategoryId = matchCat.first.id;
        }
      } else {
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
      final categoryMatches = categories.where((c) => c.id == _selectedCategoryId);
      final categoryName = categoryMatches.isNotEmpty ? categoryMatches.first.name : 'General';

      final title = _noteController.text.trim().isNotEmpty ? _noteController.text.trim() : categoryName;

      if (widget.existingTransaction != null) {
        final updatedTx = model.Transaction(
          id: widget.existingTransaction!.id,
          title: title,
          amount: amount,
          date: _selectedDate,
          category: categoryName,
          type: _type,
          note: _noteController.text.trim(),
          account: _selectedAccountName!,
        );
        await ref.read(transactionsProvider.notifier).updateTransaction(widget.existingTransaction!, updatedTx);
      } else {
        final transaction = model.Transaction(
          id: const Uuid().v4(),
          title: title,
          amount: amount,
          date: _selectedDate,
          category: categoryName,
          type: _type,
          note: _noteController.text.trim(),
          account: _selectedAccountName!,
        );
        await ref.read(transactionsProvider.notifier).addTransaction(transaction);
      }

      if (mounted) {
        final message = widget.existingTransaction != null
            ? 'Transaction updated successfully!'
            : (_type == model.TransactionType.income
                ? 'Income saved successfully!'
                : 'Expense saved successfully!');

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white),
                const SizedBox(width: 12),
                Text(
                  message,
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



  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currencySymbol = ref.watch(currencyProvider).symbol;
    
    final rawAccounts = ref.watch(accountsProvider);
    final seenAccountIds = <String>{};
    final accounts = rawAccounts.where((a) => seenAccountIds.add(a.id)).toList();

    if (_selectedAccountId == null && accounts.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _selectedAccountId = accounts.first.id;
            _selectedAccountName = accounts.first.name;
          });
        }
      });
    }

    final rawCategories = ref.watch(categoriesProvider).where((c) => c.isIncome == (_type == model.TransactionType.income));
    final seenCatIds = <String>{};
    final categories = rawCategories.where((c) => seenCatIds.add(c.id)).toList();

    final safeAccountId = accounts.any((a) => a.id == _selectedAccountId) ? _selectedAccountId : null;
    final safeCategoryId = categories.any((c) => c.id == _selectedCategoryId) ? _selectedCategoryId : null;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.close, color: theme.appBarTheme.iconTheme?.color ?? theme.colorScheme.onSurface),
          onPressed: () => Navigator.maybePop(context),
        ),
        centerTitle: true,
        title: Text(
          widget.existingTransaction != null
              ? (_type == model.TransactionType.income ? 'EDIT INCOME' : 'EDIT EXPENSE')
              : (_type == model.TransactionType.income ? 'ADD INCOME' : 'ADD EXPENSE'),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),

      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(
          children: [
            const SizedBox(height: 16),
            
            // Amount
            Text('AMOUNT', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(currencySymbol, style: TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: theme.colorScheme.primary)),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [CurrencyInputFormatter()],
                    style: TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: theme.colorScheme.primary, fontFamily: 'Inter'),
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
                      Text('SELECT ACCOUNT', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: theme.cardTheme.color,
                          border: Border.all(color: theme.colorScheme.outlineVariant),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            value: safeAccountId,
                            hint: Text('Select Account', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                            dropdownColor: theme.cardTheme.color,
                            items: accounts.map((a) {
                              final formattedBal = NumberFormat('#,##0.##').format(a.balance);
                              return DropdownMenuItem(
                                value: a.id,
                                child: Text(
                                  '${a.name} ($currencySymbol$formattedBal)',
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                  style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 13),
                                ),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val == null) return;
                              final matched = accounts.where((a) => a.id == val).firstOrNull;
                              setState(() {
                                _selectedAccountId = val;
                                _selectedAccountName = matched?.name ?? _selectedAccountName;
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
                      Text('CATEGORY', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: theme.cardTheme.color,
                          border: Border.all(color: theme.colorScheme.outlineVariant),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            value: safeCategoryId,
                            hint: Text('Select Category', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                            dropdownColor: theme.cardTheme.color,
                            items: categories.map((cat) => DropdownMenuItem(
                              value: cat.id,
                              child: Row(
                                children: [
                                  // ignore: non_const_argument_for_const_parameter
                                  Icon(IconData(cat.iconCodePoint, fontFamily: 'MaterialIcons'), color: theme.colorScheme.onSurfaceVariant, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(cat.name, overflow: TextOverflow.ellipsis, style: TextStyle(color: theme.colorScheme.onSurface))),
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
                            Icon(Icons.add_circle_outline, color: theme.colorScheme.secondary, size: 14),
                            const SizedBox(width: 4),
                            Text('Add Category', style: TextStyle(color: theme.colorScheme.secondary, fontSize: 12, fontWeight: FontWeight.bold)),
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
                      Text('DATE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      GestureDetector(
                        onTap: () async {
                          final date = await showDatePicker(
                            context: context,
                            initialDate: _selectedDate,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (date != null && mounted) {
                            setState(() {
                              final now = DateTime.now();
                              _selectedDate = DateTime(date.year, date.month, date.day, now.hour, now.minute, now.second);
                            });
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: theme.cardTheme.color,
                            border: Border.all(color: theme.colorScheme.outlineVariant),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(DateFormat('yyyy-MM-dd').format(_selectedDate), style: TextStyle(color: theme.colorScheme.primary)),
                              Icon(Icons.calendar_today, color: theme.colorScheme.onSurfaceVariant, size: 20),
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
                      Text('NOTE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Container(
                        decoration: BoxDecoration(
                          color: theme.cardTheme.color,
                          border: Border.all(color: theme.colorScheme.outlineVariant),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: TextField(
                          controller: _noteController,
                          maxLines: null,
                          minLines: 1,
                          keyboardType: TextInputType.multiline,
                          style: TextStyle(color: theme.colorScheme.onSurface),
                          decoration: InputDecoration(
                            hintText: 'Add a note...',
                            hintStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant),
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
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: theme.colorScheme.onPrimary,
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
