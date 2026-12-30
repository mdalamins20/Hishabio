
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../models/savings_goal.dart';
import '../../providers/savings_provider.dart';
import '../../core/utils/currency_formatter.dart';
import '../../providers/settings_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/accounts_provider.dart';
import '../../providers/transactions_provider.dart';
import '../../models/transaction.dart' as model_tx;

class SavingsGoalsScreen extends ConsumerStatefulWidget {
  const SavingsGoalsScreen({super.key});

  @override
  ConsumerState<SavingsGoalsScreen> createState() => _SavingsGoalsScreenState();
}

class _SavingsGoalsScreenState extends ConsumerState<SavingsGoalsScreen> {
  @override
  Widget build(BuildContext context) {
    final goals = ref.watch(savingsGoalsProvider);
    final currency = ref.watch(currencyProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    double totalSaved = goals.fold(0.0, (sum, g) => sum + g.currentAmount);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        centerTitle: true,
        title: Text('SAVINGS GOALS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26)),

      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Savings Goals', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor, letterSpacing: -0.5)),
                      const SizedBox(height: 4),
                      Text('You\'re currently saving for ${goals.length} active target${goals.length == 1 ? '' : 's'}. Keep it up!', style: TextStyle(color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => _showAddGoalDialog(context, ref, isDark),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add New Goal', style: TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 24),
            
            // Insights Bento
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                      border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.5)),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [BoxShadow(color: Color(0x0D0A3D62), blurRadius: 12, offset: Offset(0, 4))],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildDynamicInsight(goals, currency.symbol, isDark),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 1,
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [BoxShadow(color: Color(0x0D0A3D62), blurRadius: 12, offset: Offset(0, 4))],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.trending_up, color: AppTheme.secondaryColor, size: 28),
                        const SizedBox(height: 16),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('TOTAL SAVED', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppTheme.onSecondaryContainer.withValues(alpha: 0.8), letterSpacing: 0.5)),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('${currency.symbol}${NumberFormat('#,##0').format(totalSaved)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.onSecondaryContainer)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            
            // Goals Grid
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                childAspectRatio: 0.75,
              ),
              itemCount: goals.length,
              itemBuilder: (context, index) {
                return _buildGoalCard(context, ref, goals[index], isDark, theme, currency.symbol);
              },
            ),
            

          ],
        ),
      ),
    );
  }

  Widget _buildGoalCard(BuildContext context, WidgetRef ref, SavingsGoal goal, bool isDark, ThemeData theme, String symbol) {
    double percent = goal.targetAmount > 0 ? (goal.currentAmount / goal.targetAmount).clamp(0.0, 1.0) : 0;
    
    return GestureDetector(
      onTap: () {
        if (goal.currentAmount < goal.targetAmount) {
          _showAddFundsDialog(context, ref, goal);
        }
      },
      onLongPress: () {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Manage Goal'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.edit),
                  title: const Text('Edit Goal'),
                  onTap: () {
                    Navigator.pop(context);
                    _showEditGoalDialog(context, ref, goal, isDark);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.delete, color: Colors.red),
                  title: const Text('Delete', style: TextStyle(color: Colors.red)),
                  onTap: () {
                    ref.read(savingsGoalsProvider.notifier).deleteGoal(goal.id);
                    Navigator.pop(context);
                  },
                ),
              ],
            ),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.5)),
          boxShadow: const [BoxShadow(color: Color(0x050A3D62), blurRadius: 10, offset: Offset(0, 4))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: Color(goal.colorHex).withValues(alpha: 0.1), shape: BoxShape.circle),
                  // ignore: non_const_argument_for_const_parameter
                  child: Icon(IconData(int.tryParse(goal.categoryIcon) ?? Icons.savings.codePoint, fontFamily: 'MaterialIcons'), color: Color(goal.colorHex), size: 20),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Color(goal.colorHex).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text('GOAL', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(goal.colorHex), letterSpacing: 0.5)),
                ),
              ],
            ),
            const Spacer(),
            Text(goal.title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppTheme.primaryColor), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text(goal.deadline != null ? 'Target: ${DateFormat('MMM yyyy').format(goal.deadline!)}' : 'No deadline', style: TextStyle(fontSize: 10, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(text: '$symbol${NumberFormat('#,##0').format(goal.currentAmount)} ', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppTheme.primaryColor)),
                        TextSpan(text: 'of $symbol${NumberFormat('#,##0').format(goal.targetAmount)}', style: TextStyle(fontSize: 10, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ),
                Text('${(percent * 100).toStringAsFixed(0)}%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.secondaryColor)),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              height: 6,
              width: double.infinity,
              decoration: BoxDecoration(color: isDark ? Colors.white10 : AppTheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(3)),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: percent,
                child: Container(decoration: BoxDecoration(color: AppTheme.secondaryColor, borderRadius: BorderRadius.circular(3))),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.schedule, size: 10, color: AppTheme.secondaryColor),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    percent >= 1.0 ? 'Goal Reached!' : 'Keep saving!',
                    style: TextStyle(fontSize: 9, fontStyle: FontStyle.italic, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showAddFundsDialog(BuildContext context, WidgetRef ref, SavingsGoal goal) {
    final amountController = TextEditingController();
    String? selectedAccountId;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final rawAccounts = ref.read(accountsProvider);
          final seenIds = <String>{};
          final accounts = rawAccounts.where((a) => seenIds.add(a.id)).toList();
          final currencySymbol = ref.read(currencyProvider).symbol;
          if (accounts.isNotEmpty && (selectedAccountId == null || !accounts.any((a) => a.id == selectedAccountId))) {
            selectedAccountId = accounts.first.id;
          } else if (accounts.isEmpty) {
            selectedAccountId = null;
          }

          return AlertDialog(
            title: Text('Add Funds to ${goal.title}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [CurrencyInputFormatter()],
                  decoration: const InputDecoration(labelText: 'Amount', prefixIcon: Icon(Icons.attach_money)),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('sav_acc_${selectedAccountId}_${accounts.length}'),
                  initialValue: selectedAccountId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'From Wallet', prefixIcon: Icon(Icons.account_balance_wallet)),
                  items: accounts.map((account) {
                    return DropdownMenuItem(
                      value: account.id,
                      child: Text(
                        '${account.name} ($currencySymbol${NumberFormat('#,##0.##').format(account.balance)})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (value) => setDialogState(() => selectedAccountId = value),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () {
                  if (amountController.text.isNotEmpty && selectedAccountId != null) {
                    final amount = double.tryParse(amountController.text.replaceAll(',', '').trim());
                    if (amount == null || amount <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please enter a valid positive amount')),
                      );
                      return;
                    }
                    final selectedAccount = accounts.where((a) => a.id == selectedAccountId).firstOrNull;
                    if (selectedAccount == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Selected wallet is no longer available')),
                      );
                      return;
                    }
                    
                    // Deduct from account by adding expense transaction
                    final tx = model_tx.Transaction(
                      id: const Uuid().v4(),
                      title: 'Deposit to Savings: ${goal.title}',
                      amount: amount,
                      date: DateTime.now(),
                      type: model_tx.TransactionType.expense,
                      category: 'Savings',
                      account: selectedAccount.name,
                      note: 'Goal ID: ${goal.id}',
                    );
                    ref.read(transactionsProvider.notifier).addTransaction(tx);
                    
                    // Add contribution
                    ref.read(savingsGoalsProvider.notifier).addContribution(goal.id, amount);
                    Navigator.pop(context);
                    
                    if (goal.currentAmount + amount >= goal.targetAmount) {
                      _showCongratsDialog(context, goal.title);
                    }
                  }
                },
                child: const Text('Add'),
              ),
            ],
          );
        }
      ),
    );
  }

  void _showCongratsDialog(BuildContext context, String goalTitle) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Column(
          children: [
            Icon(Icons.emoji_events, color: Colors.amber, size: 64),
            SizedBox(height: 16),
            Text('Congratulations!', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 24)),
          ],
        ),
        content: Text(
          'You have successfully completed your savings goal:\n"$goalTitle"\n\nThis goal is now archived and you can celebrate your achievement!',
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
            ),
            child: const Text('Awesome!'),
          ),
        ],
      ),
    );
  }

  void _showAddGoalDialog(BuildContext context, WidgetRef ref, bool isDark) {
    final titleController = TextEditingController();
    final targetController = TextEditingController();
    DateTime? deadline;
    int selectedColor = Colors.blue.toARGB32();
    String selectedIcon = Icons.savings.codePoint.toString();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 24, right: 24, top: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: isDark ? Colors.white10 : Colors.grey[200], borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 24),
              const Text('ADD NEW GOAL', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, letterSpacing: 1)),
              const SizedBox(height: 24),
              TextField(
                controller: titleController,
                style: TextStyle(color: isDark ? Colors.white : AppTheme.primaryColor),
                decoration: InputDecoration(
                  labelText: 'Goal Title',
                  filled: true,
                  fillColor: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: targetController,
                keyboardType: TextInputType.number,
                inputFormatters: [CurrencyInputFormatter()],
                style: TextStyle(color: isDark ? Colors.white : AppTheme.primaryColor),
                decoration: InputDecoration(
                  labelText: 'Target Amount',
                  filled: true,
                  fillColor: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () {
                  if (titleController.text.trim().isNotEmpty && targetController.text.isNotEmpty) {
                    final target = double.tryParse(targetController.text.replaceAll(',', '').trim());
                    if (target == null || target <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please enter a valid positive target amount')),
                      );
                      return;
                    }
                    final goal = SavingsGoal(
                      id: const Uuid().v4(),
                      title: titleController.text.trim(),
                      targetAmount: target,
                      currentAmount: 0,
                      deadline: deadline,
                      colorHex: selectedColor,
                      categoryIcon: selectedIcon,
                    );
                    ref.read(savingsGoalsProvider.notifier).addGoal(goal);
                    Navigator.pop(context);
                  }
                },
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 56),
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: const Text('SAVE GOAL', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDynamicInsight(List<SavingsGoal> goals, String symbol, bool isDark) {
    final activeGoals = goals.where((g) => g.currentAmount < g.targetAmount).toList();
    final completedGoals = goals.where((g) => g.currentAmount >= g.targetAmount).toList();

    Widget content;
    if (goals.isEmpty) {
      content = Text(
        'Set a target amount for your future goals to track your savings progress dynamically.',
        style: TextStyle(color: isDark ? Colors.white70 : AppTheme.onSurfaceVariant, fontSize: 12, fontFamily: 'Inter'),
      );
    } else if (activeGoals.isEmpty) {
      content = Text(
        'Congratulations! You have completed all ${completedGoals.length} savings targets. Create a new goal to keep growing.',
        style: TextStyle(color: isDark ? Colors.white70 : AppTheme.onSurfaceVariant, fontSize: 12, fontFamily: 'Inter'),
      );
    } else {
      activeGoals.sort((a, b) => (a.targetAmount - a.currentAmount).compareTo(b.targetAmount - b.currentAmount));
      final nearestGoal = activeGoals.first;
      final double remaining = nearestGoal.targetAmount - nearestGoal.currentAmount;
      final double percent = (nearestGoal.currentAmount / nearestGoal.targetAmount * 100);

      content = RichText(
        text: TextSpan(
          style: TextStyle(color: isDark ? Colors.white70 : AppTheme.onSurfaceVariant, fontSize: 12, fontFamily: 'Inter'),
          children: [
            const TextSpan(text: 'You are '),
            TextSpan(
              text: '$symbol${NumberFormat('#,##0').format(remaining)} (${percent.toStringAsFixed(0)}%)',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const TextSpan(text: ' away from reaching your target for '),
            TextSpan(
              text: nearestGoal.title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const TextSpan(text: '! Keep it up!'),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Saving Insight',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppTheme.primaryColor),
        ),
        const SizedBox(height: 8),
        content,
      ],
    );
  }

  void _showEditGoalDialog(BuildContext context, WidgetRef ref, SavingsGoal goal, bool isDark) {
    final titleController = TextEditingController(text: goal.title);
    final targetController = TextEditingController(
      text: goal.targetAmount == goal.targetAmount.roundToDouble()
          ? goal.targetAmount.toInt().toString()
          : goal.targetAmount.toString(),
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 24, right: 24, top: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: isDark ? Colors.white10 : Colors.grey[200], borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 24),
            const Text('EDIT GOAL', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, letterSpacing: 1)),
            const SizedBox(height: 24),
            TextField(
              controller: titleController,
              style: TextStyle(color: isDark ? Colors.white : AppTheme.primaryColor),
              decoration: InputDecoration(
                labelText: 'Goal Title',
                filled: true,
                fillColor: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: targetController,
              keyboardType: TextInputType.number,
              style: TextStyle(color: isDark ? Colors.white : AppTheme.primaryColor),
              decoration: InputDecoration(
                labelText: 'Target Amount',
                filled: true,
                fillColor: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                final newTitle = titleController.text.trim();
                final newTarget = double.tryParse(targetController.text.replaceAll(',', ''));
                if (newTitle.isNotEmpty && newTarget != null && newTarget > 0) {
                  final updatedGoal = goal.copyWith(
                    title: newTitle,
                    targetAmount: newTarget,
                  );
                  ref.read(savingsGoalsProvider.notifier).updateGoal(updatedGoal);
                  Navigator.pop(context);
                }
              },
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 56),
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Text('UPDATE GOAL', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
