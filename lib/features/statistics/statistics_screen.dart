import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'dart:math' as math;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../providers/transactions_provider.dart';
import '../../models/transaction.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/settings_provider.dart';
import '../../core/localization/app_localizations.dart';
import '../../providers/profile_manager.dart';
import '../../providers/categories_provider.dart';

class StatisticsScreen extends ConsumerStatefulWidget {
  const StatisticsScreen({super.key});

  @override
  ConsumerState<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends ConsumerState<StatisticsScreen> with SingleTickerProviderStateMixin {
  String _activeRange = 'All';
  int _activeTabIndex = 0; // 0: Overview, 1: Income, 2: Expense, 3: Transactions
  DateTime _selectedMonth = DateTime.now();
  DateTimeRange? _customRange;
  late TabController _tabController;
  String _selectedProfileFilter = 'current';

  final List<Color> _categoryColors = [
    const Color(0xFF6366F1), // Indigo
    const Color(0xFF10B981), // Emerald
    const Color(0xFFF59E0B), // Amber
    const Color(0xFFEF4444), // Red
    const Color(0xFF8B5CF6), // Violet
    const Color(0xFFEC4899), // Pink
    const Color(0xFF06B6D4), // Cyan
    const Color(0xFFF97316), // Orange
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (_activeTabIndex != _tabController.index) {
        setState(() {
          _activeTabIndex = _tabController.index;
        });
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeProfileId = ref.watch(profileManagerProvider).activeProfileId;
    String? fetchProfileId;
    if (_selectedProfileFilter == 'current') {
      fetchProfileId = activeProfileId;
    } else if (_selectedProfileFilter == 'all') {
      fetchProfileId = null;
    } else {
      fetchProfileId = _selectedProfileFilter;
    }
    final transactionsAsync = ref.watch(analyticsTransactionsProvider(fetchProfileId));
    
    final currency = ref.watch(currencyProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          _buildAppBar(context, isDark, theme),
          SliverToBoxAdapter(
            child: transactionsAsync.when(
              data: (transactions) {
                final filtered = _getFilteredTransactions(transactions);
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildFilters(isDark, theme, transactions),
                      const SizedBox(height: 16),
                      _buildRangeSelector(isDark, theme),
                      const SizedBox(height: 24),
                      Text('ANALYTICS', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor, letterSpacing: -0.5)),
                      const SizedBox(height: 16),
                      _buildMainStats(filtered, currency.symbol, isDark),
                      const SizedBox(height: 16),
                      _buildQuickInsights(filtered, currency.symbol, isDark),
                      const SizedBox(height: 32),
                      _buildTabBar(theme, isDark),
                      const SizedBox(height: 24),
                      _buildTabContent(filtered, currency.symbol, isDark, theme),
                      const SizedBox(height: 100),
                    ],
                  ),
                );
              },
              loading: () => const SizedBox(height: 400, child: Center(child: CircularProgressIndicator())),
              error: (e, s) => Center(child: Text('Error: $e')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppBar(BuildContext context, bool isDark, ThemeData theme) {
    return SliverAppBar(
      expandedHeight: 60,
      floating: true,
      pinned: true,
      elevation: 0,
      backgroundColor: theme.scaffoldBackgroundColor,
      centerTitle: true,
      title: Text('STATISTICS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26)),
      actions: [
        IconButton(
          onPressed: () => _generatePDF(context, ref),
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.picture_as_pdf_rounded, size: 20, color: AppTheme.primaryColor),
          ),
        ),
        const SizedBox(width: 12),
      ],
    );
  }

  Widget _buildFilters(bool isDark, ThemeData theme, List<Transaction> transactions) {
    final profileState = ref.watch(profileManagerProvider);
    final activeProfileId = profileState.activeProfileId;
    return _buildDropdownContainer(
      isDark,
      DropdownButton<String>(
        value: _selectedProfileFilter,
        isExpanded: true,
        icon: const Icon(Icons.keyboard_arrow_down_rounded, color: AppTheme.primaryColor),
        dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        underline: const SizedBox(),
        items: [
          DropdownMenuItem(
            value: 'current',
            child: Text('Current Profile', style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
          ),
          DropdownMenuItem(
            value: 'all',
            child: Text('All Profiles', style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
          ),
          ...profileState.profiles.where((p) => p.id != activeProfileId).map((p) {
            return DropdownMenuItem(
              value: p.id,
              child: Text(p.name, style: TextStyle(fontWeight: FontWeight.w600, color: isDark ? Colors.white : Colors.black87)),
            );
          }),
        ],
        onChanged: (val) {
          setState(() {
            _selectedProfileFilter = val!;
          });
        },
      ),
    );
  }

  Widget _buildDropdownContainer(bool isDark, Widget child) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: isDark ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10)],
      ),
      child: DropdownButtonHideUnderline(child: child),
    );
  }

  Widget _buildQuickInsights(List<Transaction> transactions, String symbol, bool isDark) {
    final expenses = transactions.where((t) => t.type == TransactionType.expense).toList();
    final totalExpense = expenses.fold(0.0, (s, t) => s + t.amount);
    
    // Calculate days in period
    int days = 1;
    if (_activeRange == 'Week') {
      days = 7;
    } else if (_activeRange == 'Month') {
      days = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0).day;
    } else if (_activeRange == '6M') {
      days = 180;
    } else if (_activeRange == 'Custom' && _customRange != null) {
      days = _customRange!.end.difference(_customRange!.start).inDays.abs() + 1;
    } else if (_activeRange == 'All') {
      days = transactions.isEmpty ? 1 : DateTime.now().difference(transactions.map((t)=>t.date).reduce((a,b)=>a.isBefore(b)?a:b)).inDays + 1;
    }
    
    final dailyAvg = totalExpense / (days > 0 ? days : 1);
    
    double largestExp = 0;
    if (expenses.isNotEmpty) {
      largestExp = expenses.map((t) => t.amount).reduce(math.max);
    }

    return Row(
      children: [
        Expanded(child: _buildInsightCard('Daily Avg', '$symbol${NumberFormat('#,###').format(dailyAvg)}', Icons.show_chart_rounded, Colors.orange, isDark)),
        const SizedBox(width: 12),
        Expanded(child: _buildInsightCard('Largest', '$symbol${NumberFormat('#,###').format(largestExp)}', Icons.arrow_upward_rounded, Colors.redAccent, isDark)),
      ],
    );
  }

  Widget _buildInsightCard(String title, String value, IconData icon, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: isDark ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10)],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: Colors.grey[500], fontSize: 10, fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(value, style: TextStyle(color: isDark ? Colors.white : Colors.black, fontSize: 14, fontWeight: FontWeight.w900)),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildRangeSelector(bool isDark, ThemeData theme) {
    return Column(
      children: [
        Container(
          height: 50,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: isDark ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10)],
          ),
          child: Row(
            children: ['All', 'Month', 'Week', '6M', 'Custom'].map((range) {
              final isSelected = _activeRange == range;
              return Expanded(
                child: GestureDetector(
                  onTap: () async {
                    if (range == 'Custom') {
                      final picked = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        setState(() {
                          _activeRange = range;
                          _customRange = picked;
                        });
                      }
                    } else {
                      setState(() => _activeRange = range);
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    decoration: BoxDecoration(
                      color: isSelected ? AppTheme.primaryColor : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(
                        context.tr(range.toLowerCase()),
                        style: TextStyle(
                          color: isSelected ? Colors.white : (isDark ? Colors.white54 : Colors.grey[600]),
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        if (_activeRange == 'Month') ...[
            const SizedBox(height: 12),
            _buildMonthPicker(isDark),
        ],
        if (_activeRange == 'Custom' && _customRange != null) ...[
            const SizedBox(height: 12),
            Text(
              '${DateFormat('MMM d').format(_customRange!.start)} - ${DateFormat('MMM d, yyyy').format(_customRange!.end)}',
              style: const TextStyle(color: AppTheme.primaryColor, fontWeight: FontWeight.bold, fontSize: 13),
            ),
        ]
      ],
    );
  }

  Widget _buildMonthPicker(bool isDark) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          onPressed: () => setState(() => _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1)),
          icon: Icon(Icons.chevron_left, color: isDark ? Colors.white30 : Colors.grey),
        ),
        Text(
          DateFormat('MMMM yyyy').format(_selectedMonth),
          style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black),
        ),
        IconButton(
          onPressed: () => setState(() => _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1)),
          icon: Icon(Icons.chevron_right, color: isDark ? Colors.white30 : Colors.grey),
        ),
      ],
    );
  }

  Widget _buildMainStats(List<Transaction> transactions, String symbol, bool isDark) {
    final totalIncome = transactions.where((t) => t.type == TransactionType.income).fold(0.0, (s, t) => s + t.amount);
    final totalExpense = transactions.where((t) => t.type == TransactionType.expense).fold(0.0, (s, t) => s + t.amount);
    final savings = totalIncome - totalExpense;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark 
            ? [const Color(0xFF0F172A), const Color(0xFF1E293B)] 
            : [const Color(0xFF1E293B), const Color(0xFF0F172A)],
          begin: Alignment.topLeft, 
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black26 : const Color(0xFF1E293B).withValues(alpha: 0.2),
            blurRadius: 15,
            offset: const Offset(0, 8),
          )
        ]
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('net_savings').toUpperCase(), style: const TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                  const SizedBox(height: 4),
                  Text('$symbol${NumberFormat('#,###').format(savings)}', style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900)),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
                child: Icon(savings >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded, color: savings >= 0 ? const Color(0xFF10B981) : const Color(0xFFF59E0B), size: 24),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              _buildStatMini(context.tr('income'), totalIncome, symbol, const Color(0xFF10B981)),
              Container(width: 1, height: 40, color: Colors.white10),
              _buildStatMini(context.tr('expense'), totalExpense, symbol, const Color(0xFFF43F5E)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatMini(String label, double amount, String symbol, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: const TextStyle(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text('$symbol${NumberFormat('#,###').format(amount)}', style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }

  Widget _buildTabBar(ThemeData theme, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.05))),
      ),
      child: TabBar(
        controller: _tabController,
        onTap: (index) => setState(() => _activeTabIndex = index),
        indicatorColor: AppTheme.primaryColor,
        indicatorWeight: 3,
        dividerColor: Colors.transparent,
        labelColor: isDark ? Colors.white : const Color(0xFF0F172A),
        unselectedLabelColor: Colors.grey,
        labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        tabs: [
          Tab(text: context.tr('overview')),
          Tab(text: context.tr('income')),
          Tab(text: context.tr('expense')),
          const Tab(text: 'List'),
        ],
      ),
    );
  }

  Widget _buildTabContent(List<Transaction> transactions, String symbol, bool isDark, ThemeData theme) {
    if (_activeTabIndex == 0) return _buildOverviewTab(transactions, symbol, isDark, theme);
    if (_activeTabIndex == 1) return _buildTypeTab(transactions, TransactionType.income, symbol, isDark, theme);
    if (_activeTabIndex == 2) return _buildTypeTab(transactions, TransactionType.expense, symbol, isDark, theme);
    return _buildTransactionsTab(transactions, symbol, isDark, theme);
  }

  Widget _buildTransactionsTab(List<Transaction> transactions, String symbol, bool isDark, ThemeData theme) {
    if (transactions.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(40.0),
          child: Text('No transactions for this period.', style: TextStyle(color: Colors.grey)),
        ),
      );
    }
    
    // Sort transactions by date descending
    final sortedTxs = List<Transaction>.from(transactions)..sort((a, b) => b.date.compareTo(a.date));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader('All Transactions (${sortedTxs.length})', isDark),
        const SizedBox(height: 16),
        ...sortedTxs.map((t) {
          final isIncome = t.type == TransactionType.income;
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: isDark ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10)],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (isIncome ? Colors.green : Colors.red).withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isIncome ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                    color: isIncome ? Colors.green : Colors.red,
                    size: 20,
                  ),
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
                        style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87, fontSize: 14),
                      ),
                      const SizedBox(height: 4),
                      Text('${DateFormat('MMM d').format(t.date)} • ${t.category}', style: TextStyle(color: Colors.grey[500], fontSize: 12)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${isIncome ? '+' : '-'}$symbol${NumberFormat('#,###').format(t.amount)}',
                  style: TextStyle(fontWeight: FontWeight.w900, color: isIncome ? Colors.green : Colors.red, fontSize: 14),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildOverviewTab(List<Transaction> transactions, String symbol, bool isDark, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader('Monthly Comparison', isDark),
        const SizedBox(height: 24),
        _buildBarChart(transactions, isDark),
        const SizedBox(height: 40),
        _buildSectionHeader(context.tr('spending_trend'), isDark),
        const SizedBox(height: 24),
        _buildTrendsChart(transactions, isDark, symbol),
        const SizedBox(height: 40),
        _buildSectionHeader(context.tr('category_distribution'), isDark),
        const SizedBox(height: 24),
        _buildCategoryBreakdown(transactions, symbol, isDark, theme),
      ],
    );
  }

  Widget _buildTypeTab(List<Transaction> transactions, TransactionType type, String symbol, bool isDark, ThemeData theme) {
    final filtered = transactions.where((t) => t.type == type).toList();
    final categories = <String, double>{};
    for (var t in filtered) {
      categories[t.category] = (categories[t.category] ?? 0) + t.amount;
    }
    final sortedCategories = categories.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = filtered.fold(0.0, (s, t) => s + t.amount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader('${type == TransactionType.income ? context.tr('income') : context.tr('expense')} ${context.tr('analysis')}', isDark),
        const SizedBox(height: 24),
        if (sortedCategories.isEmpty)
          Center(child: Padding(padding: const EdgeInsets.all(40), child: Text('No data for this range', style: TextStyle(color: Colors.grey[500]))))
        else ...[
          _buildPieChart(categories, symbol, total, isDark),
          const SizedBox(height: 40),
          ...sortedCategories.map((e) => _buildCategoryRow(e.key, e.value, total, symbol, isDark, theme)),
        ],
      ],
    );
  }

  Widget _buildBarChart(List<Transaction> transactions, bool isDark) {
    final income = transactions.where((t) => t.type == TransactionType.income).fold(0.0, (s, t) => s + t.amount);
    final expense = transactions.where((t) => t.type == TransactionType.expense).fold(0.0, (s, t) => s + t.amount);
    final total = income + expense;
    final symbol = ref.watch(currencyProvider).symbol;

    if (total == 0) {
      return Container(
        height: 240,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: isDark ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10)],
        ),
        child: Text('No data available', style: TextStyle(color: Colors.grey[500])),
      );
    }

    return Container(
      height: 280,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: isDark ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10)],
      ),
      child: Column(
        children: [
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    sectionsSpace: 6,
                    centerSpaceRadius: 65,
                    startDegreeOffset: -90,
                    sections: [
                      if (income > 0)
                        PieChartSectionData(
                          color: const Color(0xFF10B981),
                          value: income,
                          radius: 20,
                          showTitle: false,
                        ),
                      if (expense > 0)
                        PieChartSectionData(
                          color: const Color(0xFFF43F5E),
                          value: expense,
                          radius: 20,
                          showTitle: false,
                        ),
                    ],
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Net Balance', style: TextStyle(color: isDark ? Colors.white54 : Colors.grey[600], fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('$symbol${NumberFormat.compact().format(income - expense)}', style: TextStyle(color: isDark ? Colors.white : const Color(0xFF0F172A), fontSize: 24, fontWeight: FontWeight.w900)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildLegendItem('Income', income, total, const Color(0xFF10B981), isDark, symbol),
              _buildLegendItem('Expense', expense, total, const Color(0xFFF43F5E), isDark, symbol),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildLegendItem(String label, double amount, double total, Color color, bool isDark, String symbol) {
    final percentage = total > 0 ? (amount / total * 100) : 0;
    return Row(
      children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: isDark ? Colors.white70 : Colors.grey[800], fontSize: 12, fontWeight: FontWeight.bold)),
            Text('${percentage.toStringAsFixed(0)}% ($symbol${NumberFormat.compact().format(amount)})', style: TextStyle(color: isDark ? Colors.white54 : Colors.grey[600], fontSize: 10)),
          ],
        )
      ],
    );
  }

  Widget _buildTrendsChart(List<Transaction> transactions, bool isDark, String symbol) {
    final spots = _getLineChartData(transactions);
    
    return Container(
      height: 240,
      width: double.infinity,
      padding: const EdgeInsets.only(right: 20, top: 20, left: 20, bottom: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: isDark ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10)],
      ),
      child: spots.isEmpty
          ? Center(child: Text('No trend data', style: TextStyle(color: Colors.grey[500])))
          : LineChart(
              LineChartData(
                lineTouchData: LineTouchData(
                  handleBuiltInTouches: true,
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (spot) => isDark ? const Color(0xFF334155) : Colors.grey.shade800,
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        return LineTooltipItem(
                          '$symbol${NumberFormat('#,###').format(spot.y)}',
                          TextStyle(color: spot.barIndex == 0 ? const Color(0xFF10B981) : const Color(0xFFF43F5E), fontWeight: FontWeight.bold, fontSize: 14),
                        );
                      }).toList();
                    },
                  ),
                ),
                gridData: const FlGridData(show: false),
                titlesData: FlTitlesData(
                  show: true,
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      getTitlesWidget: (value, meta) {
                        if (value.toInt() % 5 != 0) return const SizedBox();
                        return Padding(
                          padding: const EdgeInsets.only(top: 8.0),
                          child: Text('D${value.toInt()}', style: TextStyle(color: Colors.grey[400], fontSize: 10, fontWeight: FontWeight.bold)),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  _buildLineBarData(spots.map((s) => s.x).toList(), spots.map((s) => s.y).toList(), const Color(0xFF10B981)),
                  _buildLineBarData(spots.map((s) => s.x).toList(), spots.map((s) => s.z).toList(), const Color(0xFFF43F5E)),
                ],
              ),
            ),
    );
  }

  LineChartBarData _buildLineBarData(List<double> x, List<double> y, Color color) {
    return LineChartBarData(
      spots: List.generate(x.length, (i) => FlSpot(x[i], y[i])),
      isCurved: true,
      curveSmoothness: 0.35,
      color: color,
      barWidth: 3,
      isStrokeCapRound: true,
      dotData: const FlDotData(show: false),
      belowBarData: BarAreaData(
        show: true,
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.25),
            color.withValues(alpha: 0.0),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
    );
  }

  Widget _buildPieChart(Map<String, double> data, String symbol, double total, bool isDark) {
    return SizedBox(
      height: 200,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              sectionsSpace: 4,
              centerSpaceRadius: 60,
              sections: data.keys.toList().asMap().entries.map((entry) {
                final amount = data[entry.value]!;
                final color = _categoryColors[entry.key % _categoryColors.length];
                return PieChartSectionData(color: color, value: amount, radius: 25, title: '', showTitle: false);
              }).toList(),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(context.tr('total'), style: const TextStyle(color: Colors.grey, fontSize: 12)),
              Text('$symbol${NumberFormat.compact().format(total)}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 24, color: isDark ? Colors.white : const Color(0xFF0F172A))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryBreakdown(List<Transaction> transactions, String symbol, bool isDark, ThemeData theme) {
    final expenses = transactions.where((t) => t.type == TransactionType.expense).toList();
    final categories = <String, double>{};
    for (var t in expenses) {
      categories[t.category] = (categories[t.category] ?? 0) + t.amount;
    }
    final sorted = categories.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = expenses.fold(0.0, (s, t) => s + t.amount);

    return Column(
      children: sorted.take(8).map((e) => _buildCategoryRow(e.key, e.value, total, symbol, isDark, theme)).toList(),
    );
  }

  Widget _buildCategoryRow(String name, double amount, double total, String symbol, bool isDark, ThemeData theme) {
    final percentage = total > 0 ? (amount / total) : 0.0;
    
    final allCategories = ref.read(categoriesProvider);
    final categoryModel = allCategories.where((c) => c.name == name || c.id == name).firstOrNull;
    
    IconData iconData = Icons.category_rounded;
    Color iconColor = _categoryColors[name.length % _categoryColors.length];
    
    if (categoryModel != null) {
      // ignore: non_const_argument_for_const_parameter
      iconData = IconData(categoryModel.iconCodePoint, fontFamily: 'MaterialIcons');
      iconColor = Color(categoryModel.colorValue);
    } else {
      final n = name.toLowerCase();
      if (n.contains('food') || n.contains('eat')) { iconData = Icons.restaurant; iconColor = Colors.orange; }
      else if (n.contains('transport') || n.contains('ride') || n.contains('bus')) { iconData = Icons.commute; iconColor = Colors.blue; }
      else if (n.contains('shop') || n.contains('buy')) { iconData = Icons.shopping_bag; iconColor = Colors.purple; }
      else if (n.contains('health') || n.contains('med')) { iconData = Icons.medical_services; iconColor = Colors.red; }
      else if (n.contains('bill') || n.contains('util')) { iconData = Icons.receipt_long; iconColor = Colors.teal; }
      else if (n.contains('home') || n.contains('rent')) { iconData = Icons.home; iconColor = Colors.indigo; }
      else if (n.contains('sal') || n.contains('income')) { iconData = Icons.attach_money; iconColor = Colors.green; }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          Row(
            children: [
              Container(width: 36, height: 36, decoration: BoxDecoration(color: iconColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)), child: Center(child: Icon(iconData, color: iconColor, size: 18))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(name, style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black, fontSize: 14)),
                        Text('$symbol${NumberFormat('#,###').format(amount)}', style: TextStyle(fontWeight: FontWeight.w900, color: isDark ? Colors.white : Colors.black, fontSize: 14)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(value: percentage, backgroundColor: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey[200], valueColor: AlwaysStoppedAnimation(iconColor), minHeight: 6),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text('${(percentage * 100).toStringAsFixed(0)}%', style: const TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: isDark ? Colors.white : const Color(0xFF0F172A), letterSpacing: -0.5)),
    );
  }

  List<Transaction> _getFilteredTransactions(List<Transaction> all) {
    if (_activeRange == 'All') return all;

    final now = DateTime.now();

    if (_activeRange == 'Custom' && _customRange != null) {
      final start = DateTime(_customRange!.start.year, _customRange!.start.month, _customRange!.start.day, 0, 0, 0);
      final end = DateTime(_customRange!.end.year, _customRange!.end.month, _customRange!.end.day, 23, 59, 59);
      return all.where((t) => !t.date.isBefore(start) && !t.date.isAfter(end)).toList();
    }

    if (_activeRange == 'Week') {
      final start = now.subtract(const Duration(days: 7));
      return all.where((t) => !t.date.isBefore(start)).toList();
    }

    if (_activeRange == 'Month') {
      final start = DateTime(_selectedMonth.year, _selectedMonth.month, 1, 0, 0, 0);
      final nextMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 1);
      final end = nextMonth.subtract(const Duration(seconds: 1));
      return all.where((t) => !t.date.isBefore(start) && !t.date.isAfter(end)).toList();
    }

    if (_activeRange == '6M') {
      final start = DateTime(now.year, now.month - 6, now.day, 0, 0, 0);
      return all.where((t) => !t.date.isBefore(start)).toList();
    }

    return all;
  }

  List<_Point3D> _getLineChartData(List<Transaction> transactions) {
    final grouped = <int, List<Transaction>>{};
    for (var t in transactions) {
        final day = t.date.day;
        grouped[day] = (grouped[day] ?? [])..add(t);
    }
    final sorted = grouped.keys.toList()..sort();
    return sorted.map((d) {
        final dayTxs = grouped[d]!;
        final inc = dayTxs.where((t) => t.type == TransactionType.income).fold(0.0, (s, t) => s + t.amount);
        final exp = dayTxs.where((t) => t.type == TransactionType.expense).fold(0.0, (s, t) => s + t.amount);
        return _Point3D(d.toDouble(), inc, exp);
    }).toList();
  }

  Future<void> _generatePDF(BuildContext context, WidgetRef ref) async {
    final transactions = ref.read(transactionsProvider);
    final filtered = _getFilteredTransactions(transactions);
    final currency = ref.read(currencyProvider).symbol;
    
    final totalIncome = filtered.where((t) => t.type == TransactionType.income).fold(0.0, (s, t) => s + t.amount);
    final totalExpense = filtered.where((t) => t.type == TransactionType.expense).fold(0.0, (s, t) => s + t.amount);
    final netSavings = totalIncome - totalExpense;

    final pdf = pw.Document();
    
    try {
      // Load Bengali font from PdfGoogleFonts to ensure PDF parser compatibility
      final font = await PdfGoogleFonts.hindSiliguriRegular();
      final boldFont = await PdfGoogleFonts.hindSiliguriBold();
      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          theme: pw.ThemeData.withFont(base: font, bold: boldFont),
          build: (pw.Context context) => [
            // Header Section
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('SmartWallet', style: pw.TextStyle(fontSize: 28, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF6366F1))),
                  pw.Text('Analytics & Transaction Report', style: pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('Report Date: ${DateFormat('MMM d, yyyy').format(DateTime.now())}', style: const pw.TextStyle(fontSize: 10)),
                  pw.Text('Range: $_activeRange', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 20),
          pw.Divider(thickness: 1, color: PdfColors.grey300),
          pw.SizedBox(height: 24),

          // Summary Cards Section
          pw.Row(
            children: [
              _buildPdfSummaryCard('Total Income', '$currency ${NumberFormat('#,###').format(totalIncome)}', PdfColors.green100, PdfColors.green900),
              pw.SizedBox(width: 12),
              _buildPdfSummaryCard('Total Expense', '$currency ${NumberFormat('#,###').format(totalExpense)}', PdfColors.red100, PdfColors.red900),
              pw.SizedBox(width: 12),
              _buildPdfSummaryCard('Net Savings', '$currency ${NumberFormat('#,###').format(netSavings)}', PdfColors.indigo100, PdfColors.indigo900),
            ],
          ),
          pw.SizedBox(height: 32),

          // Table Header
          pw.Text('Transaction Details', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
          pw.SizedBox(height: 12),

          // Data Table
          pw.TableHelper.fromTextArray(
            headers: ['Date', 'Title', 'Category', 'Type', 'Amount'],
            headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, font: boldFont),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF6366F1)),
            rowDecoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey200, width: 0.5))),
            cellAlignment: pw.Alignment.centerLeft,
            cellHeight: 30,
            columnWidths: {
              0: const pw.FixedColumnWidth(80),
              1: const pw.FlexColumnWidth(2),
              2: const pw.FlexColumnWidth(1.2),
              3: const pw.FixedColumnWidth(70),
              4: const pw.FixedColumnWidth(90),
            },
            headerHeight: 35,
            cellStyle: pw.TextStyle(fontSize: 10, font: font),
            cellAlignments: {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerLeft,
              2: pw.Alignment.centerLeft,
              3: pw.Alignment.centerLeft,
              4: pw.Alignment.centerRight,
            },
            data: filtered.map((t) => [
              DateFormat('yyyy-MM-dd').format(t.date),
              t.title,
              t.category,
              t.type.name.toUpperCase(),
              '$currency ${t.amount.toStringAsFixed(2)}',
            ]).toList(),
          ),
          
          pw.SizedBox(height: 40),
          pw.Divider(thickness: 0.5, color: PdfColors.grey300),
          pw.SizedBox(height: 10),
          pw.Center(
            child: pw.Text('Thank you for using Hishabio - Your secure finance partner', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey500, fontStyle: pw.FontStyle.italic)),
          ),
        ],
      ),
    );

      await Printing.layoutPdf(onLayout: (PdfPageFormat format) async => pdf.save());
    } catch (e, stacktrace) {
      debugPrint('PDF Error: $e');
      debugPrint('PDF Stacktrace: $stacktrace');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to generate PDF: $e'),
            backgroundColor: Colors.red,
          )
        );
      }
    }
  }

  pw.Widget _buildPdfSummaryCard(String label, String value, PdfColor bgColor, PdfColor textColor) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(
          color: bgColor,
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label, style: pw.TextStyle(fontSize: 10, color: textColor.flatten())),
            pw.SizedBox(height: 4),
            pw.Text(value, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: textColor)),
          ],
        ),
      ),
    );
  }
}

class _Point3D {
  final double x; final double y; final double z;
  _Point3D(this.x, this.y, this.z);
}
