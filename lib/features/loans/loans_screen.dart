import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../providers/loans_provider.dart';
import '../../providers/accounts_provider.dart';
import '../../models/loan.dart';
import '../../models/transaction.dart' as model;
import '../../providers/transactions_provider.dart';
import 'add_loan_screen.dart';
import '../../providers/settings_provider.dart';
import '../../core/theme/app_theme.dart';

class LoansScreen extends ConsumerStatefulWidget {
  const LoansScreen({super.key});

  @override
  ConsumerState<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends ConsumerState<LoansScreen> {
  int _selectedTabIndex = 0; // 0 for Lent, 1 for Borrowed

  @override
  Widget build(BuildContext context) {
    final allLoans = ref.watch(loansProvider);
    final loans = ref.watch(activeLoansProvider);
    final totalLent = ref.watch(totalLentProvider);
    final totalBorrowed = ref.watch(totalBorrowedProvider);
    final currency = ref.watch(currencyProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final lentLoans = loans.where((l) => l.type == LoanType.lent).toList();
    final borrowedLoans = loans.where((l) => l.type == LoanType.borrowed).toList();

    final activeLoans = _selectedTabIndex == 0 ? lentLoans : borrowedLoans;
    
    final paidCount = allLoans.where((l) => l.isPaid).length;
    final double progress = allLoans.isNotEmpty ? (paidCount / allLoans.length).clamp(0.0, 1.0) : 0.0;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        centerTitle: true,
        title: Text('DEBITS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26)),

      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        physics: const BouncingScrollPhysics(),
        child: Column(
          children: [
            // Summary Dashboard
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryContainer,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [BoxShadow(color: Color(0x260A3D62), blurRadius: 24, offset: Offset(0, 8))],
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          right: -40,
                          bottom: -40,
                          child: Container(
                            width: 120,
                            height: 120,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppTheme.secondaryColor.withValues(alpha: 0.1),
                            ),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('TOTAL FINANCIAL BALANCE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppTheme.onPrimaryContainer, letterSpacing: 0.5)),
                            const SizedBox(height: 8),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('${currency.symbol}${NumberFormat('#,##0').format(totalLent - totalBorrowed)}', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white, fontFamily: 'Inter', letterSpacing: -1)),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Receivable', style: TextStyle(fontSize: 10, color: Colors.white.withValues(alpha: 0.7))),
                                      const SizedBox(height: 2),
                                      Text('${currency.symbol}${NumberFormat('#,##0').format(totalLent)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppTheme.secondaryContainer)),
                                    ],
                                  ),
                                ),
                                Container(width: 1, height: 30, color: Colors.white.withValues(alpha: 0.2)),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Payable', style: TextStyle(fontSize: 10, color: Colors.white.withValues(alpha: 0.7))),
                                      const SizedBox(height: 2),
                                      Text('${currency.symbol}${NumberFormat('#,##0').format(totalBorrowed)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFFFFDAD6))),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 1,
                  child: Container(
                    height: 160,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark ? AppTheme.darkTheme.cardTheme.color : AppTheme.surfaceContainerHigh,
                      border: Border.all(color: AppTheme.outlineVariant),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('SETTLED DEBTS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant, letterSpacing: 0.5)),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Text('${(progress * 100).toStringAsFixed(0)}%', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppTheme.primaryColor)),
                            const SizedBox(width: 4),
                            Expanded(child: Text(allLoans.isEmpty ? 'no debts' : 'cleared ($paidCount/${allLoans.length})', style: TextStyle(fontSize: 10, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant), maxLines: 2)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 8,
                          width: double.infinity,
                          decoration: BoxDecoration(color: AppTheme.primaryColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: progress,
                            child: Container(decoration: BoxDecoration(color: AppTheme.secondaryColor, borderRadius: BorderRadius.circular(4))),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            
            // Tabs
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  _buildTab(0, 'Lent', isDark),
                  _buildTab(1, 'Borrowed', isDark),
                ],
              ),
            ),
            const SizedBox(height: 24),
            
            // Content
            if (activeLoans.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.receipt_long_outlined, size: 64, color: isDark ? Colors.white10 : Colors.black12),
                      const SizedBox(height: 16),
                      Text('No Active Records', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant)),
                    ],
                  ),
                ),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_selectedTabIndex == 0 ? 'ACTIVE RECEIVABLES' : 'ACTIVE PAYABLES', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant, letterSpacing: 0.5)),
                  const SizedBox(height: 8),
                  ...activeLoans.map((loan) => _buildLoanItem(loan, currency.symbol, isDark)),
                ],
              ),
              
            const SizedBox(height: 100),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const AddLoanScreen(),
          ),
        ),
        backgroundColor: const Color(0xFF10B981),
        foregroundColor: Colors.white,
        child: const Icon(Icons.add, size: 28),
      ),
    );
  }

  Widget _buildTab(int index, String label, bool isDark) {
    final isSelected = _selectedTabIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTabIndex = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? (isDark ? const Color(0xFF1E293B) : Colors.white) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: isSelected ? [const BoxShadow(color: Color(0x0A000000), blurRadius: 4, offset: Offset(0, 2))] : null,
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? (isDark ? Colors.white : AppTheme.primaryColor) : (isDark ? Colors.white54 : AppTheme.onSurfaceVariant),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoanItem(Loan loan, String symbol, bool isDark) {
    final isLent = loan.type == LoanType.lent;
    
    // Calculate optional return date countdown
    String? dueText;
    if (loan.dueDate != null) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final target = DateTime(loan.dueDate!.year, loan.dueDate!.month, loan.dueDate!.day);
      final diff = target.difference(today).inDays;
      if (diff < 0) {
        dueText = 'Overdue by ${diff.abs()} days';
      } else if (diff == 0) {
        dueText = 'Due Today';
      } else if (diff == 1) {
        dueText = 'Due Tomorrow';
      } else {
        dueText = 'Due in $diff days';
      }
    }
    
    return GestureDetector(
      onTap: () => _showSettleSheet(context, ref, loan, isDark),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.transparent), // hover border removed for mobile
          boxShadow: const [BoxShadow(color: Color(0x050A3D62), blurRadius: 8, offset: Offset(0, 2))],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white10 : AppTheme.surfaceContainerHigh,
                      shape: BoxShape.circle,
                      border: Border.all(color: isDark ? Colors.white24 : Colors.grey.withValues(alpha: 0.2)),
                    ),
                    child: Center(
                      child: Text(
                        loan.personName.isNotEmpty ? loan.personName.substring(0, 1).toUpperCase() : '?',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppTheme.primaryColor),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          loan.personName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppTheme.primaryColor),
                        ),
                        if (loan.personPhone.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                Icon(Icons.phone_outlined, size: 12, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    loan.personPhone.trim(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : AppTheme.onSurfaceVariant),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (dueText != null)
                          Text(dueText, style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('$symbol${NumberFormat('#,##0').format(loan.amount)}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isLent ? AppTheme.secondaryColor : AppTheme.primaryColor)),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: isLent ? AppTheme.secondaryColor.withValues(alpha: 0.1) : const Color(0xFFFFDAD6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(isLent ? 'LENT' : 'BORROWED', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isLent ? AppTheme.secondaryColor : const Color(0xFF93000A), letterSpacing: 0.5)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showSettleSheet(BuildContext context, WidgetRef ref, Loan loan, bool isDark) {
    final rawAccounts = ref.read(accountsProvider);
    final seenIds = <String>{};
    final accounts = rawAccounts.where((a) => seenIds.add(a.id)).toList();
    final symbol = ref.read(currencyProvider).symbol;
    String? selectedAccountId;
    if (accounts.isNotEmpty) {
      final hasOriginal = loan.accountId != null && accounts.any((a) => a.id == loan.accountId);
      selectedAccountId = hasOriginal ? loan.accountId : accounts.first.id;
    }
    bool isSubmitting = false;
    
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setModalState) => Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: isDark ? Colors.white10 : Colors.grey[300], borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 24),
              Text(loan.type == LoanType.lent ? 'Receive Payment' : 'Pay Back', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 24),
              if (accounts.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: selectedAccountId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Select Account',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  items: accounts.map((a) => DropdownMenuItem(
                    value: a.id,
                    child: Text(
                      '${a.name} ($symbol${NumberFormat('#,##0.##').format(a.balance)})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  )).toList(),
                  onChanged: (val) => setModalState(() => selectedAccountId = val),
                ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: isSubmitting
                    ? null
                    : () async {
                        if (selectedAccountId == null) return;
                        setModalState(() => isSubmitting = true);
                        await _settleLoan(context, ref, loan, selectedAccountId!);
                        if (sheetContext.mounted) Navigator.pop(sheetContext);
                      },
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 56),
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: const Text('Confirm', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: isSubmitting
                    ? null
                    : () async {
                        setModalState(() => isSubmitting = true);
                        await _deleteLoanAndRevertBalance(context, ref, loan);
                        if (sheetContext.mounted) Navigator.pop(sheetContext);
                      },
                child: const Text('Delete Loan Record', style: TextStyle(color: Colors.red)),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _settleLoan(BuildContext context, WidgetRef ref, Loan loan, String accountId) async {
    final accounts = ref.read(accountsProvider);
    final account = accounts.where((a) => a.id == accountId).firstOrNull;
    if (account == null) return;

    // Record repayment transaction (addTransaction automatically updates exact wallet balance ONCE)
    // Lent repaid => Income (+amount to wallet)
    // Borrowed paid back => Expense (-amount from wallet)
    final transaction = model.Transaction(
      id: 'loan_settle_${loan.id}',
      title: loan.type == LoanType.lent ? 'Loan Repayment from ${loan.personName}' : 'Loan Repayment to ${loan.personName}',
      amount: loan.amount,
      date: DateTime.now(),
      category: 'Loan',
      type: loan.type == LoanType.lent ? model.TransactionType.income : model.TransactionType.expense,
      account: account.name,
      note: 'Settled loan record',
    );
    
    await ref.read(transactionsProvider.notifier).addTransaction(transaction, accountId: account.id);
    await ref.read(loansProvider.notifier).markAsPaid(loan.id);
    
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            loan.type == LoanType.lent
                ? 'Payment received into ${account.name}'
                : 'Loan paid back from ${account.name}',
          ),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _deleteLoanAndRevertBalance(BuildContext context, WidgetRef ref, Loan loan) async {
    // If loan is still unpaid, revert its original wallet effect and remove the linked transaction
    if (!loan.isPaid) {
      final revertedViaTx = await ref.read(transactionsProvider.notifier).deleteTransaction('loan_init_${loan.id}');
      if (!revertedViaTx && loan.accountId != null) {
        // Fallback for legacy loan records created without deterministic transaction ID
        final accounts = ref.read(accountsProvider);
        final originalAccount = accounts.where((a) => a.id == loan.accountId).firstOrNull;
        if (originalAccount != null) {
          final revertedBalance = loan.type == LoanType.borrowed
              ? originalAccount.balance - loan.amount
              : originalAccount.balance + loan.amount;
          await ref.read(accountsProvider.notifier).updateBalance(originalAccount.id, revertedBalance);
        }
      }
    }

    await ref.read(loansProvider.notifier).deleteLoan(loan.id);

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Loan record deleted and wallet balance adjusted')),
      );
    }
  }
}
