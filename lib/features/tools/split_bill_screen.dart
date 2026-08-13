import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../providers/settings_provider.dart';
import '../../providers/profile_manager.dart';
import '../../providers/split_bill_provider.dart';

import '../../core/utils/currency_formatter.dart';
import '../../core/theme/app_theme.dart';

class SplitBillScreen extends ConsumerStatefulWidget {
  const SplitBillScreen({super.key});

  @override
  ConsumerState<SplitBillScreen> createState() => _SplitBillScreenState();
}

class _SplitBillScreenState extends ConsumerState<SplitBillScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isProfileNameSynced = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _syncProfileName() {
    if (_isProfileNameSynced) return;
    final profile = ref.read(profileManagerProvider).activeProfile;
    final splitData = ref.read(splitBillProvider);

    if (profile?.name != null &&
        profile!.name.isNotEmpty &&
        splitData.members.isNotEmpty &&
        splitData.members[0].name == 'You') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref
            .read(splitBillProvider.notifier)
            .updateMember(0, name: profile.name);
        setState(() => _isProfileNameSynced = true);
      });
    }
  }

  void _addExpense() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _ExpenseEntrySheet(
        onAdd: (title, amount) {
          ref.read(splitBillProvider.notifier).addExpense(title, amount);
        },
      ),
    );
  }

  Future<void> _generatePdf(String symbol, SplitBillState state) async {
    final pdf = pw.Document();
    final now = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());

    // Load Bengali-supporting font
    final fontData = await rootBundle.load(
      'assets/fonts/HindSiliguri-Regular.ttf',
    );
    final fontBoldData = await rootBundle.load(
      'assets/fonts/HindSiliguri-Bold.ttf',
    );
    final font = pw.Font.ttf(fontData);
    final fontBold = pw.Font.ttf(fontBoldData);

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        theme: pw.ThemeData.withFont(base: font, bold: fontBold),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'SMART WALLET',
                    style: pw.TextStyle(
                      fontSize: 24,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue900,
                      font: fontBold,
                    ),
                  ),
                  pw.Text(
                    'SETTLEMENT INVOICE',
                    style: pw.TextStyle(
                      fontSize: 12,
                      color: PdfColors.grey700,
                      font: font,
                    ),
                  ),
                ],
              ),
              pw.Divider(thickness: 2, color: PdfColors.blue900),
              pw.SizedBox(height: 20),
              pw.Text('Date: $now', style: const pw.TextStyle(fontSize: 10)),
              pw.SizedBox(height: 30),

              pw.Text(
                'SUMMARY',
                style: pw.TextStyle(
                  fontSize: 14,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey200,
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      children: [
                        pw.Text('Total Collected'),
                        pw.Text(
                          '$symbol${NumberFormat('#,##0').format(state.totalCollected)}',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                      ],
                    ),
                    pw.Column(
                      children: [
                        pw.Text('Total Spent'),
                        pw.Text(
                          '$symbol${NumberFormat('#,##0').format(state.totalSpent)}',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                      ],
                    ),
                    pw.Column(
                      children: [
                        pw.Text('Share/Person'),
                        pw.Text(
                          '$symbol${NumberFormat('#,##0').format(state.sharePerPerson)}',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 30),

              pw.Text(
                'MEMBER BREAKDOWN',
                style: pw.TextStyle(
                  fontSize: 14,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Table(
                border: pw.TableBorder.all(color: PdfColors.grey400),
                children: [
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(
                      color: PdfColors.blue100,
                    ),
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(5),
                        child: pw.Text(
                          'Member Name',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            font: fontBold,
                          ),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(5),
                        child: pw.Text(
                          'Deposit',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            font: fontBold,
                          ),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(5),
                        child: pw.Text(
                          'Expense Share',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            font: fontBold,
                          ),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(5),
                        child: pw.Text(
                          'Net Balance',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            font: fontBold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  ...state.members.map((m) {
                    final net = m.deposit - state.sharePerPerson;
                    return pw.TableRow(
                      children: [
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(5),
                          child: pw.Text(
                            m.name,
                            style: pw.TextStyle(font: font),
                          ),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(5),
                          child: pw.Text(
                            '$symbol${m.deposit}',
                            style: pw.TextStyle(font: font),
                          ),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(5),
                          child: pw.Text(
                            '$symbol${state.sharePerPerson.toStringAsFixed(0)}',
                            style: pw.TextStyle(font: font),
                          ),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(5),
                          child: pw.Text(
                            '${net >= 0 ? "+" : ""}$symbol${net.toStringAsFixed(0)}',
                            style: pw.TextStyle(
                              color: net >= 0 ? PdfColors.green : PdfColors.red,
                              font: font,
                            ),
                          ),
                        ),
                      ],
                    );
                  }),
                ],
              ),
              pw.SizedBox(height: 40),
              pw.Center(
                child: pw.Text(
                  'Thank you for using Smart Wallet',
                  style: pw.TextStyle(color: PdfColors.grey500, fontSize: 10),
                ),
              ),
            ],
          );
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
    );
  }

  @override
  Widget build(BuildContext context) {
    _syncProfileName();
    final theme = Theme.of(context);
    final currency = ref.watch(currencyProvider);
    final splitData = ref.watch(splitBillProvider);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: theme.brightness == Brightness.dark ? Brightness.light : Brightness.dark,
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          color: theme.colorScheme.onSurface,
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text(
          'SPLIT BILL',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
        actions: [
          IconButton(
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Reset All Data?'),
                  content: const Text(
                    'This will delete all members and expenses.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () {
                        ref.read(splitBillProvider.notifier).reset();
                        Navigator.pop(context);
                      },
                      child: const Text(
                        'Reset',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                ),
              );
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.primaryColor,
          indicatorWeight: 4,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            letterSpacing: 1,
          ),
          tabs: const [
            Tab(text: 'DEPOSITS'),
            Tab(text: 'EXPENSES'),
          ],
        ),
      ),
      body: Column(
        children: [
          _buildSummaryHeader(theme, currency.symbol, splitData),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildMembersTab(theme, currency.symbol, splitData),
                _buildExpensesTab(theme, currency.symbol, splitData),
              ],
            ),
          ),
          _buildBottomBar(theme, currency.symbol, splitData),
        ],
      ),
    );
  }

  Widget _buildSummaryHeader(ThemeData theme, String symbol, SplitBillState state) {
    return Container(
      margin: const EdgeInsets.all(24),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: theme.brightness == Brightness.dark
              ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
              : [const Color(0xFF334155), const Color(0xFF1E293B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildSummaryItem(
            'Collected',
            state.totalCollected,
            symbol,
            Colors.greenAccent,
          ),
          Container(width: 1, height: 40, color: Colors.white10),
          _buildSummaryItem(
            'Spent',
            state.totalSpent,
            symbol,
            Colors.orangeAccent,
          ),
          Container(width: 1, height: 40, color: Colors.white10),
          _buildSummaryItem(
            'Balance',
            state.balance,
            symbol,
            Colors.blueAccent,
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryItem(
    String label,
    double amount,
    String symbol,
    Color color,
  ) {
    return Column(
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            color: Colors.white38,
            fontSize: 10,
            fontWeight: FontWeight.w900,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '$symbol${NumberFormat('#,###').format(amount)}',
          style: TextStyle(
            color: color,
            fontSize: 16,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  Widget _buildMembersTab(ThemeData theme, String symbol, SplitBillState state) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      itemCount: state.members.length,
      itemBuilder: (context, index) {
        return _MemberListItem(
          member: state.members[index],
          index: index,
          theme: theme,
          symbol: symbol,
          onEdit: () => _showAddEditMemberDialog(ref, symbol, editIndex: index),
          onDelete: () {
            ref.read(splitBillProvider.notifier).removeMember(index);
          },
          key: ValueKey(index),
        );
      },
    );
  }

  Widget _buildExpensesTab(ThemeData theme, String symbol, SplitBillState state) {
    if (state.expenses.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.receipt_long_rounded,
              size: 64,
              color: theme.colorScheme.surfaceContainer,
            ),
            const SizedBox(height: 16),
            Text(
              'No expenses yet',
              style: TextStyle(
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      itemCount: state.expenses.length,
      itemBuilder: (context, index) {
        final e = state.expenses[index];
        return ListTile(
          onLongPress: () {
            showDialog(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Delete Expense?'),
                content: Text('Are you sure you want to delete "${e.title}"?'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  TextButton(
                    onPressed: () {
                      ref.read(splitBillProvider.notifier).removeExpense(index);
                      Navigator.pop(context);
                    },
                    child: const Text(
                      'Delete',
                      style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            );
          },
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          title: Text(
            e.title,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text(
            DateFormat('MMM dd, hh:mm a').format(e.date),
            style: const TextStyle(fontSize: 12),
          ),
          trailing: Text(
            '$symbol${NumberFormat('#,##0.00').format(e.amount)}',
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              color: Colors.redAccent,
            ),
          ),
          leading: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.shopping_bag_rounded,
              color: Colors.orange,
              size: 20,
            ),
          ),
        );
      },
    );
  }

  Widget _buildBottomBar(ThemeData theme, String symbol, SplitBillState state) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 20,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Share Per Person',
                    style: TextStyle(
                      color: Colors.grey,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '$symbol${NumberFormat('#,##0').format(state.sharePerPerson)}',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  AnimatedBuilder(
                    animation: _tabController,
                    builder: (context, child) {
                      final isDeposit = _tabController.index == 0;
                      return IconButton(
                        onPressed: () => isDeposit
                            ? _showAddEditMemberDialog(ref, symbol)
                            : _addExpense(),
                        icon: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.blue.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            isDeposit
                                ? Icons.person_add_rounded
                                : Icons.add_shopping_cart_rounded,
                            color: Colors.blue,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => _showSettlementDetails(symbol, state),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'Settlement',
                      style: TextStyle(fontWeight: FontWeight.bold),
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

  void _showSettlementDetails(String symbol, SplitBillState state) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.75,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Final Settlement',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              'Individual Share: $symbol${NumberFormat('#,##0').format(state.sharePerPerson)}',
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 24),
            Expanded(
              child: ListView.builder(
                itemCount: state.members.length,
                itemBuilder: (context, index) {
                  final m = state.members[index];
                  final memberShare = state.getMemberShare(index);
                  final net = m.deposit - memberShare;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.grey.withValues(alpha: 0.1),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              m.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              net >= 0
                                  ? 'BACK: $symbol${NumberFormat('#,##0.00').format(net)}'
                                  : 'OWES: $symbol${NumberFormat('#,##0.00').format(net.abs())}',
                              style: TextStyle(
                                color: net >= 0 ? Colors.green : Colors.red,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Deposit: $symbol${m.deposit.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                            Text(
                              'Share: $symbol${memberShare.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      String summary = '--- Trip Settlement ---\n';
                      summary +=
                          'Total Spent: $symbol${NumberFormat('#,##0').format(state.totalSpent)}\n';
                      summary +=
                          'Share/Person: $symbol${NumberFormat('#,##0').format(state.sharePerPerson)}\n\n';
                      for (var m in state.members) {
                        final net = m.deposit - state.sharePerPerson;
                        summary +=
                            '${m.name}: ${net >= 0 ? "Gets back" : "Owes"} $symbol${NumberFormat('#,##0').format(net.abs())}\n';
                      }
                      Clipboard.setData(ClipboardData(text: summary));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Summary copied!'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_all_rounded),
                    label: const Text('Copy'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.grey[200],
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _generatePdf(symbol, state),
                    icon: const Icon(Icons.picture_as_pdf_rounded),
                    label: const Text('Save PDF'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showAddEditMemberDialog(WidgetRef ref, String symbol, {int? editIndex}) {
    final state = ref.read(splitBillProvider);
    final isEditing = editIndex != null;
    final member = isEditing ? state.members[editIndex] : null;

    final nameController = TextEditingController(text: member?.name ?? '');
    final depositController = TextEditingController(
      text: member == null || member.deposit == 0 ? '' : member.deposit.toStringAsFixed(0),
    );
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);

        return AlertDialog(
          backgroundColor: theme.cardTheme.color,
          title: Text(
            isEditing ? 'Edit Member' : 'Add Member',
            style: TextStyle(fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface),
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Member Name'),
                  validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: depositController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [CurrencyInputFormatter()],
                  decoration: InputDecoration(
                    labelText: 'Deposit',
                    prefixText: symbol,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  final name = nameController.text.trim();
                  final deposit = double.tryParse(depositController.text.replaceAll(',', '')) ?? 0.0;
                  
                  if (isEditing) {
                    ref.read(splitBillProvider.notifier).updateMember(editIndex, name: name, deposit: deposit);
                  } else {
                    ref.read(splitBillProvider.notifier).addMember(name, deposit: deposit);
                  }
                  Navigator.pop(context);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white,
              ),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }
}

class _ExpenseEntrySheet extends StatefulWidget {
  final Function(String, double) onAdd;
  const _ExpenseEntrySheet({required this.onAdd});

  @override
  State<_ExpenseEntrySheet> createState() => _ExpenseEntrySheetState();
}

class _ExpenseEntrySheetState extends State<_ExpenseEntrySheet> {
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 24,
        right: 24,
        top: 24,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'New Expense',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _titleController,
            decoration: const InputDecoration(
              labelText: 'What was it for?',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            inputFormatters: [CurrencyInputFormatter()],
            decoration: const InputDecoration(
              labelText: 'Amount',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                if (_titleController.text.isNotEmpty &&
                    _amountController.text.isNotEmpty) {
                  widget.onAdd(
                    _titleController.text,
                    double.tryParse(
                          _amountController.text.replaceAll(',', ''),
                        ) ??
                        0,
                  );
                  Navigator.pop(context);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: const Text(
                'Add Expense',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

class _MemberListItem extends StatelessWidget {
  final GroupMember member;
  final int index;
  final ThemeData theme;
  final String symbol;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _MemberListItem({
    super.key,
    required this.member,
    required this.index,
    required this.theme,
    required this.symbol,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: () {
        showModalBottomSheet(
                context: context,
                backgroundColor: Colors.transparent,
                builder: (context) {
                  return Container(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ListTile(
                          leading: const Icon(Icons.edit, color: Colors.blue),
                          title: const Text('Edit'),
                          onTap: () {
                            Navigator.pop(context);
                            onEdit();
                          },
                        ),
                        ListTile(
                          leading: const Icon(Icons.delete, color: Colors.red),
                          title: const Text('Delete', style: TextStyle(color: Colors.red)),
                          onTap: () {
                            Navigator.pop(context);
                            showDialog(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Remove Member?'),
                                content: Text(
                                  'Are you sure you want to remove ${member.name.isNotEmpty ? member.name : "this member"}?',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Cancel'),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      onDelete();
                                      Navigator.pop(context);
                                    },
                                    child: const Text(
                                      'Remove',
                                      style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  );
                },
              );
            },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.cardTheme.color,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
                  BoxShadow(
                    color: theme.colorScheme.shadow.withValues(alpha: 0.05),
                    blurRadius: 10,
                  ),
                ],
        ),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.1),
              child: Text(
                member.name.isNotEmpty ? member.name[0] : '?',
                style: const TextStyle(
                  color: AppTheme.primaryColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    member.name.isEmpty ? 'Unknown' : member.name,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'Deposit',
                  style: TextStyle(color: Colors.grey.withValues(alpha: 0.7), fontSize: 12),
                ),
                Text(
                  '$symbol${NumberFormat('#,##0').format(member.deposit)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Colors.green,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
