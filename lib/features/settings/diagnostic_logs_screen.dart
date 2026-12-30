import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import '../../services/app_logger.dart';

class DiagnosticLogsScreen extends StatefulWidget {
  const DiagnosticLogsScreen({super.key});

  @override
  State<DiagnosticLogsScreen> createState() => _DiagnosticLogsScreenState();
}

class _DiagnosticLogsScreenState extends State<DiagnosticLogsScreen> {
  String _logs = '';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadLogs(showLoading: false);
  }

  Future<void> _loadLogs({bool showLoading = true}) async {
    if (showLoading && mounted) setState(() => _isLoading = true);
    final logs = await AppLogger.getRecentLogs();
    if (mounted) {
      setState(() {
        _logs = logs.isEmpty ? 'No diagnostic logs recorded yet.' : logs;
        _isLoading = false;
      });
    }
  }

  Future<void> _copyLogs() async {
    await Clipboard.setData(ClipboardData(text: _logs));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('All diagnostic logs copied to clipboard!'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _clearLogs() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Diagnostic Logs?'),
        content: const Text('This will delete all saved session logs and breadcrumbs.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await AppLogger.clearLogs();
      if (!mounted) return;
      await _loadLogs();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Diagnostic Logs'),
        actions: [
          IconButton(
            tooltip: 'Refresh Logs',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadLogs,
          ),
          IconButton(
            tooltip: 'Copy to Clipboard',
            icon: const Icon(Icons.copy_rounded),
            onPressed: _logs.isNotEmpty ? _copyLogs : null,
          ),
          IconButton(
            tooltip: 'Clear Logs',
            icon: const Icon(Icons.delete_sweep_rounded),
            onPressed: _logs.isNotEmpty ? _clearLogs : null,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                  child: Row(
                    children: [
                      const Icon(Icons.monitor_heart_rounded, color: AppTheme.primaryColor, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Tracks taps, navigation, state & auto-diagnoses crashes in real-time.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark ? Colors.grey[300] : Colors.grey[700],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    margin: const EdgeInsets.all(12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark ? Colors.white12 : Colors.black12,
                      ),
                    ),
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: SelectableText(
                        _logs,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: Color(0xFF38BDF8),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
