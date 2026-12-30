import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/localization/app_localizations.dart';
import '../../providers/accounts_provider.dart';
import '../../providers/transactions_provider.dart';
import '../../providers/settings_provider.dart';
import '../../models/transaction.dart';
import 'package:uuid/uuid.dart';

class BalanceTransferScreen extends ConsumerStatefulWidget {
  const BalanceTransferScreen({super.key});

  @override
  ConsumerState<BalanceTransferScreen> createState() => _BalanceTransferScreenState();
}

class _BalanceTransferScreenState extends ConsumerState<BalanceTransferScreen> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  String? _fromAccount;
  String? _toAccount;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _submitTransfer() async {
    if (_isSubmitting) return;
    if (_fromAccount == null || _toAccount == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select both wallets')),
      );
      return;
    }
    
    if (_fromAccount == _toAccount) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('same_account_error'))),
      );
      return;
    }

    final amount = double.tryParse(_amountController.text.replaceAll(',', '').trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid amount')),
      );
      return;
    }

    final accounts = ref.read(accountsProvider);
    final fromAcc = accounts.where((a) => a.name == _fromAccount).firstOrNull;
    if (fromAcc == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selected source wallet is no longer available')),
      );
      return;
    }
    
    if (fromAcc.balance < amount) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('insufficient_balance'))),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final note = _noteController.text.trim();
      final date = DateTime.now();
      final groupId = const Uuid().v4();

      final expenseTx = Transaction(
        id: groupId,
        title: 'Transfer to $_toAccount',
        amount: amount,
        date: date,
        category: 'Transfer',
        type: TransactionType.expense,
        note: note.isEmpty ? 'Balance transfer' : note,
        account: _fromAccount!,
      );

      final incomeTx = Transaction(
        id: const Uuid().v4(),
        title: 'Transfer from $_fromAccount',
        amount: amount,
        date: date,
        category: 'Transfer',
        type: TransactionType.income,
        note: note.isEmpty ? 'Balance transfer' : note,
        account: _toAccount!,
      );

      await ref.read(transactionsProvider.notifier).addTransaction(expenseTx);
      await ref.read(transactionsProvider.notifier).addTransaction(incomeTx);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('transfer_success')), backgroundColor: Colors.green),
        );
        Navigator.maybePop(context);
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currency = ref.watch(currencyProvider).symbol;
    final rawAccounts = ref.watch(accountsProvider);
    final seenNames = <String>{};
    final accounts = rawAccounts.where((a) => seenNames.add(a.name)).toList();

    final safeFrom = accounts.any((a) => a.name == _fromAccount) ? _fromAccount : null;
    final safeTo = accounts.any((a) => a.name == _toAccount) ? _toAccount : null;

    final List<DropdownMenuItem<String>> accountItems = accounts.map((acc) {
      return DropdownMenuItem(
        value: acc.name,
        child: Text(
          '${acc.name} ($currency${NumberFormat('#,##0.##').format(acc.balance)})',
          overflow: TextOverflow.ellipsis,
        ),
      );
    }).toList();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.maybePop(context),
        ),
        centerTitle: true,
        title: Text(
          context.tr('balance_transfer').toUpperCase(),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        iconTheme: theme.appBarTheme.iconTheme,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildDropdownLabel(context.tr('from_account'), theme),
            const SizedBox(height: 8),
            _buildDropdown(
              value: safeFrom,
              items: accountItems,
              onChanged: (val) => setState(() => _fromAccount = val),
              theme: theme,
              hint: 'Select Source Wallet',
            ),
            const SizedBox(height: 24),
            _buildDropdownLabel(context.tr('to_account'), theme),
            const SizedBox(height: 8),
            _buildDropdown(
              value: safeTo,
              items: accountItems,
              onChanged: (val) => setState(() => _toAccount = val),
              theme: theme,
              hint: 'Select Destination Wallet',
            ),
            const SizedBox(height: 32),
            _buildInputField(
              controller: _amountController,
              label: context.tr('transfer_amount'),
              prefixWidget: Padding(
                padding: const EdgeInsets.only(left: 16, right: 8),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    currency,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ),
              theme: theme,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: 24),
            _buildInputField(
              controller: _noteController,
              label: context.tr('transfer_note'),
              icon: Icons.note_alt_rounded,
              theme: theme,
            ),
            const SizedBox(height: 48),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _submitTransfer,
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.colorScheme.primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
                child: Text(
                  context.tr('transfer'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDropdownLabel(String text, ThemeData theme) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.bold,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }

  Widget _buildDropdown({
    required String? value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
    required ThemeData theme,
    required String hint,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          hint: Text(hint, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
          dropdownColor: theme.cardTheme.color,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    IconData? icon,
    Widget? prefixWidget,
    required ThemeData theme,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildDropdownLabel(label, theme),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: theme.cardTheme.color,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            style: TextStyle(color: theme.colorScheme.onSurface),
            decoration: InputDecoration(
              prefixIcon: prefixWidget ?? (icon != null ? Icon(icon, color: theme.colorScheme.onSurfaceVariant) : null),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            ),
          ),
        ),
      ],
    );
  }
}
