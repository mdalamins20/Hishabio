
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../models/budget_model.dart';
import '../../models/category_model.dart';
import '../../models/transaction.dart';
import '../../providers/budgets_provider.dart';
import '../../core/utils/currency_formatter.dart';
import '../../providers/categories_provider.dart';
import '../../providers/transactions_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/savings_provider.dart';
import '../../core/theme/app_theme.dart';

class BudgetManagementScreen extends ConsumerStatefulWidget {
  const BudgetManagementScreen({super.key});

  @override
  ConsumerState<BudgetManagementScreen> createState() => _BudgetManagementScreenState();
}

class _BudgetManagementScreenState extends ConsumerState<BudgetManagementScreen> {
  
  @override
  Widget build(BuildContext context) {
    final budgets = ref.watch(budgetsProvider);
    final allCategories = ref.watch(categoriesProvider);
    final expenseCategories = allCategories.where((c) => !c.isIncome).toList();
    final transactions = ref.watch(transactionsProvider);
    final savingsGoals = ref.watch(savingsGoalsProvider);
    final currency = ref.watch(currencyProvider);
    final theme = Theme.of(context);


    final now = DateTime.now();

    // Calculate Totals
    double totalBudget = 0;
    double totalSpent = 0;
    
    for (var b in budgets) {
      if (b.month == now.month && b.year == now.year) {
        totalBudget += b.limitAmount;
        final cat = allCategories.firstWhere((c) => c.id == b.categoryId, orElse: () => CategoryModel(id: '', name: 'Deleted', iconCodePoint: 0, colorValue: 0));
        
        final spent = transactions
            .where((t) => t.category == cat.name && t.date.month == now.month && t.date.year == now.year && t.type == TransactionType.expense)
            .fold(0.0, (sum, t) => sum + t.amount);
            
        totalSpent += spent;
      }
    }
    
    double savingsGoal = savingsGoals.fold(0.0, (sum, s) => sum + s.targetAmount);
    double remaining = totalBudget - totalSpent;

    final daysInMonth = DateUtils.getDaysInMonth(now.year, now.month);
    
    // Calculate last month spending
    double lastMonthSpent = transactions
        .where((t) => !t.isTransfer && t.date.month == (now.month == 1 ? 12 : now.month - 1) && t.date.year == (now.month == 1 ? now.year - 1 : now.year) && t.type == TransactionType.expense)
        .fold(0.0, (sum, t) => sum + t.amount);
        
    // Calculate this month income
    double thisMonthIncome = transactions
        .where((t) => !t.isTransfer && t.date.month == now.month && t.date.year == now.year && t.type == TransactionType.income)
        .fold(0.0, (sum, t) => sum + t.amount);
        
    // Projected savings
    double dailySpent = now.day > 0 ? totalSpent / now.day : 0;
    double projectedSpent = dailySpent * daysInMonth;
    double projectedSavings = thisMonthIncome - projectedSpent;
    
    double savedPercent = thisMonthIncome > 0 ? ((thisMonthIncome - totalSpent) / thisMonthIncome) : 0.0;
    if (savedPercent < 0) savedPercent = 0.0;
    if (savedPercent > 1) savedPercent = 1.0;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        centerTitle: true,
        title: Text('BUDGET MANAGEMENT', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: theme.colorScheme.onSurface.withValues(alpha: 0.5))),

      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          physics: const BouncingScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildMonthlyOverview(totalBudget, totalSpent, savingsGoal, remaining, currency.symbol, theme),
              const SizedBox(height: 16),
              _buildQuickActions(context, expenseCategories, totalSpent, lastMonthSpent, theme),
              const SizedBox(height: 24),
              _buildCategoryBudgets(context, budgets, allCategories, transactions, now, currency.symbol, theme),
              const SizedBox(height: 24),
              _buildInsights(savedPercent, projectedSavings, currency.symbol, theme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMonthlyOverview(double total, double spent, double savingsGoal, double remaining, String symbol, ThemeData theme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
        boxShadow: [BoxShadow(color: theme.colorScheme.shadow.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: -24,
            top: -24,
            child: Icon(Icons.account_balance_wallet, size: 120, color: theme.colorScheme.primary.withValues(alpha: 0.05)),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('MONTHLY BUDGET OVERVIEW', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              Text('$symbol${NumberFormat('#,##0').format(remaining)}', style: TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface, fontFamily: 'Inter', letterSpacing: -1)),
              Text('Remaining balance for ${DateFormat('MMMM').format(DateTime.now())}', style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildStatColumn('TOTAL BUDGET', '$symbol${NumberFormat('#,##0').format(total)}', theme.colorScheme.primary, theme),
                  _buildStatColumn('TOTAL SPENT', '$symbol${NumberFormat('#,##0').format(spent)}', theme.colorScheme.primary, theme),
                  _buildStatColumn('SAVINGS GOAL', '$symbol${NumberFormat('#,##0').format(savingsGoal)}', theme.colorScheme.secondary, theme),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatColumn(String label, String value, Color valueColor, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 4),
        Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: valueColor)),
      ],
    );
  }

  Widget _buildQuickActions(BuildContext context, List<CategoryModel> categories, double thisMonthSpent, double lastMonthSpent, ThemeData theme) {
    String spendingTrendText = 'No spending data yet';
    IconData trendIcon = Icons.trending_flat;
    Color trendColor = theme.colorScheme.secondary;
    
    if (lastMonthSpent > 0) {
      double diff = ((thisMonthSpent - lastMonthSpent) / lastMonthSpent) * 100;
      if (diff > 0) {
        spendingTrendText = 'Spending is ${diff.toStringAsFixed(1)}% higher than last month';
        trendIcon = Icons.trending_up;
        trendColor = theme.colorScheme.error;
      } else if (diff < 0) {
        spendingTrendText = 'Spending is ${diff.abs().toStringAsFixed(1)}% lower than last month';
        trendIcon = Icons.trending_down;
        trendColor = theme.colorScheme.secondary;
      } else {
        spendingTrendText = 'Spending is equal to last month';
      }
    } else if (thisMonthSpent > 0) {
      spendingTrendText = 'First month tracking expenses!';
    }
    return Row(
      children: [
        Expanded(
          flex: 4,
          child: GestureDetector(
            onTap: () => _showBudgetDialog(context, ref, categories, theme),
            child: Container(
              height: 100,
              decoration: BoxDecoration(
                color: AppTheme.primaryColor,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [BoxShadow(color: AppTheme.primaryColor.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 4))],
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_circle, color: Colors.white, size: 32),
                  SizedBox(height: 8),
                  Text('Set New Budget', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 5,
          child: Container(
            height: 100,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: AppTheme.secondaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(trendIcon, color: trendColor, size: 28),
                const SizedBox(height: 4),
                Text(spendingTrendText, textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.onSecondaryContainer, fontWeight: FontWeight.bold, fontSize: 12)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryBudgets(BuildContext context, List<BudgetModel> budgets, List<CategoryModel> allCategories, List<Transaction> transactions, DateTime now, String symbol, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Category Budgets', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${budgets.length} ${budgets.length == 1 ? 'Budget' : 'Budgets'}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            childAspectRatio: 1.1,
          ),
          itemCount: budgets.length + 1,
          itemBuilder: (context, index) {
            if (index == budgets.length) {
              return _buildAddCategoryBudgetCard(context, allCategories, theme);
            }
            final budget = budgets[index];
            final category = allCategories.firstWhere((c) => c.id == budget.categoryId, orElse: () => CategoryModel(id: '', name: 'Deleted', iconCodePoint: 0, colorValue: 0));
            
            final spent = transactions
                .where((t) => t.category == category.name && t.date.month == budget.month && t.date.year == budget.year && t.type == TransactionType.expense)
                .fold(0.0, (sum, t) => sum + t.amount);
            
            return _buildCategoryBudgetCard(context, budget, category, spent, symbol, theme, allCategories);
          },
        ),
      ],
    );
  }

  Widget _buildCategoryBudgetCard(BuildContext context, BudgetModel budget, CategoryModel category, double spent, String symbol, ThemeData theme, List<CategoryModel> allCategories) {
    final double percent = budget.limitAmount > 0 ? (spent / budget.limitAmount).clamp(0.0, 1.0) : 0;
    final bool isOver = spent > budget.limitAmount;
    final bool isCritical = percent >= 0.9 && !isOver;
    final bool isWarning = percent >= 0.75 && !isCritical && !isOver;

    Color borderColor = AppTheme.outlineVariant.withValues(alpha: 0.3);
    Color statusColor = AppTheme.onSurfaceVariant;
    String statusText = 'HEALTHY';
    Color barColor = AppTheme.secondaryColor;
    Color barBgColor = AppTheme.secondaryContainer.withValues(alpha: 0.2);

    if (isOver || isCritical) {
      borderColor = const Color(0xFFEF4444);
      statusColor = const Color(0xFFEF4444);
      statusText = 'CRITICAL';
      barColor = const Color(0xFFEF4444);
      barBgColor = const Color(0xFFFEE2E2);
    } else if (isWarning) {
      borderColor = Colors.orange.withValues(alpha: 0.5);
      statusColor = Colors.orange[700]!;
      statusText = 'REACHING LIMIT';
      barColor = Colors.orange;
      barBgColor = Colors.orange[100]!;
    } else {
      statusText = 'ON TRACK';
    }

    return GestureDetector(
      onTap: () => _showBudgetDialog(context, ref, allCategories.where((c) => !c.isIncome).toList(), theme, existingBudget: budget),
      onLongPress: () => _confirmDelete(context, ref, budget),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.cardTheme.color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
          boxShadow: [BoxShadow(color: theme.colorScheme.shadow.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 4))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(color: Color(category.colorValue).withValues(alpha: 0.1), shape: BoxShape.circle),
                      // ignore: non_const_argument_for_const_parameter
                      child: Icon(IconData(category.iconCodePoint, fontFamily: 'MaterialIcons'), color: Color(category.colorValue), size: 16),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(category.name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: theme.colorScheme.onSurface)),
                        Text(statusText, style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, letterSpacing: 0.5, color: statusColor)),
                      ],
                    ),
                  ],
                ),
                if (isOver || isCritical) const Icon(Icons.warning, color: Color(0xFFEF4444), size: 16),
              ],
            ),
            const Spacer(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Spent $symbol${NumberFormat('#,##0').format(spent)}', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isOver ? const Color(0xFFEF4444) : theme.colorScheme.onSurface)),
                Text('of $symbol${NumberFormat('#,##0').format(budget.limitAmount)}', style: TextStyle(fontSize: 10, color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              height: 6,
              width: double.infinity,
              decoration: BoxDecoration(color: theme.brightness == Brightness.dark ? Colors.white10 : barBgColor, borderRadius: BorderRadius.circular(3)),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: percent,
                child: Container(decoration: BoxDecoration(color: barColor, borderRadius: BorderRadius.circular(3))),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isOver ? 'Limit exceeded!' : '$symbol${NumberFormat('#,##0').format(budget.limitAmount - spent)} left',
              style: TextStyle(fontSize: 10, color: isOver ? const Color(0xFFEF4444) : theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddCategoryBudgetCard(BuildContext context, List<CategoryModel> allCategories, ThemeData theme) {
    return GestureDetector(
      onTap: () => _showBudgetDialog(context, ref, allCategories.where((c) => !c.isIncome).toList(), theme),
      child: Container(
        decoration: BoxDecoration(
          color: theme.cardTheme.color,
          border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_circle, color: theme.colorScheme.onSurfaceVariant, size: 32),
            const SizedBox(height: 8),
            Text('Add Category', style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontWeight: FontWeight.bold, fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget _buildInsights(double savedPercent, double projectedSavings, String symbol, ThemeData theme) {
    int savedPercentInt = (savedPercent * 100).round();
    String insightText = projectedSavings > 0 
        ? 'Based on your current spending velocity, you are projected to save $symbol${NumberFormat('#,##0').format(projectedSavings)} by the end of the month.'
        : (projectedSavings == 0 && savedPercent == 0 
            ? 'Add your income and expenses to see smart insights.'
            : 'You are projected to overspend by $symbol${NumberFormat('#,##0').format(projectedSavings.abs())} this month. Try to cut back!');
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.primaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            height: 80,
            child: Stack(
              children: [
                Center(
                  child: SizedBox(
                    width: 70,
                    height: 70,
                    child: CircularProgressIndicator(
                      value: savedPercent,
                      strokeWidth: 8,
                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                      valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.secondaryColor),
                    ),
                  ),
                ),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$savedPercentInt%', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                      const Text('SAVED', style: TextStyle(color: Colors.white70, fontSize: 8, letterSpacing: 0.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Smart Insights', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                const SizedBox(height: 8),
                Text(insightText, style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showBudgetDialog(BuildContext context, WidgetRef ref, List<CategoryModel> categories, ThemeData theme, {BudgetModel? existingBudget}) {
    if (categories.isEmpty) return;

    final amountController = TextEditingController(
      text: existingBudget != null
          ? (existingBudget.limitAmount == existingBudget.limitAmount.roundToDouble()
              ? existingBudget.limitAmount.toInt().toString()
              : existingBudget.limitAmount.toString())
          : '',
    );
    String selectedCategoryId = existingBudget != null && categories.any((c) => c.id == existingBudget.categoryId)
        ? existingBudget.categoryId
        : categories.first.id;
    DateTime selectedMonth = existingBudget != null
        ? DateTime(existingBudget.year, existingBudget.month)
        : DateTime.now();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 24, right: 24, top: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: theme.colorScheme.outlineVariant, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 24),
              Text(existingBudget != null ? 'EDIT BUDGET' : 'SET NEW BUDGET', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, letterSpacing: 1)),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: theme.cardTheme.color,
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: categories.any((c) => c.id == selectedCategoryId) ? selectedCategoryId : null,
                    isExpanded: true,
                    hint: const Text('Select Category'),
                    dropdownColor: theme.cardTheme.color,
                    items: {for (final c in categories) c.id: c}.values.map<DropdownMenuItem<String>>((c) => DropdownMenuItem(
                      value: c.id,
                      child: Row(
                        children: [
                          // ignore: non_const_argument_for_const_parameter
                          Icon(IconData(c.iconCodePoint, fontFamily: 'MaterialIcons'), color: Color(c.colorValue), size: 20),
                          const SizedBox(width: 12),
                          Text(c.name, style: TextStyle(fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface)),
                        ],
                      ),
                    )).toList(),
                    onChanged: (val) => setModalState(() => selectedCategoryId = val!),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: amountController,
                keyboardType: TextInputType.number,
                inputFormatters: [CurrencyInputFormatter()],
                autofocus: true,
                style: TextStyle(fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface),
                decoration: InputDecoration(
                  labelText: 'Budget Limit',
                  labelStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  hintText: '0.00',
                  hintStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5)),
                  filled: true,
                  fillColor: theme.cardTheme.color,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: theme.colorScheme.outlineVariant)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: theme.colorScheme.outlineVariant)),
                  prefixIcon: Icon(Icons.account_balance_wallet, color: theme.colorScheme.primary),
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () {
                  if (amountController.text.isNotEmpty) {
                    final limit = double.tryParse(amountController.text.replaceAll(',', '').trim());
                    if (limit == null || limit <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please enter a valid positive budget limit')),
                      );
                      return;
                    }
                    final budget = BudgetModel(
                      id: existingBudget?.id ?? const Uuid().v4(),
                      categoryId: selectedCategoryId,
                      limitAmount: limit,
                      month: selectedMonth.month,
                      year: selectedMonth.year,
                    );
                    ref.read(budgetsProvider.notifier).setBudget(budget);
                    Navigator.pop(context);
                  }
                },
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 56),
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: Text(existingBudget != null ? 'UPDATE BUDGET' : 'ACTIVATE BUDGET', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, BudgetModel budget) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).dialogTheme.backgroundColor ?? Theme.of(context).colorScheme.surface,
        title: const Text('Remove Budget?', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text('Are you sure you want to stop tracking this budget?'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            onPressed: () {
              ref.read(budgetsProvider.notifier).deleteBudget(budget.id);
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
