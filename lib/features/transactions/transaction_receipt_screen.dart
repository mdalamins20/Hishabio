import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:gal/gal.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../models/transaction.dart';
import '../../providers/profile_manager.dart';
import '../../core/theme/app_theme.dart';
import 'add_transaction_screen.dart';


class TransactionReceiptScreen extends ConsumerStatefulWidget {
  final Transaction transaction;
  final String currencySymbol;

  const TransactionReceiptScreen({
    super.key,
    required this.transaction,
    required this.currencySymbol,
  });

  @override
  ConsumerState<TransactionReceiptScreen> createState() => _TransactionReceiptScreenState();
}

class _TransactionReceiptScreenState extends ConsumerState<TransactionReceiptScreen> {
  final GlobalKey _globalKey = GlobalKey();

  Future<void> _captureAndSave() async {
    try {
      final boundary = _globalKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;

      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final pngBytes = byteData!.buffer.asUint8List();

      // Check for gallery permission using permission_handler
      var storageStatus = await Permission.storage.request();
      var photosStatus = await Permission.photos.request();

      if (storageStatus.isGranted || photosStatus.isGranted) {
        // Save directly to Gallery
        await Gal.putImageBytes(pngBytes, album: 'Hishabio');
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Receipt saved to Gallery (Hishabio folder)!'), backgroundColor: Colors.green),
          );
        }
      } else if (storageStatus.isPermanentlyDenied || photosStatus.isPermanentlyDenied) {
        if (mounted) {
          _showPermissionDialog();
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Storage permission is required to save the receipt.'), backgroundColor: Colors.orange),
          );
        }
      }
    } catch (e) {
      debugPrint('Error saving to gallery: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _shareReceipt() async {
    try {
      RenderRepaintBoundary boundary = _globalKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      Uint8List pngBytes = byteData!.buffer.asUint8List();

      final tempDir = await getTemporaryDirectory();
      final file = await File('${tempDir.path}/receipt.png').create();
      await file.writeAsBytes(pngBytes);

      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)], 
        text: 'Transaction Receipt from Hishabio'
      ));
    } catch (e) {
      debugPrint('Error sharing receipt: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isIncome = widget.transaction.type == TransactionType.income;
    final theme = Theme.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: theme.brightness == Brightness.dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: theme.brightness == Brightness.dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: theme.scaffoldBackgroundColor,
        systemNavigationBarIconBrightness: theme.brightness == Brightness.dark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          title: const Text('Money Receipt', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          backgroundColor: Colors.transparent,
          elevation: 0,
          centerTitle: true,
          iconTheme: IconThemeData(color: theme.colorScheme.onSurface),
          actions: [
            if (!(ref.watch(profileManagerProvider).activeProfile?.isReadOnlyViewer ?? false))
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'Edit Transaction',
                onPressed: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (context) => AddTransactionScreen(
                        existingTransaction: widget.transaction,
                      ),
                    ),
                  );
                },
              ),
            const SizedBox(width: 8),
          ],
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarIconBrightness: theme.brightness == Brightness.dark ? Brightness.light : Brightness.dark,
            statusBarBrightness: theme.brightness == Brightness.dark ? Brightness.dark : Brightness.light,
          ),
        ),
        body: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            children: [
              const SizedBox(height: 10),
              RepaintBoundary(
                key: _globalKey,
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: BoxDecoration(
                    color: theme.cardTheme.color,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: theme.colorScheme.shadow.withValues(alpha: 0.15),
                        blurRadius: 40,
                        offset: const Offset(0, 20),
                      )
                    ],
                  ),
                  child: Column(
                    children: [
                      // Header with Logo
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.05),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                        ),
                        child: Center(
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: theme.scaffoldBackgroundColor,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(color: theme.colorScheme.shadow.withValues(alpha: 0.1), blurRadius: 10, offset: const Offset(0, 4))
                                  ],
                                ),
                                child: Image.asset('assets/logo.png', width: 40, height: 40),
                              ),
                              const SizedBox(height: 12),
                              Text('HISHABIO', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: theme.colorScheme.onSurface, letterSpacing: 3)),
                              const SizedBox(height: 4),
                              Text('Digital Receipt', style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant, letterSpacing: 1)),
                            ],
                          ),
                        ),
                      ),
                      
                      // Dashed line
                      Row(
                        children: List.generate(
                          30, 
                          (index) => Expanded(
                            child: Container(
                              color: index % 2 == 0 ? Colors.transparent : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
                              height: 2,
                            ),
                          )
                        ),
                      ),

                      // Content Body
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 32),
                        child: Column(
                          children: [
                            // Status Chip
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                color: (isIncome ? Colors.green : Colors.red).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(100),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(isIncome ? Icons.check_circle_rounded : Icons.check_circle_rounded, color: isIncome ? Colors.green : Colors.red, size: 14),
                                  const SizedBox(width: 6),
                                  Text(
                                    isIncome ? 'SUCCESSFUL' : 'PAID',
                                    style: TextStyle(color: isIncome ? Colors.green : Colors.red, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 32),
                            
                            // Amount Section
                            Text(
                              isIncome ? 'Amount Received' : 'Total Payment',
                              style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600, letterSpacing: 0.5),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${widget.currencySymbol}${NumberFormat('#,##0.00').format(widget.transaction.amount)}',
                              style: TextStyle(
                                fontSize: 42, 
                                fontWeight: FontWeight.w900, 
                                color: theme.colorScheme.onSurface,
                                letterSpacing: -1.5,
                              ),
                            ),
                            const SizedBox(height: 40),
                            
                            // Detail Rows
                            _buildDetailRow(
                              'Transaction ID',
                              (widget.transaction.id.length > 10
                                      ? widget.transaction.id.substring(0, 10)
                                      : widget.transaction.id)
                                  .toUpperCase(),
                              theme,
                            ),
                            _buildDetailRow('Date', DateFormat('MMM dd, yyyy').format(widget.transaction.date), theme),
                            _buildDetailRow('Time', DateFormat('hh:mm a').format(widget.transaction.date), theme),
                            _buildDetailRow('Category', widget.transaction.category, theme),
                            _buildDetailRow('Account', widget.transaction.account, theme),
                            if (widget.transaction.note.isNotEmpty)
                              _buildDetailRow('Reference', widget.transaction.note, theme),
                          ],
                        ),
                      ),
                      
                      // Footer
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.05),
                          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
                        ),
                        child: Column(
                          children: [
                            Text('Thank you for using Hishabio!', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.primaryColor)),
                            const SizedBox(height: 4),
                            Text('Securely generated on ${DateFormat('MMM dd, yyyy').format(DateTime.now())}', style: const TextStyle(fontSize: 9, color: Colors.grey)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 32),
              
              // Actions
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: _captureAndSave,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          decoration: BoxDecoration(
                            color: theme.cardTheme.color,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(color: theme.colorScheme.shadow.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 5))
                            ],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.file_download_outlined, size: 20),
                              const SizedBox(width: 10),
                              const Text('Save', style: TextStyle(fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: GestureDetector(
                        onTap: _shareReceipt,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [AppTheme.primaryColor, AppTheme.primaryColor.withValues(alpha: 0.8)],
                            ),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(color: AppTheme.primaryColor.withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 5))
                            ],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.share_outlined, color: Colors.white, size: 20),
                              const SizedBox(width: 10),
                              const Text('Share', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  void _showPermissionDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Permission Required'),
        content: const Text('Storage permission is permanently denied. Please enable it in app settings to save receipts.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              openAppSettings();
              Navigator.pop(context);
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }


  Widget _buildDetailRow(String label, String value, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 13)),
          const SizedBox(width: 20),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              softWrap: true,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: theme.colorScheme.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}
