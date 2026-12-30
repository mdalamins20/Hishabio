import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:file_picker/file_picker.dart';
import 'package:csv/csv.dart';

import '../../core/theme/app_theme.dart';
import '../../core/localization/app_localizations.dart';
import '../../providers/transactions_provider.dart';
import '../../models/transaction.dart';
import '../../providers/categories_provider.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';

class ImportDataScreen extends ConsumerStatefulWidget {
  const ImportDataScreen({super.key});

  @override
  ConsumerState<ImportDataScreen> createState() => _ImportDataScreenState();
}

class _ImportDataScreenState extends ConsumerState<ImportDataScreen> {
  bool _isImporting = false;

  Future<void> _pickAndImportCSV() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
        withData: true,
      );

      if (result != null && result.files.isNotEmpty) {
        if (!mounted) return;
        setState(() => _isImporting = true);
        
        List<List<dynamic>> fields;
        final file = result.files.single;

        if (kIsWeb || file.bytes != null) {
          var csvString = utf8.decode(file.bytes!, allowMalformed: true);
          if (csvString.startsWith('\uFEFF')) csvString = csvString.substring(1);
          fields = const CsvDecoder().convert(csvString);
        } else if (file.path != null) {
          final bytes = await File(file.path!).readAsBytes();
          var csvString = utf8.decode(bytes, allowMalformed: true);
          if (csvString.startsWith('\uFEFF')) csvString = csvString.substring(1);
          fields = const CsvDecoder().convert(csvString);
        } else {
          throw Exception("Could not read file data.");
        }
            
        if (fields.length <= 1) {
          throw Exception("CSV is empty or invalid format.");
        }
        
        int importedCount = 0;
        final List<Transaction> batchTransactions = [];
        
        // Auto-detect whether column 2 is Date or Type from the header row (supports both template orders!)
        final header = fields.first.map((e) => e.toString().trim().toLowerCase()).toList();
        final bool col2IsDate = header.length > 4 && (header[2].contains('date') || header[4].contains('type'));
        
        for (var i = 1; i < fields.length; i++) {
          final row = fields[i];
          if (row.isEmpty || row.length < 5) continue; // skip invalid rows
          
          try {
             final title = row[0].toString().trim();
             final amountStr = row[1].toString().replaceAll(RegExp(r'[^0-9.]'), '');
             final amount = double.tryParse(amountStr) ?? 0.0;
             
             final dateStr = (col2IsDate ? row[2] : row[4]).toString().trim();
             final categoryStr = row[3].toString().trim();
             final typeStr = (col2IsDate ? row[4] : row[2]).toString().trim().toUpperCase();
             final noteStr = row.length > 5 ? row[5].toString().trim() : '';
             final accountStr = row.length > 6 ? row[6].toString().trim() : 'Cash';
             
             if (title.isEmpty || amount <= 0) continue;
             
             DateTime date = DateTime.now();
             try {
               // First try standard ISO format
               date = DateTime.parse(dateStr);
             } catch (_) {
               // Robust parsing
               try {
                 // Try to remove time part if any (e.g. "25/06/2026 03:34 PM" -> "25/06/2026")
                 final dateOnlyStr = dateStr.split(' ')[0];
                 final parts = dateOnlyStr.split(RegExp(r'[/.-]'));
                 
                 if (parts.length >= 3) {
                   int p1 = int.parse(parts[0]);
                   int p2 = int.parse(parts[1]);
                   int p3 = int.parse(parts[2]);
                   
                   // Assuming YYYY is the 4-digit one
                   if (p3 > 1000) {
                     date = DateTime(p3, p2, p1);
                   } else if (p1 > 1000) {
                     date = DateTime(p1, p2, p3);
                   }
                 } else {
                   // Try to parse text months like "Jan 15 2024"
                   final matches = RegExp(r'\d+').allMatches(dateStr).map((m) => int.parse(m.group(0)!)).toList();
                   if (matches.length >= 3) {
                     if (matches[2] > 1000) {
                       date = DateTime(matches[2], matches[1], matches[0]);
                     } else if (matches[0] > 1000) {
                       date = DateTime(matches[0], matches[1], matches[2]);
                     }
                   }
                 }
               } catch (e) {
                 // Do nothing, leave it as DateTime.now() if all fails
               }
             }
             
             final type = typeStr == 'INCOME' ? TransactionType.income : TransactionType.expense;
             
             final newTx = Transaction(
               id: const Uuid().v4(),
               title: title,
               amount: amount,
               date: date,
               category: categoryStr,
               type: type,
               note: noteStr,
               account: accountStr.isEmpty ? 'Cash' : accountStr,
             );
             
             batchTransactions.add(newTx);
             importedCount++;
          } catch (e) {
             // skip invalid rows
          }
        }
        
        if (batchTransactions.isNotEmpty) {
           await ref.read(transactionsProvider.notifier).importTransactions(batchTransactions);
        }
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${context.tr('import_success')} ($importedCount items)'),
            backgroundColor: Colors.green,
          ));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.tr('import_error')),
          backgroundColor: Colors.red,
        ));
      }
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  Future<void> _downloadSampleTemplate() async {
    try {
      final categories = ref.read(categoriesProvider);
      
      String csvContent = "Title,Amount,Date(YYYY-MM-DD),Category,Type,Note,Account\n";
      csvContent += "Grocery Shopping,150.0,2026-06-25,Food,EXPENSE,Weekly groceries,Cash\n";
      csvContent += "Monthly Salary,5000.0,2026-06-01,Salary,INCOME,Salary deposit,Bank\n";
      csvContent += "\n\n--- INSTRUCTIONS ---\n";
      csvContent += "DO NOT edit the first row (headers).\n";
      csvContent += "Type must be either: INCOME or EXPENSE\n";
      csvContent += "Available Categories:\n";
      for (var cat in categories) {
        csvContent += "${cat.name} (${cat.isIncome ? 'INCOME' : 'EXPENSE'})\n";
      }
      
      Directory? directory;
      if (!kIsWeb && Platform.isAndroid) {
        directory = Directory('/storage/emulated/0/Download');
        if (!await directory.exists()) {
          directory = await getExternalStorageDirectory();
        }
      } else if (!kIsWeb) {
        directory = await getApplicationDocumentsDirectory();
      }
      
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final file = File("${directory?.path ?? ''}/Hishabio_Import_Template_$timestamp.csv");
      await file.writeAsBytes(utf8.encode('\uFEFF$csvContent'), flush: true);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Saved to Downloads: Hishabio_Import_Template_$timestamp.csv'),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: 'OPEN',
            textColor: Colors.white,
            onPressed: () {
              OpenFilex.open(file.path);
            },
          ),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Could not generate template: $e'),
          backgroundColor: Colors.red,
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      bottomNavigationBar: _buildFloatingImportButton(theme, context),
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
                  icon: Icon(Icons.arrow_back_ios_new_rounded, color: theme.colorScheme.onSurface, size: 20),
                  onPressed: () => Navigator.maybePop(context),
                ),
                title: Text(
                  context.tr('import_data').toUpperCase(),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900, 
                    letterSpacing: 2,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5)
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
                        context.tr('secure_import'),
                        style: TextStyle(
                          fontSize: 18, 
                          fontWeight: FontWeight.w900, 
                          color: theme.colorScheme.onSurface
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.tr('import_desc'),
                        style: TextStyle(color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5), fontSize: 13, height: 1.5),
                      ),
                      const SizedBox(height: 32),
                      
                      _buildInfoContainer(theme, context),
                      
                      const SizedBox(height: 24),
                      Center(
                        child: TextButton.icon(
                          onPressed: _downloadSampleTemplate,
                          icon: const Icon(Icons.download_rounded),
                          label: const Text('Download Sample Template'),
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.primaryColor,
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(color: AppTheme.primaryColor.withValues(alpha: 0.3)),
                            ),
                          ),
                        ),
                      ),
                      
                      const SizedBox(height: 120), // Space for button
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_isImporting) _buildLoadingOverlay(theme, context),
        ],
      ),
    );
  }

  Widget _buildInfoContainer(ThemeData theme, BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [BoxShadow(color: theme.colorScheme.shadow.withValues(alpha: 0.05), blurRadius: 20, offset: const Offset(0, 10))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline_rounded, color: AppTheme.primaryColor, size: 20),
              const SizedBox(width: 8),
              Text(
                'CSV Format Required',
                style: TextStyle(fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface),
              )
            ],
          ),
          const SizedBox(height: 16),
          Text(
            context.tr('import_instructions'),
            style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text(
                'Coffee, 15.0, 2026-06-25, Food, EXPENSE, Morning coffee, Cash\nSalary, 5000.0, 2026-06-01, Salary, INCOME, June Salary, Bank',
                style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingImportButton(ThemeData theme, BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [theme.colorScheme.primary, theme.colorScheme.primary.withValues(alpha: 0.8)],
              begin: Alignment.topLeft, end: Alignment.bottomRight
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: theme.colorScheme.primary.withValues(alpha: 0.3), 
                blurRadius: 20, 
                offset: const Offset(0, 10)
              )
            ],
          ),
          child: ElevatedButton(
            onPressed: _pickAndImportCSV,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.file_upload_rounded, size: 20),
                const SizedBox(width: 12),
                Text(context.tr('select_file'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingOverlay(ThemeData theme, BuildContext context) {
    return Container(
      color: Colors.black.withValues(alpha: 0.7),
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: theme.cardTheme.color, 
            borderRadius: BorderRadius.circular(28)
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: theme.colorScheme.primary),
              const SizedBox(height: 24),
              Text(
                'Importing data...', 
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  color: theme.colorScheme.onSurface
                )
              ),
            ],
          ),
        ),
      ),
    );
  }
}
