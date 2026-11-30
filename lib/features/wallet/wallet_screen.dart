import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/accounts_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/transactions_provider.dart';
import '../../models/transaction.dart';

import '../../providers/savings_provider.dart';
import '../savings/savings_goals_screen.dart';

class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final accountsAsync = ref.watch(accountsStreamProvider);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        centerTitle: true,
        title: Text('MY WALLETS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: theme.colorScheme.onSurface.withValues(alpha: 0.5))),
      ),
      body: accountsAsync.when(
        data: (accounts) {
          final totalBalance = accounts.fold<double>(0, (sum, acc) => sum + acc.balance);
          
          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildTotalAssetsCard(context, ref, totalBalance),
                  const SizedBox(height: 16),
                  _buildBentoGrid(context, ref, accounts, totalBalance),
                  const SizedBox(height: 24),
                  _buildAccountsList(context, ref, accounts),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, s) => Center(child: Text('Error: $e')),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        onPressed: () {
          _showAddAccountDialog(context, ref);
        },
        backgroundColor: theme.colorScheme.secondary,
        child: Icon(Icons.add, color: theme.colorScheme.onSecondary, size: 28),
      ),
    );
  }

  Widget _buildTotalAssetsCard(BuildContext context, WidgetRef ref, double total) {
    final theme = Theme.of(context);
    final transactions = ref.watch(transactionsProvider);
    final now = DateTime.now();
    final thisMonthStart = DateTime(now.year, now.month, 1);
    final lastMonthStart = DateTime(now.year, now.month - 1, 1);
    final lastMonthEnd = DateTime(now.year, now.month, 0, 23, 59, 59);

    double thisMonthNet = 0;
    double lastMonthNet = 0;
    bool hasLastMonth = false;

    for (final tx in transactions) {
      if (tx.isTransfer) continue;
      if (!tx.date.isBefore(thisMonthStart)) {
        thisMonthNet += (tx.type == TransactionType.income ? tx.amount : -tx.amount);
      } else if (!tx.date.isBefore(lastMonthStart) && !tx.date.isAfter(lastMonthEnd)) {
        hasLastMonth = true;
        lastMonthNet += (tx.type == TransactionType.income ? tx.amount : -tx.amount);
      }
    }

    final isPositive = hasLastMonth ? (thisMonthNet >= lastMonthNet) : (thisMonthNet >= 0);
    final trendIcon = isPositive ? Icons.trending_up : Icons.trending_down;

    String trendText;
    String trendLabel;

    if (hasLastMonth && lastMonthNet.abs() > 0) {
      final pct = ((thisMonthNet - lastMonthNet) / lastMonthNet.abs()) * 100;
      trendText = '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(1)}%';
      trendLabel = 'from last month';
    } else {
      final currency = ref.watch(currencyProvider).symbol;
      trendText = '${thisMonthNet >= 0 ? '+' : '-'}$currency${NumberFormat('#,##0').format(thisMonthNet.abs())}';
      trendLabel = 'net this month';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: theme.brightness == Brightness.dark ? Colors.black.withValues(alpha: 0.3) : const Color(0x260A3D62),
            blurRadius: 24,
            offset: const Offset(0, 8),
          )
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: -40,
            top: -40,
            child: Container(
              width: 192,
              height: 192,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.15),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'TOTAL NET WORTH',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  fontFamily: 'Inter',
                ),
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  '${ref.watch(currencyProvider).symbol}${NumberFormat('#,##0.00').format(total)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 40,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.8,
                    fontFamily: 'Inter',
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Row(
                    children: [
                      Icon(trendIcon, color: isPositive ? const Color(0xFF4ADE80) : const Color(0xFFFF7B7B), size: 16),
                      const SizedBox(width: 4),
                      Text(
                        trendText,
                        style: TextStyle(
                          color: isPositive ? const Color(0xFF4ADE80) : const Color(0xFFFF7B7B),
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 8),
                  Text(
                    trendLabel,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBentoGrid(BuildContext context, WidgetRef ref, List<Account> accounts, double total) {
    final theme = Theme.of(context);
    final sortedAccounts = List<Account>.from(accounts)..sort((a,b) => b.balance.compareTo(a.balance));
    final topAccounts = sortedAccounts.take(3).toList();
    final colors = [theme.colorScheme.primary, theme.colorScheme.secondaryContainer, theme.colorScheme.outlineVariant];

    final goals = ref.watch(savingsGoalsProvider);
    double targetAmount = 0;
    double savedAmount = 0;
    for (var goal in goals) {
      targetAmount += goal.targetAmount;
      savedAmount += goal.currentAmount;
    }
    double percentage = targetAmount > 0 ? (savedAmount / targetAmount) : 0.0;
    if (percentage > 1.0) percentage = 1.0;
    final int percentInt = (percentage * 100).round();

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        // Analytics Distribution
        Expanded(
          flex: 7,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.cardTheme.color,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Asset Allocation',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert, size: 20, color: theme.colorScheme.onSurfaceVariant),
                      onSelected: (value) {
                        if (value == 'details') {
                          _showAssetDetails(context, sortedAccounts, total);
                        }
                      },
                      itemBuilder: (context) => [
                        const PopupMenuItem(
                          value: 'details',
                          child: Text('View Details'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: theme.colorScheme.secondaryContainer, width: 6),
                      ),
                      child: Center(
                        child: Icon(Icons.pie_chart, color: theme.colorScheme.primary, size: 24),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: topAccounts.isEmpty ? [_buildLegendItem(colors[0], 'No accounts', theme)] : topAccounts.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final acc = entry.value;
                          final accPercent = total > 0 ? ((acc.balance / total) * 100).round() : 0;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8.0),
                            child: _buildLegendItem(colors[idx], '${acc.name} ($accPercent%)', theme),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        // Quick Add Action
        Expanded(
          flex: 5,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.colorScheme.secondary.withValues(alpha: 0.2)),
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Growth Goal',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      targetAmount > 0 ? '$percentInt% of your total savings target achieved.' : 'No active savings goals.',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSecondaryContainer.withValues(alpha: 0.8),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  height: 8,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSecondaryContainer.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: percentage,
                    child: Container(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.secondary,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context, 
                      MaterialPageRoute(builder: (context) => const SavingsGoalsScreen())
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.colorScheme.secondary,
                    foregroundColor: theme.colorScheme.onSecondary,
                    minimumSize: const Size(double.infinity, 40),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add, size: 18),
                      SizedBox(width: 4),
                      Text('Add', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    ],
                  ),
                ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

  Widget _buildLegendItem(Color color, String text, ThemeData theme) {
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurface,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  void _showAssetDetails(BuildContext context, List<Account> sortedAccounts, double total) {
    final theme = Theme.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Full Asset Allocation', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: theme.colorScheme.primary)),
              const SizedBox(height: 16),
              if (sortedAccounts.isEmpty) const Text('No accounts found.'),
              ...sortedAccounts.map((acc) {
                final accPercent = total > 0 ? ((acc.balance / total) * 100).toStringAsFixed(1) : '0.0';
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(acc.name, style: const TextStyle(fontSize: 16)),
                      Text('$accPercent%', style: const TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text('CLOSE'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  IconData _getAccountIcon(String type) {
    switch (type.toUpperCase()) {
      case 'BANK':
        return Icons.account_balance;
      case 'MFS / BKASH':
      case 'BKASH':
      case 'NAGAD':
      case 'ROCKET':
      case 'MFS':
        return Icons.phone_android;
      case 'CARD':
        return Icons.credit_card;
      case 'CASH':
        return Icons.payments_outlined;
      default:
        return Icons.account_balance_wallet_outlined;
    }
  }

  Color _getAccountColor(Account account) {
    final name = account.name.toLowerCase();
    final type = account.type.toUpperCase();
    if (name.contains('nagad') || name.contains('nogod') || type.contains('NAGAD')) {
      return const Color(0xFFF7941D);
    } else if (name.contains('rocket') || type.contains('ROCKET')) {
      return const Color(0xFF8C3494);
    } else if (name.contains('upay') || type.contains('UPAY')) {
      return const Color(0xFF005696);
    } else if (name.contains('bkash') || type.contains('BKASH')) {
      return const Color(0xFFE2136E);
    } else if (name.contains('bank') || type.contains('BANK')) {
      return const Color(0xFF2563EB);
    } else if (name.contains('card') || type.contains('CARD')) {
      return const Color(0xFF7C3AED);
    } else if (name.contains('cash') || type.contains('CASH')) {
      return const Color(0xFF059669);
    }
    try {
      final cleanHex = account.color.replaceAll('#', '');
      if (cleanHex.length == 6) {
        return Color(int.parse('0xFF$cleanHex'));
      }
    } catch (_) {}
    return const Color(0xFF0284C7);
  }

  Widget _buildAccountsList(BuildContext context, WidgetRef ref, List<Account> accounts) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Accounts', style: theme.textTheme.headlineMedium?.copyWith(color: theme.colorScheme.primary)),
                if (accounts.length > 1)
                  Text(
                    'Drag to set wallet order across the app',
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.secondary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${accounts.length} ${accounts.length == 1 ? 'Wallet' : 'Wallets'}',
                style: TextStyle(
                  color: theme.colorScheme.secondary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (accounts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text('No accounts added yet.')),
          )
        else
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: accounts.length,
            onReorderStart: (_) => HapticFeedback.mediumImpact(),
            onReorderItem: (oldIndex, newIndex) {
              HapticFeedback.lightImpact();
              ref.read(accountsProvider.notifier).reorderAccounts(oldIndex, newIndex);
            },
            proxyDecorator: (child, index, animation) {
              return AnimatedBuilder(
                animation: animation,
                builder: (context, child) {
                  return Material(
                    elevation: 6,
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    shadowColor: theme.colorScheme.shadow.withValues(alpha: 0.15),
                    child: child,
                  );
                },
                child: child,
              );
            },
            itemBuilder: (context, index) {
              final account = accounts[index];
              final accColor = _getAccountColor(account);
              return ReorderableDelayedDragStartListener(
                key: ValueKey(account.id),
                index: index,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  decoration: BoxDecoration(
                    color: theme.cardTheme.color,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      ReorderableDragStartListener(
                        index: index,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8, left: 2),
                          child: Icon(
                            Icons.drag_indicator_rounded,
                            size: 20,
                            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(_getAccountIcon(account.type), color: accColor),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              account.name,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            Text(
                              account.type.isNotEmpty ? '${account.type} Wallet' : 'Standard Wallet',
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${ref.watch(currencyProvider).symbol}${NumberFormat('#,##0.00').format(account.balance)}',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.primary,
                              fontFamily: 'Inter',
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'ACTIVE',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2,
                              color: theme.colorScheme.secondary,
                            ),
                          ),
                        ],
                      ),
                      PopupMenuButton<String>(
                        icon: Icon(Icons.more_vert, size: 20, color: theme.colorScheme.onSurfaceVariant),
                        onSelected: (val) {
                          if (val == 'edit') {
                            _showEditAccountDialog(context, ref, account);
                          } else if (val == 'delete') {
                            _showDeleteAccountDialog(context, ref, account);
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'edit',
                            child: Row(children: [Icon(Icons.edit_outlined, size: 18), SizedBox(width: 8), Text('Edit')]),
                          ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Row(children: [Icon(Icons.delete_outline, color: Colors.red, size: 18), SizedBox(width: 8), Text('Delete', style: TextStyle(color: Colors.red))]),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  void _showEditAccountDialog(BuildContext context, WidgetRef ref, Account account) {
    final theme = Theme.of(context);
    final nameController = TextEditingController(text: account.name);
    final balanceController = TextEditingController(text: account.balance.toStringAsFixed(2));
    final formKey = GlobalKey<FormState>();
    final accountTypes = ['CASH', 'BANK', 'MFS / BKASH', 'CARD', 'OTHER'];
    String selectedType = accountTypes.contains(account.type.toUpperCase())
        ? account.type.toUpperCase()
        : 'CASH';

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: theme.cardTheme.color,
              title: Text('Edit Account', style: TextStyle(color: theme.colorScheme.primary, fontSize: 20, fontWeight: FontWeight.bold)),
              content: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: nameController,
                        decoration: const InputDecoration(labelText: 'Account Name'),
                        validator: (val) => (val == null || val.trim().isEmpty) ? 'Required' : null,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: selectedType,
                        decoration: const InputDecoration(labelText: 'Account Type'),
                        items: accountTypes.map((type) => DropdownMenuItem(value: type, child: Text(type))).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => selectedType = val);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: balanceController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: 'Current Balance',
                          prefixText: '${ref.read(currencyProvider).symbol} ',
                        ),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) return 'Required';
                          if (double.tryParse(val.replaceAll(',', '')) == null) return 'Invalid number';
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('Cancel', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                ),
                ElevatedButton(
                  onPressed: () {
                    if (formKey.currentState!.validate()) {
                      final newBalance = double.tryParse(balanceController.text.replaceAll(',', '')) ?? account.balance;
                      final updated = account.copyWith(
                        name: nameController.text.trim(),
                        balance: newBalance,
                        type: selectedType,
                      );
                      ref.read(accountsProvider.notifier).updateAccount(updated);
                      Navigator.pop(context);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.colorScheme.secondary,
                    foregroundColor: theme.colorScheme.onSecondary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Update', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showDeleteAccountDialog(BuildContext context, WidgetRef ref, Account account) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Account'),
        content: Text('Are you sure you want to delete "${account.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              ref.read(accountsProvider.notifier).deleteAccount(account.id);
              Navigator.pop(context);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _showAddAccountDialog(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final nameController = TextEditingController();
    final balanceController = TextEditingController(text: '0.00');
    final formKey = GlobalKey<FormState>();
    final accountTypes = ['CASH', 'BANK', 'MFS / BKASH', 'CARD', 'OTHER'];
    String selectedType = 'CASH';

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: theme.cardTheme.color,
              title: Text('Add New Account', style: TextStyle(color: theme.colorScheme.primary, fontSize: 20, fontWeight: FontWeight.bold)),
              content: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: nameController,
                        decoration: const InputDecoration(
                          labelText: 'Account Name',
                          hintText: 'e.g. Primary Bank, bKash, Cash',
                        ),
                        validator: (val) => (val == null || val.trim().isEmpty) ? 'Required' : null,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: selectedType,
                        decoration: const InputDecoration(labelText: 'Account Type'),
                        items: accountTypes.map((type) => DropdownMenuItem(value: type, child: Text(type))).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => selectedType = val);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: balanceController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: 'Initial Balance',
                          prefixText: '${ref.read(currencyProvider).symbol} ',
                        ),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) return 'Required';
                          if (double.tryParse(val.replaceAll(',', '')) == null) return 'Invalid number';
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('Cancel', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                ),
                ElevatedButton(
                  onPressed: () {
                    if (formKey.currentState!.validate()) {
                      final balance = double.tryParse(balanceController.text.replaceAll(',', '')) ?? 0.0;
                      ref.read(accountsProvider.notifier).addAccount(
                        nameController.text.trim(),
                        balance,
                        '#10B981',
                        selectedType,
                      );
                      Navigator.pop(context);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.colorScheme.secondary,
                    foregroundColor: theme.colorScheme.onSecondary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Save', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
