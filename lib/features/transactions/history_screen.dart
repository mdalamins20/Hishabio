import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../providers/transactions_provider.dart';
import '../../providers/categories_provider.dart';
import '../../models/transaction.dart';
import '../../models/category_model.dart';
import '../../providers/profile_manager.dart';
import '../../providers/settings_provider.dart';
import '../../services/shared_sync_metadata.dart';

import 'transaction_receipt_screen.dart';
import 'add_transaction_screen.dart';


class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

enum TransactionFilter { all, income, expense }
enum TransactionSort { dateDesc, dateAsc, amountDesc, amountAsc }
enum DateRangeFilter { all, today, thisWeek, thisMonth, custom }

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  String _searchQuery = "";
  TransactionFilter _currentFilter = TransactionFilter.all;
  TransactionSort _currentSort = TransactionSort.dateDesc;
  String? _selectedCategory;
  DateRangeFilter _dateRangeFilter = DateRangeFilter.all;
  DateTimeRange? _customDateRange;

  @override
  Widget build(BuildContext context) {
    final transactionsAsync = ref.watch(transactionsStreamProvider);
    final categories = ref.watch(categoriesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        centerTitle: true,
        title: Text('TRANSACTION HISTORY', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: theme.colorScheme.onSurface.withValues(alpha: 0.5))),
        actions: const [
          SizedBox(width: 8),
        ],
      ),
      body: transactionsAsync.when(
        data: (transactions) {
          var filteredItems = transactions
              .where((t) => t.title.toLowerCase().contains(_searchQuery.toLowerCase()))
              .toList();

          // Filter by transaction type
          if (_currentFilter != TransactionFilter.all) {
            filteredItems = filteredItems.where((t) {
              if (_currentFilter == TransactionFilter.income) return t.type == TransactionType.income;
              if (_currentFilter == TransactionFilter.expense) return t.type == TransactionType.expense;
              return true;
            }).toList();
          }

          // Filter by category
          if (_selectedCategory != null) {
            filteredItems = filteredItems.where((t) =>
              t.category.toLowerCase() == _selectedCategory!.toLowerCase()
            ).toList();
          }

          // Filter by date range
          final now = DateTime.now();
          if (_dateRangeFilter == DateRangeFilter.today) {
            final start = DateTime(now.year, now.month, now.day);
            final end = DateTime(now.year, now.month, now.day, 23, 59, 59);
            filteredItems = filteredItems.where((t) => !t.date.isBefore(start) && !t.date.isAfter(end)).toList();
          } else if (_dateRangeFilter == DateRangeFilter.thisWeek) {
            final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
            final start = DateTime(startOfWeek.year, startOfWeek.month, startOfWeek.day);
            final end = DateTime(now.year, now.month, now.day, 23, 59, 59);
            filteredItems = filteredItems.where((t) => !t.date.isBefore(start) && !t.date.isAfter(end)).toList();
          } else if (_dateRangeFilter == DateRangeFilter.thisMonth) {
            final start = DateTime(now.year, now.month, 1);
            final end = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
            filteredItems = filteredItems.where((t) => !t.date.isBefore(start) && !t.date.isAfter(end)).toList();
          } else if (_dateRangeFilter == DateRangeFilter.custom && _customDateRange != null) {
            final start = DateTime(_customDateRange!.start.year, _customDateRange!.start.month, _customDateRange!.start.day);
            final end = DateTime(_customDateRange!.end.year, _customDateRange!.end.month, _customDateRange!.end.day, 23, 59, 59);
            filteredItems = filteredItems.where((t) => !t.date.isBefore(start) && !t.date.isAfter(end)).toList();
          }

          // Sort
          filteredItems.sort((a, b) {
            switch (_currentSort) {
              case TransactionSort.dateDesc:
                return b.date.compareTo(a.date);
              case TransactionSort.dateAsc:
                return a.date.compareTo(b.date);
              case TransactionSort.amountDesc:
                return b.amount.compareTo(a.amount);
              case TransactionSort.amountAsc:
                return a.amount.compareTo(b.amount);
            }
          });

          // Calculate stats for filtered transactions
          double totalSpent = 0;
          double totalIncome = 0;
          for (var t in filteredItems) {
            if (t.isTransfer) continue;
            if (t.type == TransactionType.expense) totalSpent += t.amount;
            if (t.type == TransactionType.income) totalIncome += t.amount;
          }
          final netBalance = totalIncome - totalSpent;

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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSearchFilterBar(theme, categories),
                      _buildActiveFiltersChips(theme),
                    ],
                  ),
                );
              }
              if (index == 1) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 32),
                  child: _buildStatsGrid(totalSpent, netBalance, theme),
                );
              }
              if (index == 2) {
                if (filteredItems.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Column(
                        children: [
                          Icon(Icons.history_toggle_off, size: 48, color: theme.colorScheme.onSurface.withValues(alpha: 0.2)),
                          const SizedBox(height: 8),
                          Text('No transactions found', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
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
                final today = DateTime(now.year, now.month, now.day);
                final yesterday = today.subtract(const Duration(days: 1));
                final itemDate = DateTime(date.year, date.month, date.day);

                String groupTitle;
                if (itemDate == today) {
                  groupTitle = 'TODAY';
                } else if (itemDate == yesterday) {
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
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              } else if (item is Transaction) {
                return _buildTransactionItem(item, theme, categories);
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

  Widget _buildActiveFiltersChips(ThemeData theme) {
    final chips = <Widget>[];

    if (_currentFilter != TransactionFilter.all) {
      chips.add(
        _buildActiveFilterChip(
          label: _currentFilter.name.toUpperCase(),
          onDeleted: () => setState(() => _currentFilter = TransactionFilter.all),
          theme: theme,
        ),
      );
    }

    if (_selectedCategory != null) {
      chips.add(
        _buildActiveFilterChip(
          label: _selectedCategory!,
          onDeleted: () => setState(() => _selectedCategory = null),
          theme: theme,
        ),
      );
    }

    if (_dateRangeFilter != DateRangeFilter.all) {
      String dateLabel = '';
      switch (_dateRangeFilter) {
        case DateRangeFilter.today: dateLabel = 'Today'; break;
        case DateRangeFilter.thisWeek: dateLabel = 'This Week'; break;
        case DateRangeFilter.thisMonth: dateLabel = 'This Month'; break;
        case DateRangeFilter.custom:
          if (_customDateRange != null) {
            dateLabel = '${DateFormat('MMM d').format(_customDateRange!.start)} - ${DateFormat('MMM d').format(_customDateRange!.end)}';
          } else {
            dateLabel = 'Custom Range';
          }
          break;
        case DateRangeFilter.all: break;
      }
      chips.add(
        _buildActiveFilterChip(
          label: dateLabel,
          onDeleted: () => setState(() {
            _dateRangeFilter = DateRangeFilter.all;
            _customDateRange = null;
          }),
          theme: theme,
        ),
      );
    }

    if (chips.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            ...chips,
            const SizedBox(width: 4),
            TextButton(
              onPressed: () {
                setState(() {
                  _currentFilter = TransactionFilter.all;
                  _selectedCategory = null;
                  _dateRangeFilter = DateRangeFilter.all;
                  _customDateRange = null;
                  _currentSort = TransactionSort.dateDesc;
                });
              },
              child: Text(
                'Clear All',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveFilterChip({required String label, required VoidCallback onDeleted, required ThemeData theme}) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onDeleted,
            child: Icon(Icons.close, size: 14, color: theme.colorScheme.primary),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchFilterBar(ThemeData theme, List<CategoryModel> categories) {
    final bool hasActiveFilter = _currentFilter != TransactionFilter.all ||
        _selectedCategory != null ||
        _dateRangeFilter != DateRangeFilter.all ||
        _currentSort != TransactionSort.dateDesc;

    return Row(
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: theme.cardTheme.color,
              borderRadius: BorderRadius.circular(12),
            ),
            child: TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              style: TextStyle(fontSize: 16, color: theme.colorScheme.onSurface),
              decoration: InputDecoration(
                hintText: 'Search transactions...',
                hintStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                prefixIcon: Icon(Icons.search, color: theme.colorScheme.onSurfaceVariant),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        GestureDetector(
          onTap: () => _showFilterBottomSheet(context, theme, categories),
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(color: theme.colorScheme.primary.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 4)),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(Icons.filter_list, color: theme.colorScheme.onPrimary),
                if (hasActiveFilter)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.secondary,
                        shape: BoxShape.circle,
                        border: Border.all(color: theme.colorScheme.primary, width: 2),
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

  void _showFilterBottomSheet(BuildContext context, ThemeData theme, List<CategoryModel> categories) {
    var modalFilter = _currentFilter;
    var modalSort = _currentSort;
    var modalSelectedCategory = _selectedCategory;
    var modalDateRangeFilter = _dateRangeFilter;
    var modalCustomDateRange = _customDateRange;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.85,
            ),
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
            decoration: BoxDecoration(
              color: theme.cardTheme.color,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Filter & Sort', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface)),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () {
                            setModalState(() {
                              modalFilter = TransactionFilter.all;
                              modalSort = TransactionSort.dateDesc;
                              modalSelectedCategory = null;
                              modalDateRangeFilter = DateRangeFilter.all;
                              modalCustomDateRange = null;
                            });
                          },
                          child: Text('Reset', style: TextStyle(color: theme.colorScheme.error, fontWeight: FontWeight.bold)),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Transaction Type
                        Text('TRANSACTION TYPE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurfaceVariant, letterSpacing: 1.2)),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: TransactionFilter.values.map((f) {
                            final isSelected = modalFilter == f;
                            return ChoiceChip(
                              label: Text(f.name.toUpperCase()),
                              selected: isSelected,
                              onSelected: (val) {
                                setModalState(() => modalFilter = f);
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 24),

                        // 2. Date Range
                        Text('DATE RANGE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurfaceVariant, letterSpacing: 1.2)),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('ALL TIME'),
                              selected: modalDateRangeFilter == DateRangeFilter.all,
                              onSelected: (val) => setModalState(() => modalDateRangeFilter = DateRangeFilter.all),
                            ),
                            ChoiceChip(
                              label: const Text('TODAY'),
                              selected: modalDateRangeFilter == DateRangeFilter.today,
                              onSelected: (val) => setModalState(() => modalDateRangeFilter = DateRangeFilter.today),
                            ),
                            ChoiceChip(
                              label: const Text('THIS WEEK'),
                              selected: modalDateRangeFilter == DateRangeFilter.thisWeek,
                              onSelected: (val) => setModalState(() => modalDateRangeFilter = DateRangeFilter.thisWeek),
                            ),
                            ChoiceChip(
                              label: const Text('THIS MONTH'),
                              selected: modalDateRangeFilter == DateRangeFilter.thisMonth,
                              onSelected: (val) => setModalState(() => modalDateRangeFilter = DateRangeFilter.thisMonth),
                            ),
                            ChoiceChip(
                              label: Text(modalDateRangeFilter == DateRangeFilter.custom && modalCustomDateRange != null
                                  ? '${DateFormat('MMM d').format(modalCustomDateRange!.start)} - ${DateFormat('MMM d').format(modalCustomDateRange!.end)}'
                                  : 'CUSTOM RANGE'),
                              selected: modalDateRangeFilter == DateRangeFilter.custom,
                              onSelected: (val) async {
                                final picked = await showDateRangePicker(
                                  context: context,
                                  initialDateRange: modalCustomDateRange ?? DateTimeRange(
                                    start: DateTime.now().subtract(const Duration(days: 7)),
                                    end: DateTime.now(),
                                  ),
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime(2100),
                                );
                                if (picked != null) {
                                  setModalState(() {
                                    modalDateRangeFilter = DateRangeFilter.custom;
                                    modalCustomDateRange = picked;
                                  });
                                }
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),

                        // 3. Category Filter
                        Text('CATEGORY', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurfaceVariant, letterSpacing: 1.2)),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('ALL CATEGORIES'),
                              selected: modalSelectedCategory == null,
                              onSelected: (val) => setModalState(() => modalSelectedCategory = null),
                            ),
                            ...categories.map((c) {
                              final isSelected = modalSelectedCategory?.toLowerCase() == c.name.toLowerCase();
                              return ChoiceChip(
                                label: Text(c.name),
                                selected: isSelected,
                                onSelected: (val) {
                                  setModalState(() {
                                    modalSelectedCategory = val ? c.name : null;
                                  });
                                },
                              );
                            }),
                          ],
                        ),
                        const SizedBox(height: 24),

                        // 4. Sort By
                        Text('SORT BY', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurfaceVariant, letterSpacing: 1.2)),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: TransactionSort.values.map((s) {
                            final isSelected = modalSort == s;
                            String label = '';
                            switch (s) {
                              case TransactionSort.dateDesc: label = 'NEWEST FIRST'; break;
                              case TransactionSort.dateAsc: label = 'OLDEST FIRST'; break;
                              case TransactionSort.amountDesc: label = 'HIGHEST AMOUNT'; break;
                              case TransactionSort.amountAsc: label = 'LOWEST AMOUNT'; break;
                            }
                            return ChoiceChip(
                              label: Text(label),
                              selected: isSelected,
                              onSelected: (val) {
                                setModalState(() => modalSort = s);
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _currentFilter = modalFilter;
                        _currentSort = modalSort;
                        _selectedCategory = modalSelectedCategory;
                        _dateRangeFilter = modalDateRangeFilter;
                        _customDateRange = modalCustomDateRange;
                      });
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: const Text('Apply Filters', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatsGrid(double spent, double saved, ThemeData theme) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 112,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.cardTheme.color,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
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
                    color: theme.colorScheme.onSurfaceVariant,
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
                      color: theme.colorScheme.onSurface,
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
              color: theme.colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: theme.colorScheme.secondary.withValues(alpha: 0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _dateRangeFilter == DateRangeFilter.thisMonth ? 'SAVED THIS MONTH' : 'NET BALANCE',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                    color: theme.colorScheme.onSecondaryContainer,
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
                      color: theme.colorScheme.secondary,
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

  Widget _buildTransactionItem(Transaction t, ThemeData theme, List<dynamic> categories) {
    final isIncome = t.type == TransactionType.income;
    final sign = isIncome ? '+' : '-';
    final amountColor = isIncome ? theme.colorScheme.secondary : theme.colorScheme.primary;

    IconData iconData = Icons.receipt_long;
    Color iconColor = theme.colorScheme.primary;
    Color bgColor = theme.colorScheme.primary.withValues(alpha: 0.1);

    final catName = t.category.trim().toLowerCase();
    
    if (t.isTransfer) {
      iconData = Icons.swap_horiz_rounded;
      iconColor = const Color(0xFF6366F1);
      bgColor = const Color(0xFF6366F1).withValues(alpha: 0.1);
    } else {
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
          iconColor = theme.colorScheme.secondary;
          bgColor = theme.colorScheme.secondaryContainer;
        }
      }
    }

    if (theme.brightness == Brightness.dark) {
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
      onLongPress: () => _showTransactionOptions(t),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.cardTheme.color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
          boxShadow: [
            BoxShadow(color: theme.colorScheme.shadow.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4))
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainer,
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
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        DateFormat('hh:mm a').format(t.date),
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Builder(
                        builder: (_) {
                          final activeProfile = ref.watch(profileManagerProvider).activeProfile;
                          if (activeProfile == null || !activeProfile.isShared) return const SizedBox.shrink();
                          final author = SharedSyncMetadata.getUpdatedBy(activeProfile.id, 'transactions', t.id);
                          if (author == null) return const SizedBox.shrink();
                          return Flexible(
                            child: Text(
                              ' • by $author',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF0A3D62).withValues(alpha: 0.78),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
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

  void _showTransactionOptions(Transaction t) {
    final theme = Theme.of(context);
    final isReadOnlyViewer = ref.read(profileManagerProvider).activeProfile?.isReadOnlyViewer == true;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Material(
          color: theme.cardTheme.color ?? theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: Icon(Icons.receipt_long_rounded, color: theme.colorScheme.primary),
                    title: const Text('View Receipt'),
                    onTap: () {
                      Navigator.pop(context);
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
                  ),
                  if (!isReadOnlyViewer) ...[
                    ListTile(
                      leading: Icon(Icons.edit_outlined, color: theme.colorScheme.secondary),
                      title: const Text('Edit Transaction'),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => AddTransactionScreen(existingTransaction: t),
                          ),
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.delete_outline, color: Colors.red),
                      title: const Text('Delete Transaction', style: TextStyle(color: Colors.red)),
                      onTap: () {
                        Navigator.pop(context);
                        _showDeleteDialog(t);
                      },
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      child: Row(
                        children: [
                          Icon(Icons.visibility_outlined, size: 16, color: theme.colorScheme.onSurfaceVariant),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'View-Only shared profile — editing and deleting are disabled.',
                              style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showDeleteDialog(Transaction t) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).cardTheme.color,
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
