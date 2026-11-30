import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/loan.dart';
import '../models/note_model.dart';
import '../models/savings_goal.dart';
import '../models/subscription.dart';
import '../models/transaction.dart';
import '../providers/split_bill_provider.dart';

/// Centralized, 100% offline-capable PDF generation service with native Bengali
/// OpenType/HarfBuzz shaping via HTML-to-PDF rendering and local font fallback.
class PdfService {
  static const HtmlEscape _htmlEscape = HtmlEscape();
  static String? _cachedFontCss;

  static String _esc(String value) => _htmlEscape.convert(value);

  /// Extract readable plain text from either plain strings or Flutter Quill JSON deltas.
  static String _extractPlainText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('[')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List) {
          final buffer = StringBuffer();
          for (final op in decoded) {
            if (op is Map && op['insert'] is String) {
              buffer.write(op['insert'] as String);
            }
          }
          final extracted = buffer.toString().trim();
          if (extracted.isNotEmpty) return extracted;
        }
      } catch (_) {}
    }
    return trimmed;
  }

  /// Build offline @font-face CSS using bundled Hind Siliguri fonts so Bengali
  /// renders cleanly with full conjuncts (যুক্তবর্ণ) even with zero internet.
  static Future<String> _getFontCss() async {
    if (_cachedFontCss != null) return _cachedFontCss!;
    try {
      final regularData = await rootBundle.load('assets/fonts/HindSiliguri-Regular.ttf');
      final boldData = await rootBundle.load('assets/fonts/HindSiliguri-Bold.ttf');
      final regB64 = base64Encode(regularData.buffer.asUint8List());
      final boldB64 = base64Encode(boldData.buffer.asUint8List());
      _cachedFontCss = '''
        @font-face {
          font-family: 'HishabioBengali';
          src: url(data:font/ttf;base64,$regB64) format('truetype');
          font-weight: 400;
          font-style: normal;
        }
        @font-face {
          font-family: 'HishabioBengali';
          src: url(data:font/ttf;base64,$boldB64) format('truetype');
          font-weight: 700;
          font-style: normal;
        }
      ''';
    } catch (e) {
      debugPrint('PdfService local font CSS fallback: $e');
      _cachedFontCss = '';
    }
    return _cachedFontCss!;
  }

  /// Load local bundled TTF fonts for fallback pw.Document rendering (100% offline).
  static Future<pw.ThemeData> _loadFallbackPdfTheme() async {
    try {
      final regBytes = await rootBundle.load('assets/fonts/HindSiliguri-Regular.ttf');
      final boldBytes = await rootBundle.load('assets/fonts/HindSiliguri-Bold.ttf');
      final notoBytes = await rootBundle.load('assets/fonts/NotoSansBengali-Regular.ttf');
      final font = pw.Font.ttf(regBytes);
      final boldFont = pw.Font.ttf(boldBytes);
      final fallbackFont = pw.Font.ttf(notoBytes);
      return pw.ThemeData.withFont(
        base: font,
        bold: boldFont,
        italic: font,
        boldItalic: boldFont,
        fontFallback: [fallbackFont],
      );
    } catch (_) {
      final notoReg = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSansBengali-Regular.ttf'));
      final notoBold = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSansBengali-Bold.ttf'));
      return pw.ThemeData.withFont(
        base: notoReg,
        bold: notoBold,
        italic: notoReg,
        boldItalic: notoBold,
      );
    }
  }

  static String _baseStyles(String fontCss) => '''
    <style>
      $fontCss
      * { box-sizing: border-box; margin: 0; padding: 0; }
      body {
        font-family: 'HishabioBengali', 'Noto Sans Bengali', 'Hind Siliguri', sans-serif;
        color: #1E293B;
        font-size: 12px;
        line-height: 1.5;
        padding: 18px 22px;
        background: #FFFFFF;
      }
      .header {
        display: flex;
        justify-content: space-between;
        align-items: flex-start;
        border-bottom: 2px solid #002743;
        padding-bottom: 14px;
        margin-bottom: 18px;
      }
      .brand {
        font-size: 24px;
        font-weight: 700;
        color: #002743;
        letter-spacing: 0.4px;
      }
      .subtitle {
        font-size: 11px;
        color: #64748B;
        margin-top: 2px;
      }
      .meta {
        text-align: right;
        font-size: 11px;
        color: #475569;
      }
      .summary-grid {
        display: flex;
        gap: 12px;
        margin-bottom: 22px;
      }
      .card {
        flex: 1;
        padding: 12px 14px;
        border-radius: 10px;
        border: 1px solid #E2E8F0;
      }
      .card-income { background: #ECFDF5; border-color: #A7F3D0; color: #065F46; }
      .card-expense { background: #FEF2F2; border-color: #FECACA; color: #991B1B; }
      .card-net { background: #EFF6FF; border-color: #BFDBFE; color: #002743; }
      .card-label {
        font-size: 10px;
        font-weight: 700;
        text-transform: uppercase;
        letter-spacing: 0.5px;
        opacity: 0.85;
      }
      .card-value {
        font-size: 17px;
        font-weight: 700;
        margin-top: 4px;
      }
      h2 {
        font-size: 15px;
        font-weight: 700;
        color: #002743;
        margin: 18px 0 8px 0;
        padding-bottom: 4px;
        border-bottom: 1px solid #E2E8F0;
      }
      table {
        width: 100%;
        border-collapse: collapse;
        margin-bottom: 16px;
        font-size: 11px;
      }
      thead { display: table-header-group; }
      tr { page-break-inside: avoid; }
      th {
        background: #002743;
        color: #FFFFFF;
        text-align: left;
        padding: 8px 10px;
        font-weight: 700;
      }
      td {
        padding: 7px 10px;
        border-bottom: 1px solid #E2E8F0;
        vertical-align: top;
        word-break: break-word;
      }
      tbody tr:nth-child(even) { background: #F8FAFC; }
      .num { text-align: right; white-space: nowrap; font-weight: 700; }
      .badge {
        display: inline-block;
        padding: 2px 7px;
        border-radius: 6px;
        font-size: 9px;
        font-weight: 700;
      }
      .badge-income { background: #D1FAE5; color: #065F46; }
      .badge-expense { background: #FEE2E2; color: #991B1B; }
      .badge-transfer { background: #E0E7FF; color: #3730A3; }
      .note-box {
        border: 1px solid #E2E8F0;
        border-radius: 8px;
        padding: 10px 12px;
        margin-bottom: 10px;
        background: #F8FAFC;
        page-break-inside: avoid;
      }
      .note-title { font-size: 13px; font-weight: 700; color: #002743; }
      .note-date { font-size: 10px; color: #64748B; margin-bottom: 4px; }
      .note-body { font-size: 11px; color: #334155; white-space: pre-wrap; }
      .footer {
        margin-top: 24px;
        padding-top: 10px;
        border-top: 1px solid #E2E8F0;
        text-align: center;
        font-size: 10px;
        color: #94A3B8;
      }
    </style>
  ''';

  /// Convert HTML string to PDF bytes via native HarfBuzz engine, with local-font pw.Document fallback.
  static Future<Uint8List> _renderHtmlWithFallback({
    required String html,
    required Future<Uint8List> Function() fallbackBuilder,
  }) async {
    try {
      // Printing.convertHtml uses native Android WebView / iOS WKWebView (full HarfBuzz Bengali shaping)
      // ignore: deprecated_member_use
      final bytes = await Printing.convertHtml(
        format: PdfPageFormat.a4,
        html: html,
      );
      if (bytes.isNotEmpty) {
        return bytes;
      }
    } catch (e) {
      debugPrint('PdfService HTML-to-PDF failed, using local TTF fallback: $e');
    }
    return fallbackBuilder();
  }

  /// Generate Analytics & Transaction Statement PDF with full Bengali support.
  static Future<Uint8List> generateAnalyticsReport({
    required List<Transaction> transactions,
    required String currencySymbol,
    required String rangeLabel,
    required double totalIncome,
    required double totalExpense,
    required double netSavings,
  }) async {
    final fontCss = await _getFontCss();
    final reportDate = DateFormat('MMM d, yyyy').format(DateTime.now());
    final fmt = NumberFormat('#,##0.##');

    final rowsHtml = transactions.map((t) {
      final typeLabel = t.isTransfer
          ? 'TRANSFER'
          : (t.type == TransactionType.income ? 'INCOME' : 'EXPENSE');
      final badgeClass = t.isTransfer
          ? 'badge-transfer'
          : (t.type == TransactionType.income ? 'badge-income' : 'badge-expense');
      final sign = t.isTransfer ? '' : (t.type == TransactionType.income ? '+' : '-');
      return '''
        <tr>
          <td style="white-space:nowrap;">${DateFormat('yyyy-MM-dd').format(t.date)}</td>
          <td>${_esc(t.title)}</td>
          <td>${_esc(t.category)}</td>
          <td><span class="badge $badgeClass">$typeLabel</span></td>
          <td class="num">$sign${_esc(currencySymbol)}${fmt.format(t.amount)}</td>
        </tr>
      ''';
    }).join();

    final html = '''
      <!DOCTYPE html>
      <html lang="bn">
      <head>
        <meta charset="UTF-8" />
        ${_baseStyles(fontCss)}
      </head>
      <body>
        <div class="header">
          <div>
            <div class="brand">Hishabio</div>
            <div class="subtitle">Analytics &amp; Transaction Report</div>
          </div>
          <div class="meta">
            <div><strong>Report Date:</strong> ${_esc(reportDate)}</div>
            <div><strong>Range:</strong> ${_esc(rangeLabel)}</div>
          </div>
        </div>

        <div class="summary-grid">
          <div class="card card-income">
            <div class="card-label">Total Income</div>
            <div class="card-value">${_esc(currencySymbol)}${fmt.format(totalIncome)}</div>
          </div>
          <div class="card card-expense">
            <div class="card-label">Total Expense</div>
            <div class="card-value">${_esc(currencySymbol)}${fmt.format(totalExpense)}</div>
          </div>
          <div class="card card-net">
            <div class="card-label">Net Savings</div>
            <div class="card-value">${_esc(currencySymbol)}${fmt.format(netSavings)}</div>
          </div>
        </div>

        <h2>Transaction Details (${transactions.length})</h2>
        ${transactions.isEmpty ? '<p style="color:#64748B;">No transactions for this period.</p>' : '''
        <table>
          <thead>
            <tr>
              <th>Date</th>
              <th>Title</th>
              <th>Category</th>
              <th>Type</th>
              <th style="text-align:right;">Amount</th>
            </tr>
          </thead>
          <tbody>$rowsHtml</tbody>
        </table>
        '''}

        <div class="footer">Thank you for using Hishabio — Your secure finance partner</div>
      </body>
      </html>
    ''';

    return _renderHtmlWithFallback(
      html: html,
      fallbackBuilder: () async {
        final theme = await _loadFallbackPdfTheme();
        final pdf = pw.Document(theme: theme);
        pdf.addPage(
          pw.MultiPage(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(28),
            build: (_) => [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Hishabio', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF002743))),
                      pw.Text('Analytics & Transaction Report', style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('Report Date: $reportDate', style: const pw.TextStyle(fontSize: 10)),
                      pw.Text('Range: $rangeLabel', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 16),
              pw.Row(
                children: [
                  pw.Expanded(child: pw.Text('Income: $currencySymbol${fmt.format(totalIncome)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.green900))),
                  pw.Expanded(child: pw.Text('Expense: $currencySymbol${fmt.format(totalExpense)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.red900))),
                  pw.Expanded(child: pw.Text('Net: $currencySymbol${fmt.format(netSavings)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
                ],
              ),
              pw.SizedBox(height: 18),
              pw.TableHelper.fromTextArray(
                headers: ['Date', 'Title', 'Category', 'Type', 'Amount'],
                headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold),
                headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF002743)),
                cellStyle: const pw.TextStyle(fontSize: 10),
                data: transactions.map((t) => [
                  DateFormat('yyyy-MM-dd').format(t.date),
                  t.title,
                  t.category,
                  t.isTransfer ? 'TRANSFER' : t.type.name.toUpperCase(),
                  '$currencySymbol${fmt.format(t.amount)}',
                ]).toList(),
              ),
            ],
          ),
        );
        return pdf.save();
      },
    );
  }

  /// Generate Complete Financial Report PDF (Export Data screen) with full Bengali support.
  static Future<Uint8List> generateCompleteReport({
    required List<Transaction> transactions,
    required List<SavingsGoal> savings,
    required List<Subscription> subscriptions,
    required List<Loan> loans,
    required List<NoteModel> notes,
    required SplitBillState splitBillState,
    required String currencySymbol,
  }) async {
    final fontCss = await _getFontCss();
    final reportDate = DateFormat('MMMM dd, yyyy').format(DateTime.now());
    final fmt = NumberFormat('#,##0.##');

    final nonTransfer = transactions.where((t) => !t.isTransfer);
    final totalIncome = nonTransfer.where((t) => t.type == TransactionType.income).fold(0.0, (s, t) => s + t.amount);
    final totalExpense = nonTransfer.where((t) => t.type == TransactionType.expense).fold(0.0, (s, t) => s + t.amount);

    final sections = StringBuffer();

    if (transactions.isNotEmpty) {
      final rows = transactions.take(200).map((t) {
        final typeLabel = t.isTransfer ? 'TRANSFER' : t.type.name.toUpperCase();
        return '''
          <tr>
            <td style="white-space:nowrap;">${DateFormat('yyyy-MM-dd').format(t.date)}</td>
            <td>${_esc(t.title)}</td>
            <td>${_esc(t.category)}</td>
            <td>$typeLabel</td>
            <td class="num">${_esc(currencySymbol)}${fmt.format(t.amount)}</td>
          </tr>
        ''';
      }).join();
      sections.writeln('''
        <h2>Transactions History (${transactions.length})</h2>
        <table>
          <thead><tr><th>Date</th><th>Title</th><th>Category</th><th>Type</th><th style="text-align:right;">Amount</th></tr></thead>
          <tbody>$rows</tbody>
        </table>
      ''');
    }

    if (savings.isNotEmpty) {
      final rows = savings.map((s) {
        final pct = s.targetAmount > 0 ? ((s.currentAmount / s.targetAmount) * 100).clamp(0, 999).toStringAsFixed(1) : '0.0';
        return '''
          <tr>
            <td>${_esc(s.title)}</td>
            <td class="num">${_esc(currencySymbol)}${fmt.format(s.targetAmount)}</td>
            <td class="num">${_esc(currencySymbol)}${fmt.format(s.currentAmount)}</td>
            <td class="num">$pct%</td>
          </tr>
        ''';
      }).join();
      sections.writeln('''
        <h2>Savings Goals (${savings.length})</h2>
        <table>
          <thead><tr><th>Goal</th><th style="text-align:right;">Target</th><th style="text-align:right;">Current</th><th style="text-align:right;">Progress</th></tr></thead>
          <tbody>$rows</tbody>
        </table>
      ''');
    }

    if (subscriptions.isNotEmpty) {
      final rows = subscriptions.map((s) => '''
        <tr>
          <td>${_esc(s.title)}</td>
          <td class="num">${_esc(currencySymbol)}${fmt.format(s.amount)}</td>
          <td>${_esc(s.frequency)}</td>
          <td>${DateFormat('yyyy-MM-dd').format(s.nextRenewal)}</td>
        </tr>
      ''').join();
      sections.writeln('''
        <h2>Active Subscriptions (${subscriptions.length})</h2>
        <table>
          <thead><tr><th>Title</th><th style="text-align:right;">Amount</th><th>Frequency</th><th>Next Renewal</th></tr></thead>
          <tbody>$rows</tbody>
        </table>
      ''');
    }

    if (loans.isNotEmpty) {
      final rows = loans.map((l) => '''
        <tr>
          <td>${_esc(l.personName)}</td>
          <td class="num">${_esc(currencySymbol)}${fmt.format(l.amount)}</td>
          <td>${l.type == LoanType.lent ? 'Lent' : 'Borrowed'}</td>
          <td>${l.isPaid ? 'Paid' : 'Unpaid'}</td>
        </tr>
      ''').join();
      sections.writeln('''
        <h2>Debits &amp; Loans (${loans.length})</h2>
        <table>
          <thead><tr><th>Person</th><th style="text-align:right;">Amount</th><th>Type</th><th>Status</th></tr></thead>
          <tbody>$rows</tbody>
        </table>
      ''');
    }

    if (notes.isNotEmpty) {
      final noteBlocks = notes.map((n) => '''
        <div class="note-box">
          <div class="note-title">${_esc(n.title)}</div>
          <div class="note-date">${DateFormat('yyyy-MM-dd').format(n.dateModified)}</div>
          <div class="note-body">${_esc(_extractPlainText(n.content))}</div>
        </div>
      ''').join();
      sections.writeln('<h2>Notes (${notes.length})</h2>$noteBlocks');
    }

    if (splitBillState.expenses.isNotEmpty) {
      final rows = splitBillState.expenses.map((e) => '''
        <tr>
          <td>${_esc(e.title)}</td>
          <td class="num">${_esc(currencySymbol)}${fmt.format(e.amount)}</td>
          <td>${DateFormat('yyyy-MM-dd').format(e.date)}</td>
        </tr>
      ''').join();
      sections.writeln('''
        <h2>Split Bills (${splitBillState.members.length} Members • Total ${_esc(currencySymbol)}${fmt.format(splitBillState.totalSpent)})</h2>
        <table>
          <thead><tr><th>Expense</th><th style="text-align:right;">Amount</th><th>Date</th></tr></thead>
          <tbody>$rows</tbody>
        </table>
      ''');
    }

    final html = '''
      <!DOCTYPE html>
      <html lang="bn">
      <head>
        <meta charset="UTF-8" />
        ${_baseStyles(fontCss)}
      </head>
      <body>
        <div class="header">
          <div>
            <div class="brand">Hishabio</div>
            <div class="subtitle">Complete Financial Report</div>
          </div>
          <div class="meta">
            <div><strong>Generated:</strong> ${_esc(reportDate)}</div>
          </div>
        </div>

        <div class="summary-grid">
          <div class="card card-income">
            <div class="card-label">Total Income</div>
            <div class="card-value">${_esc(currencySymbol)}${fmt.format(totalIncome)}</div>
          </div>
          <div class="card card-expense">
            <div class="card-label">Total Expense</div>
            <div class="card-value">${_esc(currencySymbol)}${fmt.format(totalExpense)}</div>
          </div>
          <div class="card card-net">
            <div class="card-label">Net Balance</div>
            <div class="card-value">${_esc(currencySymbol)}${fmt.format(totalIncome - totalExpense)}</div>
          </div>
        </div>

        ${sections.toString()}

        <div class="footer">Generated by Hishabio • Offline Secure Finance Manager</div>
      </body>
      </html>
    ''';

    return _renderHtmlWithFallback(
      html: html,
      fallbackBuilder: () async {
        final theme = await _loadFallbackPdfTheme();
        final pdf = pw.Document(theme: theme);
        pdf.addPage(
          pw.MultiPage(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(28),
            build: (_) => [
              pw.Header(level: 0, text: 'Hishabio Complete Financial Report ($reportDate)'),
              if (transactions.isNotEmpty) ...[
                pw.Header(level: 1, text: 'Transactions History'),
                pw.TableHelper.fromTextArray(
                  headers: ['Date', 'Title', 'Amount', 'Category'],
                  data: transactions.take(200).map((t) => [
                    DateFormat('yyyy-MM-dd').format(t.date),
                    t.title,
                    '$currencySymbol${fmt.format(t.amount)}',
                    t.category,
                  ]).toList(),
                ),
              ],
              if (savings.isNotEmpty) ...[
                pw.Header(level: 1, text: 'Savings Goals'),
                pw.TableHelper.fromTextArray(
                  headers: ['Goal', 'Target', 'Current', 'Progress'],
                  data: savings.map((s) {
                    final pct = s.targetAmount > 0 ? ((s.currentAmount / s.targetAmount) * 100).toStringAsFixed(1) : '0.0';
                    return [s.title, '$currencySymbol${fmt.format(s.targetAmount)}', '$currencySymbol${fmt.format(s.currentAmount)}', '$pct%'];
                  }).toList(),
                ),
              ],
              if (loans.isNotEmpty) ...[
                pw.Header(level: 1, text: 'Debits & Loans'),
                pw.TableHelper.fromTextArray(
                  headers: ['Person', 'Amount', 'Type', 'Status'],
                  data: loans.map((l) => [l.personName, '$currencySymbol${fmt.format(l.amount)}', l.type.name, l.isPaid ? 'Paid' : 'Unpaid']).toList(),
                ),
              ],
              if (notes.isNotEmpty) ...[
                pw.Header(level: 1, text: 'Notes'),
                ...notes.map((n) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 8),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(n.title, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                      pw.Text(_extractPlainText(n.content), style: const pw.TextStyle(fontSize: 10)),
                    ],
                  ),
                )),
              ],
            ],
          ),
        );
        return pdf.save();
      },
    );
  }

  /// Generate Split Bill Settlement Invoice PDF with full Bengali support.
  static Future<Uint8List> generateSplitBillInvoice({
    required String currencySymbol,
    required SplitBillState state,
  }) async {
    final fontCss = await _getFontCss();
    final now = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());
    final fmt = NumberFormat('#,##0.##');

    final memberRows = state.members.map((m) {
      final net = m.deposit - state.sharePerPerson;
      final netColor = net >= 0 ? '#065F46' : '#991B1B';
      return '''
        <tr>
          <td>${_esc(m.name)}</td>
          <td class="num">${_esc(currencySymbol)}${fmt.format(m.deposit)}</td>
          <td class="num">${_esc(currencySymbol)}${fmt.format(state.sharePerPerson)}</td>
          <td class="num" style="color:$netColor;">${net >= 0 ? '+' : '-'}${_esc(currencySymbol)}${fmt.format(net.abs())}</td>
        </tr>
      ''';
    }).join();

    final expenseRows = state.expenses.map((e) => '''
      <tr>
        <td>${DateFormat('dd MMM yyyy').format(e.date)}</td>
        <td>${_esc(e.title)}</td>
        <td class="num">${_esc(currencySymbol)}${fmt.format(e.amount)}</td>
      </tr>
    ''').join();

    final html = '''
      <!DOCTYPE html>
      <html lang="bn">
      <head>
        <meta charset="UTF-8" />
        ${_baseStyles(fontCss)}
      </head>
      <body>
        <div class="header">
          <div>
            <div class="brand">HISHABIO</div>
            <div class="subtitle">Settlement Invoice</div>
          </div>
          <div class="meta">
            <div><strong>Date:</strong> ${_esc(now)}</div>
            <div><strong>Members:</strong> ${state.members.length}</div>
          </div>
        </div>

        <div class="summary-grid">
          <div class="card card-income">
            <div class="card-label">Total Collected</div>
            <div class="card-value">${_esc(currencySymbol)}${fmt.format(state.totalCollected)}</div>
          </div>
          <div class="card card-expense">
            <div class="card-label">Total Spent</div>
            <div class="card-value">${_esc(currencySymbol)}${fmt.format(state.totalSpent)}</div>
          </div>
          <div class="card card-net">
            <div class="card-label">Share / Person</div>
            <div class="card-value">${_esc(currencySymbol)}${fmt.format(state.sharePerPerson)}</div>
          </div>
        </div>

        <h2>Member Breakdown</h2>
        <table>
          <thead>
            <tr>
              <th>Member Name</th>
              <th style="text-align:right;">Deposit</th>
              <th style="text-align:right;">Expense Share</th>
              <th style="text-align:right;">Net Balance</th>
            </tr>
          </thead>
          <tbody>$memberRows</tbody>
        </table>

        ${state.expenses.isEmpty ? '' : '''
        <h2>Expense Details (${state.expenses.length})</h2>
        <table>
          <thead>
            <tr>
              <th>Date</th>
              <th>Expense</th>
              <th style="text-align:right;">Amount</th>
            </tr>
          </thead>
          <tbody>$expenseRows</tbody>
        </table>
        '''}

        <div class="footer">Thank you for using Hishabio</div>
      </body>
      </html>
    ''';

    return _renderHtmlWithFallback(
      html: html,
      fallbackBuilder: () async {
        final theme = await _loadFallbackPdfTheme();
        final pdf = pw.Document(theme: theme);
        pdf.addPage(
          pw.MultiPage(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(28),
            build: (_) => [
              pw.Header(level: 0, text: 'HISHABIO - SETTLEMENT INVOICE ($now)'),
              pw.Text('Total Collected: $currencySymbol${fmt.format(state.totalCollected)}  |  Total Spent: $currencySymbol${fmt.format(state.totalSpent)}  |  Share/Person: $currencySymbol${fmt.format(state.sharePerPerson)}'),
              pw.SizedBox(height: 16),
              pw.TableHelper.fromTextArray(
                headers: ['Member Name', 'Deposit', 'Expense Share', 'Net Balance'],
                data: state.members.map((m) {
                  final net = m.deposit - state.sharePerPerson;
                  return [
                    m.name,
                    '$currencySymbol${fmt.format(m.deposit)}',
                    '$currencySymbol${fmt.format(state.sharePerPerson)}',
                    '${net >= 0 ? "+" : "-"}$currencySymbol${fmt.format(net.abs())}',
                  ];
                }).toList(),
              ),
            ],
          ),
        );
        return pdf.save();
      },
    );
  }
}
