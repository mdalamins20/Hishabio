import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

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
    final loans = ref.watch(activeLoansProvider);
    final totalLent = ref.watch(totalLentProvider);
    final totalBorrowed = ref.watch(totalBorrowedProvider);
    final currency = ref.watch(currencyProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final lentLoans = loans.where((l) => l.type == LoanType.lent).toList();
    final borrowedLoans = loans.where((l) => l.type == LoanType.borrowed).toList();

    final activeLoans = _selectedTabIndex == 0 ? lentLoans : borrowedLoans;
    
    double progress = 0;
    if (loans.isNotEmpty) {
      // Just a mock progress logic: completed loans vs total loans
      // Or we can use total financial balance vs some goal
      progress = 0.72; // matching HTML
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        centerTitle: true,
        title: Text('LOANS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26)),
        actions: [
          IconButton(icon: const Icon(Icons.notifications_outlined), color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor, onPressed: () {}),
          const SizedBox(width: 8),
        ],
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
                        Text('MONTHLY PROGRESS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant, letterSpacing: 0.5)),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Text('${(progress * 100).toStringAsFixed(0)}%', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppTheme.primaryColor)),
                            const SizedBox(width: 4),
                            Expanded(child: Text('of goals met', style: TextStyle(fontSize: 10, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant), maxLines: 2)),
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
                  _buildTab(0, 'Lent (পাওনা)', isDark),
                  _buildTab(1, 'Borrowed (দেনা)', isDark),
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
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const AddLoanScreen())),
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
    
    // Calculate days diff
    final now = DateTime.now();
    final diff = loan.dueDate.difference(now).inDays;
    String dueText;
    if (diff < 0) {
      dueText = 'Overdue by ${diff.abs()} days';
    } else if (diff == 0) {
      dueText = 'Due Today';
    } else if (diff == 1) {
      dueText = 'Due Tomorrow';
    } else {
      dueText = 'Due in $diff days';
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
            Row(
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
                    child: Text(loan.personName.substring(0, 1).toUpperCase(), style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppTheme.primaryColor)),
                  ),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(loan.personName, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppTheme.primaryColor)),
                    Text(dueText, style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant)),
                  ],
                ),
              ],
            ),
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
    // Existing sheet logic or simplified
    final accounts = ref.read(accountsProvider);
    String? selectedAccountId = accounts.isNotEmpty ? accounts.first.id : null;
    
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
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
                  decoration: InputDecoration(
                    labelText: 'Select Account',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  items: accounts.map((a) => DropdownMenuItem(value: a.id, child: Text(a.name))).toList(),
                  onChanged: (val) => setModalState(() => selectedAccountId = val),
                ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () {
                  if (selectedAccountId != null) {
                    _settleLoan(context, ref, loan, selectedAccountId!);
                    Navigator.pop(context);
                  }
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
                onPressed: () {
                  ref.read(loansProvider.notifier).deleteLoan(loan.id);
                  Navigator.pop(context);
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

  void _settleLoan(BuildContext context, WidgetRef ref, Loan loan, String accountId) {
    final account = ref.read(accountsProvider).firstWhere((a) => a.id == accountId);
    
    // Add transaction
    final transaction = model.Transaction(
      id: const Uuid().v4(),
      title: loan.type == LoanType.lent ? 'Loan Repayment from ${loan.personName}' : 'Loan Repayment to ${loan.personName}',
      amount: loan.amount,
      date: DateTime.now(),
      category: 'Loan',
      type: loan.type == LoanType.lent ? model.TransactionType.income : model.TransactionType.expense,
      account: account.name,
      note: 'Settled loan record',
    );
    
    ref.read(transactionsProvider.notifier).addTransaction(transaction);
    
    // Update balance
    final newBalance = loan.type == LoanType.lent 
        ? account.balance + loan.amount 
        : account.balance - loan.amount;
    ref.read(accountsProvider.notifier).updateBalance(accountId, newBalance);
    
    // Mark loan as paid
    ref.read(loansProvider.notifier).markAsPaid(loan.id);
    
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Loan settled successfully'), backgroundColor: Colors.green));
  }
}
