import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../models/loan.dart';
import '../../models/transaction.dart' as model;
import '../../providers/accounts_provider.dart';
import '../../providers/loans_provider.dart';
import '../../providers/transactions_provider.dart';
import '../../providers/settings_provider.dart';

class AddLoanScreen extends ConsumerStatefulWidget {
  const AddLoanScreen({super.key});

  @override
  ConsumerState<AddLoanScreen> createState() => _AddLoanScreenState();
}

class _AddLoanScreenState extends ConsumerState<AddLoanScreen> {
  final _amountController = TextEditingController();
  final _personController = TextEditingController();
  final _phoneController = TextEditingController();
  final _noteController = TextEditingController();
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 7));
  LoanType _selectedType = LoanType.lent;
  String? _selectedAccountId;
  
  final FlutterNativeContactPicker _contactPicker = FlutterNativeContactPicker();

  Future<void> _pickContact() async {
    try {
      final contact = await _contactPicker.selectContact();
      if (!mounted) return;
      if (contact != null) {
        setState(() {
          _personController.text = contact.fullName ?? '';
          if (contact.phoneNumbers != null && contact.phoneNumbers!.isNotEmpty) {
            _phoneController.text = contact.phoneNumbers!.first.replaceAll(RegExp(r'\s+'), '');
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error picking contact: $e')));
    }
  }

  Future<void> _saveLoan() async {
    final amount = double.tryParse(_amountController.text.replaceAll(',', '')) ?? 0;
    if (amount <= 0 || _personController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please fill person name and amount')));
      return;
    }

    if (_selectedAccountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select an account for this loan')));
      return;
    }

    try {
      final loanId = const Uuid().v4();
      final loan = Loan(
        id: loanId,
        personName: _personController.text.trim(),
        personPhone: _phoneController.text.trim(),
        amount: amount,
        dueDate: _selectedDate,
        type: _selectedType,
        accountId: _selectedAccountId,
        note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
      );

      // Save Loan Locally
      await ref.read(loansProvider.notifier).addLoan(loan);
      
      // Add to Local Transactions History
      final tx = model.Transaction(
        id: const Uuid().v4(),
        title: _selectedType == LoanType.lent ? 'Lent to ${_personController.text}' : 'Borrowed from ${_personController.text}',
        amount: amount,
        date: DateTime.now(),
        type: _selectedType == LoanType.lent ? model.TransactionType.expense : model.TransactionType.income,
        category: 'Loan',
        account: ref.read(accountsProvider).firstWhere((a) => a.id == _selectedAccountId).name,
      );
      await ref.read(transactionsProvider.notifier).addTransaction(tx);



      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Loan saved successfully'), backgroundColor: AppTheme.secondaryColor));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final currency = ref.watch(currencyProvider);
    final accounts = ref.watch(accountsProvider);

    // Default account if not selected
    if (_selectedAccountId == null && accounts.isNotEmpty) {
      _selectedAccountId = accounts.first.id;
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor,
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text('ADD LOAN', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26)),
        actions: [

        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Lent / Borrowed Toggle
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  _buildToggleBtn(LoanType.lent, 'Lent (Receivable)', isDark),
                  _buildToggleBtn(LoanType.borrowed, 'Borrowed (Payable)', isDark),
                ],
              ),
            ),
            const SizedBox(height: 32),
            
            // Person Name
            _buildLabel('PERSON NAME', isDark),
            const SizedBox(height: 8),
            TextFormField(
              controller: _personController,
              style: TextStyle(fontSize: 16, color: isDark ? Colors.white : AppTheme.onSurface),
              decoration: InputDecoration(
                hintText: 'Who is this for?',
                hintStyle: TextStyle(color: isDark ? Colors.white54 : AppTheme.outlineVariant),
                filled: true,
                fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppTheme.outlineVariant)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: isDark ? Colors.white24 : AppTheme.outlineVariant)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppTheme.secondaryColor)),
                contentPadding: const EdgeInsets.all(16),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.contact_page_outlined),
                  color: AppTheme.primaryContainer,
                  onPressed: _pickContact,
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Amount
            _buildLabel('AMOUNT', isDark),
            const SizedBox(height: 8),
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [CurrencyInputFormatter()],
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppTheme.onSurface),
              decoration: InputDecoration(
                hintText: '0.00',
                hintStyle: TextStyle(color: isDark ? Colors.white24 : AppTheme.outlineVariant),
                filled: true,
                fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppTheme.outlineVariant)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: isDark ? Colors.white24 : AppTheme.outlineVariant)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppTheme.secondaryColor)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 16.0, right: 8.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(currency.symbol, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppTheme.outline)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            
            // Account / Wallet Selection
            _buildLabel('ACCOUNT', isDark),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _selectedAccountId,
              decoration: InputDecoration(
                filled: true,
                fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppTheme.outlineVariant)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: isDark ? Colors.white24 : AppTheme.outlineVariant)),
                contentPadding: const EdgeInsets.all(16),
              ),
              items: accounts.map((a) => DropdownMenuItem(value: a.id, child: Text(a.name, style: TextStyle(color: isDark ? Colors.white : AppTheme.onSurface)))).toList(),
              onChanged: (val) {
                setState(() => _selectedAccountId = val);
              },
            ),
            const SizedBox(height: 24),
            
            // Due Date
            _buildLabel('DUE DATE', isDark),
            const SizedBox(height: 8),
            InkWell(
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: _selectedDate,
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 3650)),
                );
                if (date != null) {
                  setState(() => _selectedDate = date);
                }
              },
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  border: Border.all(color: isDark ? Colors.white24 : AppTheme.outlineVariant),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(DateFormat('MMM dd, yyyy').format(_selectedDate), style: TextStyle(fontSize: 16, color: isDark ? Colors.white : AppTheme.onSurface)),
                    Icon(Icons.calendar_month, color: isDark ? Colors.white54 : AppTheme.outlineVariant),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            
            // Notes
            _buildLabel('NOTES', isDark),
            const SizedBox(height: 8),
            TextFormField(
              controller: _noteController,
              maxLines: 3,
              style: TextStyle(fontSize: 14, color: isDark ? Colors.white : AppTheme.onSurface),
              decoration: InputDecoration(
                hintText: 'Add additional details about this loan...',
                hintStyle: TextStyle(color: isDark ? Colors.white54 : AppTheme.outlineVariant),
                filled: true,
                fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppTheme.outlineVariant)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: isDark ? Colors.white24 : AppTheme.outlineVariant)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppTheme.secondaryColor)),
                contentPadding: const EdgeInsets.all(16),
              ),
            ),
            
            const SizedBox(height: 100),
          ],
        ),
      ),
      bottomSheet: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          border: Border(top: BorderSide(color: isDark ? Colors.white10 : AppTheme.outlineVariant.withValues(alpha: 0.3))),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 1,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  side: const BorderSide(color: AppTheme.primaryContainer),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Cancel', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.primaryContainer)),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: _saveLoan,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: AppTheme.primaryContainer,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 2,
                ),
                child: const Text('Save Loan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabel(String text, bool isDark) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildToggleBtn(LoanType type, String label, bool isDark) {
    final isSelected = _selectedType == type;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedType = type),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.secondaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: isSelected ? const [BoxShadow(color: Color(0x0A000000), blurRadius: 4, offset: Offset(0, 2))] : null,
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? AppTheme.onSecondaryContainer : (isDark ? Colors.white54 : AppTheme.onSurfaceVariant),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
