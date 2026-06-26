import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:gal/gal.dart';

import '../../core/theme/app_theme.dart';
import '../../core/localization/app_localizations.dart';
import '../../providers/transactions_provider.dart';
import '../../providers/savings_provider.dart';
import '../../providers/budgets_provider.dart';
import '../../providers/subscriptions_provider.dart';
import '../../providers/notes_provider.dart';
import '../../providers/loans_provider.dart';
import '../../providers/split_bill_provider.dart';

import '../../models/transaction.dart';
import '../../models/savings_goal.dart';
import '../../models/budget_model.dart';
import '../../models/subscription.dart';
import '../../models/note_model.dart';
import '../../models/loan.dart';

enum ExportFormat { pdf, csv, json, jpg }

class ExportDataScreen extends ConsumerStatefulWidget {
  const ExportDataScreen({super.key});

  @override
  ConsumerState<ExportDataScreen> createState() => _ExportDataScreenState();
}

class _ExportDataScreenState extends ConsumerState<ExportDataScreen> {
  ExportFormat _selectedFormat = ExportFormat.csv;
  bool _isExporting = false;
  final GlobalKey _summaryKey = GlobalKey();
  final GlobalKey _incomeKey = GlobalKey();
  final GlobalKey _savingsKey = GlobalKey();
  final GlobalKey _budgetsKey = GlobalKey();
  final GlobalKey _subsKey = GlobalKey();
  final GlobalKey _loansKey = GlobalKey();
  final GlobalKey _notesKey = GlobalKey();
  final GlobalKey _splitKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final transactions = ref.watch(transactionsProvider);
    final savings = ref.watch(savingsGoalsProvider);
    final budgets = ref.watch(budgetsProvider);
    final subscriptions = ref.watch(subscriptionsProvider);
    final notes = ref.watch(notesProvider);
    final loans = ref.watch(loansProvider);
    final splitBillState = ref.watch(splitBillProvider);
    
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      bottomNavigationBar: _buildFloatingExportButton(isDark, context),
      body: Stack(
        children: [
          CustomScrollView(
            physics: const ClampingScrollPhysics(),
            slivers: [
              SliverAppBar(
                floating: true,
                pinned: true,
                elevation: 0,
                backgroundColor: theme.scaffoldBackgroundColor,
                centerTitle: true,
                leading: IconButton(
                  icon: Icon(Icons.arrow_back_ios_new_rounded, color: isDark ? Colors.white : const Color(0xFF0F172A), size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
                title: Text(
                  context.tr('export_data'),
                  style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF0F172A), 
                    fontWeight: FontWeight.bold, 
                    fontSize: 20
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('secure_export'),
                        style: TextStyle(
                          fontSize: 18, 
                          fontWeight: FontWeight.w900, 
                          color: isDark ? Colors.white : const Color(0xFF0F172A)
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.tr('export_desc'),
                        style: TextStyle(color: isDark ? Colors.white38 : Colors.grey, fontSize: 13, height: 1.5),
                      ),
                      const SizedBox(height: 32),
                      
                      _buildExportOption(
                        ExportFormat.pdf,
                        context.tr('pdf_report'),
                        context.tr('pdf_desc'),
                        Icons.picture_as_pdf_rounded,
                        Colors.redAccent,
                        isDark,
                      ),
                      const SizedBox(height: 16),
                      _buildExportOption(
                        ExportFormat.jpg,
                        'JPG Image',
                        'Save summary as image',
                        Icons.image_rounded,
                        Colors.orangeAccent,
                        isDark,
                      ),
                      const SizedBox(height: 16),
                      _buildExportOption(
                        ExportFormat.csv,
                        context.tr('csv_spreadsheet'),
                        context.tr('csv_desc'),
                        Icons.table_view_rounded,
                        Colors.blueAccent,
                        isDark,
                      ),
                      const SizedBox(height: 16),
                      _buildExportOption(
                        ExportFormat.json,
                        context.tr('json_database'),
                        context.tr('json_desc'),
                        Icons.terminal_rounded,
                        Colors.teal,
                        isDark,
                      ),
                      const SizedBox(height: 32),
                      
                      RepaintBoundary(
                        key: _summaryKey,
                        child: _buildSummarySection(transactions.length, isDark, theme, context),
                      ),
                      const SizedBox(height: 120), // Space for button
                    ],
                  ),
                ),
              ),
            ],
          ),
          // Individual Off-screen Sections for separate JPG capture
          Positioned(
            left: -3000,
            top: 0,
            child: Column(
              children: [
                RepaintBoundary(key: _incomeKey, child: _buildIncomeSectionJPG(transactions, isDark)),
                const SizedBox(height: 50),
                RepaintBoundary(key: _savingsKey, child: _buildSavingsSectionJPG(savings, isDark)),
                const SizedBox(height: 50),
                RepaintBoundary(key: _budgetsKey, child: _buildBudgetsSectionJPG(budgets, isDark)),
                const SizedBox(height: 50),
                RepaintBoundary(key: _subsKey, child: _buildSubsSectionJPG(subscriptions, isDark)),
                const SizedBox(height: 50),
                RepaintBoundary(key: _loansKey, child: _buildLoansSectionJPG(loans, isDark)),
                const SizedBox(height: 50),
                RepaintBoundary(key: _notesKey, child: _buildNotesSectionJPG(notes, isDark)),
                const SizedBox(height: 50),
                RepaintBoundary(key: _splitKey, child: _buildSplitSectionJPG(splitBillState, isDark)),
              ],
            ),
          ),
          if (_isExporting) _buildLoadingOverlay(isDark, theme, context),
        ],
      ),
    );
  }

  String _mapToCsv(List<List<dynamic>> rows) {
    return rows.map((row) {
      return row.map((field) {
        String fieldStr = field.toString();
        if (fieldStr.contains(',') || fieldStr.contains('\n') || fieldStr.contains('"')) {
          fieldStr = '"${fieldStr.replaceAll('"', '""')}"';
        }
        return fieldStr;
      }).join(',');
    }).join('\n');
  }

  Future<void> _saveToStorage(String fileName, dynamic content, bool isBinary) async {
    try {
      final directory = await getTemporaryDirectory();
      final file = File("${directory.path}/$fileName");
      if (isBinary) {
        await file.writeAsBytes(content as List<int>);
      } else {
        await file.writeAsString(content as String);
      }
      
      if (mounted) {
        final box = context.findRenderObject() as RenderBox?;
        // ignore: deprecated_member_use
        await Share.shareXFiles(
          [XFile(file.path)],
          text: 'Hishabio Export: $fileName',
          sharePositionOrigin: box!.localToGlobal(Offset.zero) & box.size,
        );
      }
    } catch (e) {
      debugPrint('Save error: $e');
      throw Exception("Could not export data: $e");
    }
  }

  Future<void> _handleExport() async {
    setState(() => _isExporting = true);
    
    try {
      final transactions = ref.read(transactionsProvider);
      final savings = ref.read(savingsGoalsProvider);
      final budgets = ref.read(budgetsProvider);
      final List<Subscription> subscriptions = ref.read(subscriptionsProvider);
      final List<NoteModel> notes = ref.read(notesProvider);
      final List<Loan> loans = ref.read(loansProvider);
      final SplitBillState splitBillState = ref.read(splitBillProvider);
      
      String fileName = "";
      final dateStr = DateFormat('yyyyMMdd').format(DateTime.now());
      
      if (_selectedFormat == ExportFormat.csv) {
        // Transactions CSV
        fileName = "Hishabio_Transactions_$dateStr.csv";
        List<List<dynamic>> txRows = [["Date", "Title", "Amount", "Type", "Category", "Note"]];
        for (var t in transactions) {
          txRows.add([DateFormat('yyyy-MM-dd').format(t.date), t.title, t.amount, t.type.name, t.category, t.note]);
        }
        await _saveToStorage(fileName, _mapToCsv(txRows), false);

        // Savings CSV
        fileName = "Hishabio_Savings_$dateStr.csv";
        List<List<dynamic>> savRows = [["Goal", "Target", "Current", "Deadline"]];
        for (var s in savings) {
          savRows.add([s.title, s.targetAmount, s.currentAmount, s.deadline != null ? DateFormat('yyyy-MM-dd').format(s.deadline!) : '']);
        }
        await _saveToStorage(fileName, _mapToCsv(savRows), false);

        // Budgets CSV
        fileName = "Hishabio_Budgets_$dateStr.csv";
        List<List<dynamic>> budRows = [["Category ID", "Limit", "Month", "Year"]];
        for (var b in budgets) {
          budRows.add([b.categoryId, b.limitAmount, b.month, b.year]);
        }
        await _saveToStorage(fileName, _mapToCsv(budRows), false);

        // Subscriptions CSV
        fileName = "Hishabio_Subscriptions_$dateStr.csv";
        List<List<dynamic>> subRows = [["Title", "Amount", "Frequency", "Next Renewal"]];
        for (var s in subscriptions) {
          subRows.add([s.title, s.amount, s.frequency, DateFormat('yyyy-MM-dd').format(s.nextRenewal)]);
        }
        await _saveToStorage(fileName, _mapToCsv(subRows), false);

      } else if (_selectedFormat == ExportFormat.json) {
        fileName = "Hishabio_Full_Backup_$dateStr.json";
        final data = {
          "transactions": transactions.map((t) => t.toMap()).toList(),
          "savings": savings.map((s) => s.toMap()).toList(),
          "budgets": budgets.map((b) => b.toJson()).toList(),
          "subscriptions": subscriptions.map((s) => s.toMap()).toList(),
          "notes": notes.map((n) => n.toJson()).toList(),
          "loans": loans.map((l) => l.toMap()).toList(),
          "splitBill": {
            "members": splitBillState.members.map((m) => m.toMap()).toList(),
            "expenses": splitBillState.expenses.map((e) => e.toMap()).toList(),
          }
        };
        await _saveToStorage(fileName, jsonEncode(data), false);

      } else if (_selectedFormat == ExportFormat.pdf) {
        fileName = "Hishabio_Complete_Report_$dateStr.pdf";
        
        final font = await PdfGoogleFonts.hindSiliguriRegular();
        final fontBold = await PdfGoogleFonts.hindSiliguriBold();
        final pdfTheme = pw.ThemeData.withFont(base: font, bold: fontBold);
        
        final pdf = pw.Document(theme: pdfTheme);
        
        // Title Page
        pdf.addPage(pw.Page(build: (pw.Context context) => pw.Center(child: pw.Column(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          children: [
            pw.Text("Hishabio Complete Financial Report", style: pw.TextStyle(fontSize: 32, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
            pw.Text("Generated on ${DateFormat('MMMM dd, yyyy').format(DateTime.now())}"),
          ]
        ))));

        // Transactions Section
        if (transactions.isNotEmpty) {
          pdf.addPage(pw.MultiPage(build: (context) => [
            pw.Header(level: 1, text: "Transactions History", textStyle: pw.TextStyle(font: fontBold, fontSize: 20)),
            pw.TableHelper.fromTextArray(
              headers: ["Date", "Title", "Amount", "Category"],
              headerStyle: pw.TextStyle(font: fontBold, fontWeight: pw.FontWeight.bold),
              cellStyle: pw.TextStyle(font: font),
              data: transactions.take(100).map((t) => [
                DateFormat('yyyy-MM-dd').format(t.date), 
                t.title, 
                t.amount.toString(), 
                t.category
              ]).toList(),
            ),
          ]));
        }

        // Savings Section
        if (savings.isNotEmpty) {
          pdf.addPage(pw.Page(build: (context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Header(level: 1, text: "Savings Goals", textStyle: pw.TextStyle(font: fontBold, fontSize: 20)),
              pw.TableHelper.fromTextArray(
                headers: ["Goal", "Target", "Current", "Status"],
                headerStyle: pw.TextStyle(font: fontBold, fontWeight: pw.FontWeight.bold),
                cellStyle: pw.TextStyle(font: font),
                data: savings.map((s) => [s.title, s.targetAmount.toString(), s.currentAmount.toString(), "${((s.currentAmount/s.targetAmount)*100).toStringAsFixed(1)}%"]).toList(),
              ),
            ]
          )));
        }

        // Subscriptions Section
        if (subscriptions.isNotEmpty) {
          pdf.addPage(pw.Page(build: (context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Header(level: 1, text: "Active Subscriptions", textStyle: pw.TextStyle(font: fontBold, fontSize: 20)),
              pw.TableHelper.fromTextArray(
                headers: ["Title", "Amount", "Frequency", "Next Renewal"],
                headerStyle: pw.TextStyle(font: fontBold, fontWeight: pw.FontWeight.bold),
                cellStyle: pw.TextStyle(font: font),
                data: subscriptions.map((s) => [s.title, s.amount.toString(), s.frequency, DateFormat('yyyy-MM-dd').format(s.nextRenewal)]).toList(),
              ),
            ]
          )));
        }

        // Loans Section
        if (loans.isNotEmpty) {
          pdf.addPage(pw.Page(build: (context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Header(level: 1, text: "Loans & Debts", textStyle: pw.TextStyle(font: fontBold, fontSize: 20)),
              pw.TableHelper.fromTextArray(
                headers: ["Person", "Amount", "Type", "Status"],
                headerStyle: pw.TextStyle(font: fontBold, fontWeight: pw.FontWeight.bold),
                cellStyle: pw.TextStyle(font: font),
                data: loans.map((l) => [l.personName, l.amount.toString(), l.type.name, l.isPaid ? "Paid" : "Unpaid"]).toList(),
              ),
            ]
          )));
        }

        // Notes Section
        if (notes.isNotEmpty) {
          pdf.addPage(pw.Page(build: (context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Header(level: 1, text: "Notes", textStyle: pw.TextStyle(font: fontBold, fontSize: 20)),
              ...notes.map((n) => pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 10),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(n.title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, font: fontBold)),
                    pw.Text(DateFormat('yyyy-MM-dd').format(n.dateModified), style: pw.TextStyle(fontSize: 10, color: PdfColors.grey600, font: font)),
                    pw.SizedBox(height: 5),
                    pw.Text(n.content, style: pw.TextStyle(font: font)),
                  ]
                )
              )),
            ]
          )));
        }

        // Split Bills
        if (splitBillState.expenses.isNotEmpty) {
          pdf.addPage(pw.Page(build: (context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Header(level: 1, text: "Split Bills / Group Expenses"),
              pw.Text("Total Members: ${splitBillState.members.length}"),
              pw.Text("Total Spent: ${splitBillState.totalSpent}"),
              pw.SizedBox(height: 10),
              pw.TableHelper.fromTextArray(
                headers: ["Expense", "Amount", "Date"],
                data: splitBillState.expenses.map((e) => [e.title, e.amount.toString(), DateFormat('yyyy-MM-dd').format(e.date)]).toList(),
              ),
            ]
          )));
        }

        await _saveToStorage(fileName, await pdf.save(), true);

      } else if (_selectedFormat == ExportFormat.jpg) {
        await Future.delayed(const Duration(milliseconds: 1000));
        
        final sections = {
          "Income_Summary": _incomeKey,
          "Savings_Goals": _savingsKey,
          "Budgets": _budgetsKey,
          "Subscriptions": _subsKey,
          "Loans": _loansKey,
          "Notes": _notesKey,
          "Split_Bills": _splitKey,
        };

        int savedCount = 0;
        for (var entry in sections.entries) {
          final boundary = entry.value.currentContext?.findRenderObject() as RenderRepaintBoundary?;
          if (boundary != null) {
            final image = await boundary.toImage(pixelRatio: 3.0);
            final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
            final pngBytes = byteData!.buffer.asUint8List();
            
            final tempDir = await getTemporaryDirectory();
            final file = File("${tempDir.path}/Hishabio_${entry.key}_$dateStr.jpg");
            await file.writeAsBytes(pngBytes);
            await Gal.putImage(file.path);
            savedCount++;
          }
        }
        
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved $savedCount images to Gallery!'), backgroundColor: Colors.green));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export Failed: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Widget _buildJPGSectionContainer(String title, IconData icon, bool isDark, List<Widget> children) {
    return Container(
      width: 500,
      padding: const EdgeInsets.all(40),
      color: isDark ? const Color(0xFF0F172A) : Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppTheme.primaryColor, size: 28),
              const SizedBox(width: 15),
              Text(title, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: isDark ? Colors.white : Colors.black)),
            ],
          ),
          const SizedBox(height: 10),
          Text("Generated: ${DateFormat('MMM dd, yyyy').format(DateTime.now())}", style: const TextStyle(color: Colors.grey, fontSize: 12)),
          const SizedBox(height: 30),
          ...children,
          const SizedBox(height: 20),
          Center(child: Text("Hishabio - Privacy First Financial Tracker", style: TextStyle(color: Colors.grey[400], fontSize: 10))),
        ],
      ),
    );
  }

  Widget _buildIncomeSectionJPG(List<Transaction> transactions, bool isDark) {
    return _buildJPGSectionContainer("Income & Expenses", Icons.account_balance_wallet_rounded, isDark, [
      _buildSummarySection(transactions.length, isDark, ThemeData.light(), context),
      const SizedBox(height: 30),
      _buildReportSectionTitle("Recent Transactions", Icons.history_rounded, isDark),
      ...transactions.take(10).map((t) => _buildReportItem(t.title, t.amount.toString(), t.category, isDark, isPositive: t.type == TransactionType.income)),
    ]);
  }

  Widget _buildSavingsSectionJPG(List<SavingsGoal> savings, bool isDark) {
    return _buildJPGSectionContainer("Savings Goals", Icons.savings_rounded, isDark, [
      if (savings.isEmpty) const Text("No active goals", style: TextStyle(color: Colors.grey))
      else ...savings.map((s) => _buildReportItem(s.title, "${s.currentAmount}/${s.targetAmount}", "${((s.currentAmount/s.targetAmount)*100).toStringAsFixed(0)}%", isDark)),
    ]);
  }

  Widget _buildBudgetsSectionJPG(List<BudgetModel> budgets, bool isDark) {
    return _buildJPGSectionContainer("Monthly Budgets", Icons.pie_chart_rounded, isDark, [
      if (budgets.isEmpty) const Text("No budgets set", style: TextStyle(color: Colors.grey))
      else ...budgets.map((b) => _buildReportItem(b.categoryId, b.limitAmount.toString(), "Month: ${b.month}/${b.year}", isDark)),
    ]);
  }

  Widget _buildSubsSectionJPG(List<Subscription> subscriptions, bool isDark) {
    return _buildJPGSectionContainer("Subscriptions", Icons.event_repeat_rounded, isDark, [
      if (subscriptions.isEmpty) const Text("No active subscriptions", style: TextStyle(color: Colors.grey))
      else ...subscriptions.map((s) => _buildReportItem(s.title, "${s.amount}/${s.frequency}", "Next: ${DateFormat('MMM dd').format(s.nextRenewal)}", isDark)),
    ]);
  }

  Widget _buildLoansSectionJPG(List<Loan> loans, bool isDark) {
    return _buildJPGSectionContainer("Loans & Debts", Icons.handshake_rounded, isDark, [
      if (loans.isEmpty) const Text("No loans found", style: TextStyle(color: Colors.grey))
      else ...loans.map((l) => _buildReportItem(l.personName, l.amount.toString(), l.type.name.toUpperCase(), isDark)),
    ]);
  }

  Widget _buildNotesSectionJPG(List<NoteModel> notes, bool isDark) {
    return _buildJPGSectionContainer("Notebook", Icons.note_alt_rounded, isDark, [
      if (notes.isEmpty) const Text("No notes found", style: TextStyle(color: Colors.grey))
      else ...notes.map((n) => _buildReportItem(n.title, "Entry", n.content, isDark)),
    ]);
  }

  Widget _buildSplitSectionJPG(SplitBillState splitBillState, bool isDark) {
    return _buildJPGSectionContainer("Split Bills", Icons.groups_rounded, isDark, [
      if (splitBillState.expenses.isEmpty) const Text("No split bills found", style: TextStyle(color: Colors.grey))
      else ...[
        _buildReportItem("Summary", splitBillState.balance.toString(), "${splitBillState.members.length} members", isDark),
        const SizedBox(height: 20),
        ...splitBillState.expenses.map((e) => _buildReportItem(e.title, e.amount.toString(), DateFormat('MMM dd').format(e.date), isDark)),
      ]
    ]);
  }

  Widget _buildReportSectionTitle(String title, IconData icon, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppTheme.primaryColor),
          const SizedBox(width: 10),
          Text(title.toUpperCase(), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 1.5, color: isDark ? Colors.white70 : Colors.black87)),
        ],
      ),
    );
  }

  Widget _buildReportItem(String title, String value, String subtitle, bool isDark, {bool? isPositive}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.grey[50],
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black)),
              Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              color: isPositive == null ? (isDark ? Colors.white : Colors.black) : (isPositive ? Colors.green : Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummarySection(int count, bool isDark, ThemeData theme, BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: isDark ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 20, offset: const Offset(0, 10))],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(context.tr('export_items'), style: TextStyle(color: isDark ? Colors.white38 : Colors.grey, fontWeight: FontWeight.bold, fontSize: 12)),
              Text(
                '$count ${context.tr('dashboard').toLowerCase() == 'ড্যাশবোর্ড' ? 'লেনদেন' : 'items'}', 
                style: TextStyle(
                  fontWeight: FontWeight.w900, 
                  fontSize: 12, 
                  color: isDark ? Colors.white : const Color(0xFF0F172A)
                )
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey[200]),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(context.tr('security_status'), style: TextStyle(color: isDark ? Colors.white38 : Colors.grey, fontWeight: FontWeight.bold, fontSize: 12)),
              Row(
                children: [
                  const Icon(Icons.verified_user_rounded, color: Colors.green, size: 14),
                  const SizedBox(width: 4),
                  Text(context.tr('encrypted'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Colors.green)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingExportButton(bool isDark, BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Container(
        height: 64,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark 
              ? [AppTheme.primaryColor, AppTheme.primaryColor.withValues(alpha: 0.8)]
              : [const Color(0xFF0F172A), const Color(0xFF334155)],
            begin: Alignment.topLeft, end: Alignment.bottomRight
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: (isDark ? AppTheme.primaryColor : const Color(0xFF0F172A)).withValues(alpha: 0.3), 
              blurRadius: 20, 
              offset: const Offset(0, 10)
            )
          ],
        ),
        child: ElevatedButton(
          onPressed: _handleExport,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.output_rounded, size: 20),
              const SizedBox(width: 12),
              Text(context.tr('generate_record'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            ],
          ),
        ),
      ),
    ),
  );
}

  Widget _buildLoadingOverlay(bool isDark, ThemeData theme, BuildContext context) {
    return Container(
      color: Colors.black.withValues(alpha: 0.7),
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white, 
            borderRadius: BorderRadius.circular(28)
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: isDark ? AppTheme.primaryColor : const Color(0xFF0F172A)),
              const SizedBox(height: 24),
              Text(
                context.tr('preparing_file'), 
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  color: isDark ? Colors.white : Colors.black
                )
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExportOption(ExportFormat format, String title, String subtitle, IconData icon, Color color, bool isDark, {bool isEnabled = true}) {
    final isSelected = _selectedFormat == format;
    return GestureDetector(
      onTap: isEnabled ? () => setState(() => _selectedFormat = format) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white, 
          borderRadius: BorderRadius.circular(28), 
          border: Border.all(
            color: isSelected ? color : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.transparent), 
            width: 2
          ),
          boxShadow: isDark ? null : [
            BoxShadow(
              color: isSelected ? color.withValues(alpha: 0.15) : Colors.black.withValues(alpha: 0.03), 
              blurRadius: 20, 
              offset: const Offset(0, 10)
            )
          ],
        ),
        child: Opacity(
          opacity: isEnabled ? 1.0 : 0.4,
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12), 
                decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)), 
                child: Icon(icon, color: color, size: 28)
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title, 
                      style: TextStyle(
                        fontWeight: FontWeight.w900, 
                        fontSize: 18, 
                        color: isDark ? Colors.white : const Color(0xFF0F172A)
                      )
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: TextStyle(color: isDark ? Colors.white38 : Colors.grey, fontSize: 12)),
                  ],
                ),
              ),
              if (isEnabled)
                Icon(
                  isSelected ? Icons.check_circle_rounded : Icons.circle_outlined, 
                  color: isSelected ? color : (isDark ? Colors.white10 : Colors.grey[300]),
                  size: 24,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
