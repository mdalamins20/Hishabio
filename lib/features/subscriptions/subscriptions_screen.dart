import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../core/utils/currency_formatter.dart';
import '../../models/subscription.dart';
import '../../providers/subscriptions_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/accounts_provider.dart';
import '../../core/theme/app_theme.dart';

import '../../core/localization/app_localizations.dart';

class SubscriptionsScreen extends ConsumerWidget {
  const SubscriptionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subscriptions = ref.watch(subscriptionsProvider);
    final currency = ref.watch(currencyProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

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
        title: Text('SUBSCRIPTIONS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26)),
      ),
      body: subscriptions.isEmpty
          ? _buildEmptyState(context, isDark)
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
              itemCount: subscriptions.length,
              itemBuilder: (context, index) => _buildSubscriptionCard(context, ref, subscriptions[index], currency.symbol, isDark, theme),
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => _showAddSubscriptionDialog(context, ref, isDark, theme),
        backgroundColor: AppTheme.primaryColor,
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(context.tr('add_new'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.subscriptions_outlined, size: 100, color: isDark ? Colors.white10 : Colors.grey[300]),
          const SizedBox(height: 20),
          Text(
            context.tr('no_transactions'), 
            style: TextStyle(
              fontSize: 18, 
              color: isDark ? Colors.white24 : Colors.grey[600], 
              fontWeight: FontWeight.bold
            )
          ),
          const SizedBox(height: 10),
          Text('Track your Netflix, Spotify and more...', style: TextStyle(color: isDark ? Colors.white12 : Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildSubscriptionCard(BuildContext context, WidgetRef ref, Subscription sub, String symbol, bool isDark, ThemeData theme) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(24),
        boxShadow: isDark ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 20, offset: const Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onLongPress: () => _confirmDelete(context, ref, sub, isDark),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 16, 20),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _getCategoryColor(sub.category).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(_getCategoryIcon(sub.category), color: _getCategoryColor(sub.category)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sub.title, 
                          style: TextStyle(
                            fontWeight: FontWeight.bold, 
                            fontSize: 16,
                            color: isDark ? Colors.white : Colors.black
                          )
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${context.tr('next_payment')}: ${DateFormat('MMM dd, yyyy').format(sub.nextRenewal)}',
                          style: TextStyle(color: isDark ? Colors.white38 : Colors.grey[600], fontSize: 13),
                        ),
                        const SizedBox(height: 8),
                        SubscriptionCountdown(targetDate: sub.nextRenewal),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$symbol${NumberFormat('#,##0').format(sub.amount)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w900, 
                          fontSize: 18,
                          color: isDark ? Colors.white : Colors.black
                        ),
                      ),
                      const SizedBox(height: 8),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 24),
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(4),
                        onPressed: () => _confirmDelete(context, ref, sub, isDark),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showAddSubscriptionDialog(BuildContext context, WidgetRef ref, bool isDark, ThemeData theme) {
    final titleController = TextEditingController();
    final amountController = TextEditingController();
    DateTime? selectedDate;
    String selectedFrequency = 'Monthly';
    String selectedCategory = 'Entertainment';
    
    final rawAccounts = ref.read(accountsProvider);
    final seenIds = <String>{};
    final accounts = rawAccounts.where((a) => seenIds.add(a.id)).toList();
    String? selectedAccountId = accounts.isNotEmpty ? accounts.first.id : null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32))
          ),
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 24, right: 24, top: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('subscriptions'), 
                style: TextStyle(
                  fontSize: 22, 
                  fontWeight: FontWeight.bold, 
                  color: isDark ? Colors.white : Colors.black
                )
              ),
              const SizedBox(height: 24),
              TextField(
                controller: titleController,
                style: TextStyle(color: isDark ? Colors.white : Colors.black),
                decoration: InputDecoration(
                  hintText: context.tr('service_name'),
                  hintStyle: TextStyle(color: isDark ? Colors.white24 : Colors.grey),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF0F172A) : Colors.grey[100],
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [CurrencyInputFormatter()],
                      style: TextStyle(color: isDark ? Colors.white : Colors.black),
                      decoration: InputDecoration(
                        hintText: context.tr('amount'),
                        hintStyle: TextStyle(color: isDark ? Colors.white24 : Colors.grey),
                        filled: true,
                        fillColor: isDark ? const Color(0xFF0F172A) : Colors.grey[100],
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(color: isDark ? const Color(0xFF0F172A) : Colors.grey[100], borderRadius: BorderRadius.circular(16)),
                    child: DropdownButton<String>(
                      value: selectedFrequency,
                      dropdownColor: isDark ? const Color(0xFF0F172A) : Colors.white,
                      style: TextStyle(color: isDark ? Colors.white : Colors.black),
                      underline: const SizedBox(),
                      items: ['Monthly', 'Yearly'].map((f) => DropdownMenuItem(value: f, child: Text(context.tr(f.toLowerCase())))).toList(),
                      onChanged: (v) => setModalState(() => selectedFrequency = v!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Renews on:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              InkWell(
                onTap: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: selectedDate ?? DateTime.now(),
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
                    builder: (context, child) {
                      return Theme(
                        data: theme.copyWith(
                          colorScheme: isDark ? const ColorScheme.dark(
                            primary: AppTheme.primaryColor,
                            onPrimary: Colors.white,
                            surface: Color(0xFF1E293B),
                            onSurface: Colors.white,
                          ) : const ColorScheme.light(
                            primary: AppTheme.primaryColor,
                            onPrimary: Colors.white,
                            surface: Colors.white,
                            onSurface: Colors.black,
                          ),
                        ),
                        child: child!,
                      );
                    }
                  );
                  if (date != null && context.mounted) setModalState(() => selectedDate = date);
                },
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: isDark ? const Color(0xFF0F172A) : Colors.grey[100], borderRadius: BorderRadius.circular(16)),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today, size: 20, color: AppTheme.primaryColor),
                      const SizedBox(width: 12),
                      Text(
                        selectedDate != null 
                          ? DateFormat('MMMM dd, yyyy').format(selectedDate!)
                          : 'Select Date',
                        style: TextStyle(color: isDark ? Colors.white : Colors.black),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(context.tr('wallet'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (accounts.isEmpty) 
                const Text('No wallets found. Please create one first.', style: TextStyle(color: Colors.red))
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(color: isDark ? const Color(0xFF0F172A) : Colors.grey[100], borderRadius: BorderRadius.circular(16)),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: selectedAccountId,
                      dropdownColor: isDark ? const Color(0xFF0F172A) : Colors.white,
                      style: TextStyle(color: isDark ? Colors.white : Colors.black),
                      hint: Text(context.tr('wallet')),
                      items: accounts.map((account) => DropdownMenuItem(
                        value: account.id,
                        child: Text(
                          '${account.name} (${ref.read(currencyProvider).symbol}${NumberFormat('#,##0.##').format(account.balance)})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      )).toList(),
                      onChanged: (val) => setModalState(() => selectedAccountId = val),
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: () {
                    if (titleController.text.isEmpty || amountController.text.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter name and amount')));
                      return;
                    }
                    if (selectedDate == null) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a renewal date')));
                      return;
                    }
                    
                    final parsedAmount = double.tryParse(amountController.text.replaceAll(',', '').trim());
                    if (parsedAmount == null || parsedAmount <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a valid positive amount')));
                      return;
                    }
                    
                    final sub = Subscription(
                      id: const Uuid().v4(),
                      title: titleController.text.trim(),
                      amount: parsedAmount,
                      nextRenewal: selectedDate!,
                      frequency: selectedFrequency,
                      category: selectedCategory,
                      paymentAccountId: selectedAccountId,
                    );
                    ref.read(subscriptionsProvider.notifier).addSubscription(sub);
                    Navigator.pop(context);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: Text(context.tr('save'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, Subscription sub, bool isDark) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        title: Text(
          context.tr('confirm_delete'), 
          style: TextStyle(color: isDark ? Colors.white : Colors.black)
        ),
        content: Text(
          context.tr('delete_msg'),
          style: TextStyle(color: isDark ? Colors.white70 : Colors.black),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.maybePop(context), 
            child: Text(context.tr('cancel'))
          ),
          TextButton(
            onPressed: () {
              ref.read(subscriptionsProvider.notifier).deleteSubscription(sub.id);
              Navigator.pop(context);
            },
            child: Text(context.tr('logout').contains('Logout') ? 'Delete' : 'মুছে ফেলুন', style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  IconData _getCategoryIcon(String category) {
    switch (category.toLowerCase()) {
      case 'entertainment': return Icons.movie_outlined;
      case 'music': return Icons.music_note_outlined;
      case 'service': return Icons.cloud_outlined;
      default: return Icons.subscriptions_outlined;
    }
  }

  Color _getCategoryColor(String category) {
    switch (category.toLowerCase()) {
      case 'entertainment': return Colors.red;
      case 'music': return Colors.green;
      case 'service': return Colors.blue;
      default: return Colors.orange;
    }
  }
}

class SubscriptionCountdown extends StatefulWidget {
  final DateTime targetDate;
  const SubscriptionCountdown({super.key, required this.targetDate});

  @override
  State<SubscriptionCountdown> createState() => _SubscriptionCountdownState();
}

class _SubscriptionCountdownState extends State<SubscriptionCountdown> {
  late Timer _timer;
  Duration _timeLeft = Duration.zero;

  @override
  void initState() {
    super.initState();
    _timeLeft = widget.targetDate.difference(DateTime.now());
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _updateTime());
  }

  void _updateTime() {
    if (mounted) {
      setState(() {
        _timeLeft = widget.targetDate.difference(DateTime.now());
      });
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_timeLeft.isNegative) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: Colors.red[50], borderRadius: BorderRadius.circular(8)),
        child: const Text(
          'Processing Renewal...',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.red),
        ),
      );
    }

    int totalDays = _timeLeft.inDays;
    int months = totalDays ~/ 30; // Approximation: 30 days = 1 month
    int days = totalDays % 30;
    int hours = _timeLeft.inHours.remainder(24);
    int minutes = _timeLeft.inMinutes.remainder(60);
    int seconds = _timeLeft.inSeconds.remainder(60);

    List<String> parts = [];
    if (months > 0) parts.add('${months}m');
    if (days > 0 || months > 0) parts.add('${days}d');
    parts.add('${hours}h');
    parts.add('${minutes}m');
    parts.add('${seconds}s');
    
    bool isUrgent = totalDays <= 3;
    Color color = isUrgent ? Colors.orange : Colors.green;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
      child: Text(
        parts.join(' '),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }
}
