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
  DateTime? _selectedDate;
  LoanType? _selectedType;
  String? _selectedAccountId;
  bool _isSaving = false;
  
  final FlutterNativeContactPicker _contactPicker = FlutterNativeContactPicker();

  @override
  void dispose() {
    _amountController.dispose();
    _personController.dispose();
    _phoneController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickContact() async {
    try {
      final contact = await _contactPicker.selectContact();
      if (!mounted) return;
      if (contact != null) {
        final rawPhone = contact.selectedPhoneNumber ??
            ((contact.phoneNumbers != null && contact.phoneNumbers!.isNotEmpty)
                ? contact.phoneNumbers!.first
                : null);
        setState(() {
          if (contact.fullName != null && contact.fullName!.trim().isNotEmpty) {
            _personController.text = contact.fullName!.trim();
          }
          if (rawPhone != null && rawPhone.trim().isNotEmpty) {
            _phoneController.text = rawPhone.replaceAll(RegExp(r'\s+'), '');
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error picking contact: $e')));
    }
  }

  Future<void> _saveLoan() async {
    if (_isSaving) return;

    if (_selectedType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select Loan Type (Lent or Borrowed)')),
      );
      return;
    }

    final amount = double.tryParse(_amountController.text.replaceAll(',', '')) ?? 0;
    final personName = _personController.text.trim();
    if (amount <= 0 || personName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please fill person name and amount')));
      return;
    }

    final accounts = ref.read(accountsProvider);
    if (accounts.isEmpty || _selectedAccountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please create or select a wallet first')));
      return;
    }

    final selectedAccount = accounts.where((a) => a.id == _selectedAccountId).firstOrNull ?? accounts.first;
    final loanType = _selectedType!;

    setState(() => _isSaving = true);
    try {
      final loanId = const Uuid().v4();
      final loan = Loan(
        id: loanId,
        personName: personName,
        personPhone: _phoneController.text.trim(),
        amount: amount,
        dueDate: _selectedDate,
        type: loanType,
        accountId: selectedAccount.id,
        note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
      );

      // 1. Save Loan Locally
      await ref.read(loansProvider.notifier).addLoan(loan);
      
      // 2. Record Transaction & Atomically Update Exact Selected Wallet Balance
      // Borrowed => Income (+amount to wallet), Lent => Expense (-amount from wallet)
      final tx = model.Transaction(
        id: 'loan_init_$loanId',
        title: loanType == LoanType.lent ? 'Lent to $personName' : 'Borrowed from $personName',
        amount: amount,
        date: DateTime.now(),
        type: loanType == LoanType.lent ? model.TransactionType.expense : model.TransactionType.income,
        category: 'Loan',
        account: selectedAccount.name,
        note: _noteController.text.trim(),
      );
      await ref.read(transactionsProvider.notifier).addTransaction(tx, accountId: selectedAccount.id);

      if (mounted) {
        Navigator.maybePop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              loanType == LoanType.borrowed
                  ? 'Borrowed loan added to ${selectedAccount.name}'
                  : 'Lent loan deducted from ${selectedAccount.name}',
            ),
            backgroundColor: AppTheme.secondaryColor,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final currency = ref.watch(currencyProvider);
    final rawAccounts = ref.watch(accountsProvider);
    final seenAccIds = <String>{};
    final accounts = rawAccounts.where((a) => seenAccIds.add(a.id)).toList();

    // Default account if not selected or if previously selected account was deleted
    if (accounts.isNotEmpty && (_selectedAccountId == null || !accounts.any((a) => a.id == _selectedAccountId))) {
      _selectedAccountId = accounts.first.id;
    } else if (accounts.isEmpty) {
      _selectedAccountId = null;
    }
    final safeAccountId = accounts.any((a) => a.id == _selectedAccountId) ? _selectedAccountId : null;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor,
          onPressed: () => Navigator.maybePop(context),
        ),
        centerTitle: true,
        title: Text('ADD LOAN', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26)),
        actions: [

        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 110),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Required Loan Type Dropdown
            _buildLabel('LOAN TYPE *', isDark),
            const SizedBox(height: 8),
            DropdownButtonFormField<LoanType>(
              initialValue: _selectedType,
              isExpanded: true,
              hint: Text(
                'Select Loan Type',
                style: TextStyle(fontSize: 15, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant),
              ),
              dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              decoration: _inputDecoration(isDark),
              items: [
                DropdownMenuItem(
                  value: LoanType.lent,
                  child: Row(
                    children: [
                      const Icon(Icons.arrow_upward_rounded, size: 18, color: Color(0xFF059669)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Lent (Money Given)',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: isDark ? Colors.white : AppTheme.onSurface),
                        ),
                      ),
                    ],
                  ),
                ),
                DropdownMenuItem(
                  value: LoanType.borrowed,
                  child: Row(
                    children: [
                      const Icon(Icons.arrow_downward_rounded, size: 18, color: Color(0xFFDC2626)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Borrowed (Money Taken)',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: isDark ? Colors.white : AppTheme.onSurface),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              onChanged: (val) => setState(() => _selectedType = val),
            ),
            const SizedBox(height: 16),

            // Person Name
            _buildLabel('PERSON NAME *', isDark),
            const SizedBox(height: 8),
            TextFormField(
              controller: _personController,
              style: TextStyle(fontSize: 15, color: isDark ? Colors.white : AppTheme.onSurface),
              decoration: _inputDecoration(
                isDark,
                hintText: 'Who is this for?',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.contact_page_outlined),
                  color: isDark ? Colors.white70 : AppTheme.primaryContainer,
                  tooltip: 'Pick from contacts',
                  onPressed: _pickContact,
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Phone Number (Auto-filled from Contacts or manual entry)
            _buildLabel('PHONE NUMBER (OPTIONAL)', isDark),
            const SizedBox(height: 8),
            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              style: TextStyle(fontSize: 15, color: isDark ? Colors.white : AppTheme.onSurface),
              decoration: _inputDecoration(
                isDark,
                hintText: '01XXXXXXXXX',
                prefixIcon: Icon(Icons.phone_outlined, size: 20, color: isDark ? Colors.white54 : AppTheme.outline),
              ),
            ),
            const SizedBox(height: 16),

            // Compact Amount Field
            _buildLabel('AMOUNT *', isDark),
            const SizedBox(height: 8),
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [CurrencyInputFormatter()],
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: isDark ? Colors.white : AppTheme.onSurface, fontFamily: 'Inter'),
              decoration: _inputDecoration(
                isDark,
                hintText: '0.00',
                prefixIcon: SizedBox(
                  width: 44,
                  child: Center(
                    child: Text(
                      currency.symbol,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? Colors.white70 : AppTheme.primaryColor),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            
            // Account / Wallet Selection
            _buildLabel('ACCOUNT *', isDark),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey('loan_acc_${safeAccountId}_${accounts.length}'),
              initialValue: safeAccountId,
              isExpanded: true,
              hint: Text(
                accounts.isEmpty ? 'No wallet available' : 'Select Account',
                style: TextStyle(fontSize: 15, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant),
              ),
              dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              decoration: _inputDecoration(isDark),
              items: accounts.map((a) => DropdownMenuItem(
                value: a.id,
                child: Text(
                  '${a.name} (${currency.symbol}${NumberFormat('#,##0.##').format(a.balance)})',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, color: isDark ? Colors.white : AppTheme.onSurface),
                ),
              )).toList(),
              onChanged: (val) => setState(() => _selectedAccountId = val),
            ),
            const SizedBox(height: 16),
            
            // Optional Return Date
            _buildLabel('RETURN DATE (OPTIONAL)', isDark),
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: _selectedDate ?? DateTime.now().add(const Duration(days: 7)),
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 3650)),
                );
                if (date != null && mounted) {
                  setState(() => _selectedDate = date);
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  border: Border.all(color: isDark ? Colors.white24 : AppTheme.outlineVariant),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _selectedDate != null
                          ? DateFormat('MMM dd, yyyy').format(_selectedDate!)
                          : 'Select return date (Optional)',
                      style: TextStyle(
                        fontSize: 15,
                        color: _selectedDate != null
                            ? (isDark ? Colors.white : AppTheme.onSurface)
                            : (isDark ? Colors.white54 : AppTheme.onSurfaceVariant),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_selectedDate != null)
                          GestureDetector(
                            onTap: () => setState(() => _selectedDate = null),
                            child: Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Icon(Icons.close_rounded, size: 18, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant),
                            ),
                          ),
                        Icon(Icons.calendar_month_outlined, size: 20, color: isDark ? Colors.white54 : AppTheme.outline),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            
            // Notes
            _buildLabel('NOTES (OPTIONAL)', isDark),
            const SizedBox(height: 8),
            TextFormField(
              controller: _noteController,
              maxLines: 2,
              style: TextStyle(fontSize: 14, color: isDark ? Colors.white : AppTheme.onSurface),
              decoration: _inputDecoration(
                isDark,
                hintText: 'Add a short note...',
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            border: Border(top: BorderSide(color: isDark ? Colors.white10 : AppTheme.outlineVariant.withValues(alpha: 0.3))),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 1,
                child: OutlinedButton(
                  onPressed: () => Navigator.maybePop(context),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    side: BorderSide(color: isDark ? Colors.white38 : AppTheme.primaryContainer),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    'Cancel',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppTheme.primaryContainer),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveLoan,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    backgroundColor: AppTheme.primaryContainer,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  child: const Text('Save Loan', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(
    bool isDark, {
    String? hintText,
    Widget? prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(fontSize: 15, color: isDark ? Colors.white38 : AppTheme.outlineVariant),
      filled: true,
      fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppTheme.outlineVariant)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: isDark ? Colors.white24 : AppTheme.outlineVariant)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppTheme.secondaryColor)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
    );
  }

  Widget _buildLabel(String text, bool isDark) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: isDark ? Colors.white60 : AppTheme.onSurfaceVariant,
        letterSpacing: 0.6,
      ),
    );
  }
}
