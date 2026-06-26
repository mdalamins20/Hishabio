import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/transactions_provider.dart';
import '../../providers/categories_provider.dart';
import '../../models/transaction.dart';
import '../../providers/settings_provider.dart';

import 'transaction_receipt_screen.dart';


class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  String _searchQuery = "";

  @override
  Widget build(BuildContext context) {
    final transactionsAsync = ref.watch(transactionsStreamProvider);
    final categories = ref.watch(categoriesProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        centerTitle: true,
        title: Text('TRANSACTION HISTORY', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26)),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor,
            onPressed: () {},
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: transactionsAsync.when(
        data: (transactions) {
          final filteredItems = transactions
              .where((t) => t.title.toLowerCase().contains(_searchQuery.toLowerCase()))
              .toList();
          filteredItems.sort((a, b) => b.date.compareTo(a.date));

          // Calculate stats for current month
          final now = DateTime.now();
          double totalSpent = 0;
          double savedThisMonth = 0;
          for (var t in transactions) {
            if (t.date.year == now.year && t.date.month == now.month) {
              if (t.type == TransactionType.expense) totalSpent += t.amount;
              if (t.type == TransactionType.income) savedThisMonth += t.amount;
            }
          }
          savedThisMonth -= totalSpent;

          // Group by date
          final grouped = <String, List<Transaction>>{};
          for (var t in filteredItems) {
            final dateStr = DateFormat('yyyy-MM-dd').format(t.date);
            if (!grouped.containsKey(dateStr)) {
              grouped[dateStr] = [];
            }
            grouped[dateStr]!.add(t);
          }
          final listItems = <dynamic>[];
          for (var entry in grouped.entries) {
            listItems.add(entry.key);
            listItems.addAll(entry.value);
            listItems.add('SPACE');
          }

          return ListView.builder(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            itemCount: 4 + listItems.length,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: _buildSearchFilterBar(isDark),
                );
              }
              if (index == 1) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 32),
                  child: _buildStatsGrid(totalSpent, savedThisMonth, isDark),
                );
              }
              if (index == 2) {
                if (filteredItems.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Column(
                        children: [
                          Icon(Icons.history_toggle_off, size: 48, color: isDark ? Colors.white30 : Colors.black26),
                          const SizedBox(height: 8),
                          Text('No transactions found', style: TextStyle(color: isDark ? Colors.white54 : Colors.black54)),
                        ],
                      ),
                    ),
                  );
                }
                return const SizedBox.shrink();
              }
              if (index == 3 + listItems.length) {
                return const SizedBox(height: 100);
              }

              final item = listItems[index - 3];
              if (item is String) {
                if (item == 'SPACE') return const SizedBox(height: 16);
                
                final date = DateTime.parse(item);
                final now = DateTime.now();
                String groupTitle;
                if (date.year == now.year && date.month == now.month && date.day == now.day) {
                  groupTitle = 'TODAY';
                } else if (date.year == now.year && date.month == now.month && date.day == now.day - 1) {
                  groupTitle = 'YESTERDAY';
                } else {
                  groupTitle = DateFormat('MMM dd, yyyy').format(date).toUpperCase();
                }

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: Text(
                    groupTitle,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                      color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant,
                    ),
                  ),
                );
              } else if (item is Transaction) {
                return _buildTransactionItem(item, isDark, categories);
              }
              
              return const SizedBox.shrink();
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, s) => Center(child: Text('Error: $e')),
      ),

    );
  }

  Widget _buildSearchFilterBar(bool isDark) {
    return Row(
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              style: TextStyle(fontSize: 16, color: isDark ? Colors.white : AppTheme.onSurface),
              decoration: InputDecoration(
                hintText: 'Search transactions...',
                hintStyle: TextStyle(color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant),
                prefixIcon: Icon(Icons.search, color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: AppTheme.primaryColor,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(color: AppTheme.primaryColor.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 4)),
            ],
          ),
          child: const Icon(Icons.filter_list, color: Colors.white),
        ),
      ],
    );
  }

  Widget _buildStatsGrid(double spent, double saved, bool isDark) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 112,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? AppTheme.darkTheme.cardTheme.color : AppTheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'TOTAL SPENT',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                    color: isDark ? Colors.white70 : AppTheme.onSurfaceVariant,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${ref.watch(currencyProvider).symbol}${NumberFormat('#,##0.00').format(spent)}',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : AppTheme.primaryColor,
                      fontFamily: 'Inter',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Container(
            height: 112,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.secondaryContainer,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppTheme.secondaryColor.withValues(alpha: 0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'SAVED THIS MONTH',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                    color: AppTheme.onSecondaryContainer,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${saved >= 0 ? '+' : ''}${ref.watch(currencyProvider).symbol}${NumberFormat('#,##0.00').format(saved)}',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.secondaryColor,
                      fontFamily: 'Inter',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // This method is now inlined in the ListView.builder to allow lazy loading
  // Widget _buildTransactionGroup(String dateStr, List<Transaction> txs, bool isDark) {

  Widget _buildTransactionItem(Transaction t, bool isDark, List<dynamic> categories) {
    final isIncome = t.type == TransactionType.income;
    final sign = isIncome ? '+' : '-';
    final amountColor = isIncome ? AppTheme.secondaryColor : AppTheme.primaryColor;

    IconData iconData = Icons.receipt_long;
    Color iconColor = AppTheme.primaryColor;
    Color bgColor = AppTheme.primaryColor.withValues(alpha: 0.1);

    final catName = t.category.trim().toLowerCase();
    
    dynamic matchingCat;
    try {
      matchingCat = categories.firstWhere(
        (c) => c.name.trim().toLowerCase() == catName && c.isIncome == isIncome
      );
    } catch (_) {}

    if (matchingCat != null) {
      // ignore: non_const_argument_for_const_parameter
      iconData = IconData(matchingCat.iconCodePoint, fontFamily: 'MaterialIcons');
      iconColor = Color(matchingCat.colorValue);
      bgColor = iconColor.withValues(alpha: 0.1);
    } else {
      if (catName.contains('food') || catName.contains('eat') || catName.contains('restaurant')) {
        iconData = Icons.restaurant;
        iconColor = Colors.orange[600]!;
        bgColor = Colors.orange[100]!;
      } else if (catName.contains('transport') || catName.contains('bus') || catName.contains('bike') || catName.contains('uber')) {
        iconData = Icons.commute;
        iconColor = Colors.grey[600]!;
        bgColor = Colors.grey[100]!;
      } else if (catName.contains('shop') || catName.contains('buy') || catName.contains('apple')) {
        iconData = Icons.shopping_bag;
        iconColor = Colors.blue[600]!;
        bgColor = Colors.blue[100]!;
      } else if (catName.contains('sub') || catName.contains('movie') || catName.contains('netflix')) {
        iconData = Icons.movie;
        iconColor = Colors.purple[600]!;
        bgColor = Colors.purple[100]!;
      } else if (isIncome) {
        iconData = Icons.payments;
        iconColor = AppTheme.secondaryColor;
        bgColor = AppTheme.secondaryContainer;
      }
    }

    if (isDark) {
      bgColor = iconColor.withValues(alpha: 0.2);
    }

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => TransactionReceiptScreen(
              transaction: t,
              currencySymbol: ref.read(currencyProvider).symbol,
            ),
          ),
        );
      },
      onLongPress: () => _showDeleteDialog(t),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.2)),
          boxShadow: const [
            BoxShadow(color: Color(0x0D0A3D62), blurRadius: 12, offset: Offset(0, 4))
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: bgColor, shape: BoxShape.circle),
              child: Icon(iconData, color: iconColor),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : AppTheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white10 : AppTheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            t.category.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                              color: isDark ? Colors.white70 : AppTheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        DateFormat('hh:mm a').format(t.date),
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white54 : AppTheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Text(
              '$sign${ref.watch(currencyProvider).symbol}${NumberFormat('#,##0.00').format(t.amount)}',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                fontFamily: 'Inter',
                color: amountColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteDialog(Transaction t) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1E293B) : Colors.white,
        title: const Text('Delete Transaction?', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text('This will also adjust your wallet balance automatically.'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            onPressed: () async {
              final adjusted = await ref.read(transactionsProvider.notifier).deleteTransaction(t.id);
              if (!context.mounted) return;
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(adjusted ? 'Transaction deleted & Balance updated!' : 'Transaction deleted. Wallet not found to adjust balance.'),
                  backgroundColor: adjusted ? Colors.green : Colors.orange,
                ),
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
