import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/profile_manager.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../providers/general_settings_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/font_provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/localization/app_localizations.dart';
import '../../services/hive_helper.dart';
import '../../models/transaction.dart';
import '../../providers/transactions_provider.dart';
import '../../providers/accounts_provider.dart';

import 'export_data_screen.dart';
import 'import_data_screen.dart';
import 'help_center_screen.dart';
import 'privacy_policy_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeProvider);
    final selectedCurrency = ref.watch(currencyProvider);
    final currentFont = ref.watch(fontProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF0B1120)
          : const Color(0xFFF8FAFC),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        systemOverlayStyle: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor,
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text('SETTINGS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26)),
      ),
      body: Stack(
        children: [

          SafeArea(
            child: ListView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              children: [
                _buildModernSectionHeader(
                  context.tr('preferences'),
                  Icons.tune_rounded,
                  isDark,
                ),
                _buildModernSettingsGroup([
                  _buildModernToggleTile(
                    icon: Icons.dark_mode_rounded,
                    title: context.tr('dark_mode'),
                    subtitle: themeMode == ThemeMode.dark
                        ? 'OLED Optimized'
                        : 'Bright Mode',
                    value: themeMode == ThemeMode.dark,
                    onChanged: (val) =>
                        ref.read(themeProvider.notifier).toggleTheme(),
                    color: AppTheme.primaryColor,
                    isDark: isDark,
                  ),
                  _buildModernActionTile(
                    icon: Icons.payments_rounded,
                    title: context.tr('currency'),
                    subtitle:
                        '${selectedCurrency.code} (${selectedCurrency.symbol})',
                    onTap: () => _showCurrencyPicker(context),
                    color: AppTheme.primaryColor,
                    isDark: isDark,
                  ),
                  _buildModernActionTile(
                    icon: Icons.font_download_rounded,
                    title: 'Font Style',
                    subtitle: currentFont == 'Inter' ? 'Default' : currentFont,
                    onTap: () => _showFontPicker(context),
                    color: AppTheme.primaryColor,
                    isDark: isDark,
                  ),
                ], isDark),


                const SizedBox(height: 32),
                _buildModernSectionHeader(
                  'Notifications',
                  Icons.campaign_rounded,
                  isDark,
                ),
                _buildModernSettingsGroup([
                  _buildModernToggleTile(
                    icon: Icons.edit_calendar_rounded,
                    title: 'Daily Reminder',
                    subtitle: ref.watch(generalSettingsProvider).dailyReminderEnabled ? 'At ${ref.watch(generalSettingsProvider).reminderTime}' : 'Never forget an expense',
                    value: ref
                        .watch(generalSettingsProvider)
                        .dailyReminderEnabled,
                    onChanged: (val) => ref
                        .read(generalSettingsProvider.notifier)
                        .updateDailyReminder(val),
                    color: AppTheme.primaryColor,
                    isDark: isDark,
                    extraTrailing: ref.watch(generalSettingsProvider).dailyReminderEnabled ? TextButton(
                      onPressed: () async {
                        final currentStr = ref.read(generalSettingsProvider).reminderTime;
                        final parts = currentStr.split(':');
                        final time = await showTimePicker(
                          context: context, 
                          initialTime: TimeOfDay(hour: int.tryParse(parts[0]) ?? 20, minute: int.tryParse(parts[1]) ?? 0),
                        );
                        if (time != null) {
                          final h = time.hour.toString().padLeft(2, '0');
                          final m = time.minute.toString().padLeft(2, '0');
                          ref.read(generalSettingsProvider.notifier).updateReminderTime('$h:$m');
                        }
                      },
                      child: Text(
                        'Edit Time', 
                        style: TextStyle(
                          color: const Color(0xFF8B5CF6), 
                          fontWeight: FontWeight.bold,
                          fontSize: 12
                        )
                      )
                    ) : null,
                  ),
                  _buildModernToggleTile(
                    icon: Icons.pie_chart_outline_rounded,
                    title: 'Budget Alerts',
                    subtitle: 'Notify near budget limit',
                    value: ref
                        .watch(generalSettingsProvider)
                        .budgetAlertsEnabled,
                    onChanged: (val) => ref
                        .read(generalSettingsProvider.notifier)
                        .updateBudgetAlerts(val),
                    color: AppTheme.primaryColor,
                    isDark: isDark,
                  ),
                ], isDark),

                const SizedBox(height: 32),
                _buildModernSectionHeader(
                  context.tr('data_storage'),
                  Icons.sd_storage_rounded,
                  isDark,
                ),
                _buildModernSettingsGroup([

                  _buildModernActionTile(
                    icon: Icons.ios_share_rounded,
                    title: context.tr('export_statement'),
                    subtitle: 'Download PDF/CSV records',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ExportDataScreen(),
                      ),
                    ),
                    color: AppTheme.primaryColor,
                    isDark: isDark,
                  ),
                  _buildModernActionTile(
                    icon: Icons.file_download_outlined,
                    title: context.tr('import_statement'),
                    subtitle: 'Import transactions from CSV',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ImportDataScreen(),
                      ),
                    ),
                    color: AppTheme.primaryColor,
                    isDark: isDark,
                  ),

                ], isDark),

                const SizedBox(height: 32),
                _buildModernSectionHeader(
                  context.tr('support'),
                  Icons.support_agent_rounded,
                  isDark,
                ),
                _buildModernSettingsGroup([
                  _buildModernActionTile(
                    icon: Icons.help_outline_rounded,
                    title: context.tr('help_center'),
                    subtitle: 'FAQs and tutorials',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const HelpCenterScreen(),
                      ),
                    ),
                    color: AppTheme.primaryColor,
                    isDark: isDark,
                  ),
                  _buildModernActionTile(
                    icon: Icons.shield_outlined,
                    title: context.tr('privacy_policy'),
                    subtitle: 'Terms and data usage',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const PrivacyPolicyScreen(),
                      ),
                    ),
                    color: AppTheme.primaryColor,
                    isDark: isDark,
                  ),
                ], isDark),

                const SizedBox(height: 40),
                _buildModernDangerZone(isDark),


                const SizedBox(height: 40),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModernSectionHeader(String title, IconData icon, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 16),
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: isDark ? Colors.white54 : Colors.grey[600],
          ),
          const SizedBox(width: 10),
          Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: isDark ? Colors.white54 : Colors.grey[600],
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModernSettingsGroup(List<Widget> children, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1E293B).withValues(alpha: 0.7)
            : Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.grey.withValues(alpha: 0.1),
        ),
        boxShadow: isDark
            ? []
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Column(
          children: List.generate(children.length, (index) {
            if (index == children.length - 1) return children[index];
            return Column(
              children: [
                children[index],
                Divider(
                  height: 1,
                  thickness: 1,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.grey.withValues(alpha: 0.1),
                  indent: 76,
                ),
              ],
            );
          }),
        ),
      ),
    );
  }

  Widget _buildModernToggleTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required Function(bool) onChanged,
    required Color color,
    required bool isDark,
    Widget? extraTrailing,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white54 : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
              ?extraTrailing,
              Switch.adaptive(
                value: value,
                onChanged: onChanged,
                activeThumbColor: Colors.white,
                activeTrackColor: color,
                inactiveThumbColor: isDark ? Colors.grey[400] : Colors.white,
                inactiveTrackColor: isDark ? Colors.white10 : Colors.grey[300],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModernActionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required Color color,
    required bool isDark,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white54 : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.black.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: isDark ? Colors.white54 : Colors.grey[600],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModernDangerZone(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF7F1D1D), const Color(0xFF450A0A)]
              : [const Color(0xFFFEF2F2), const Color(0xFFFEE2E2)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: Colors.red.withValues(alpha: isDark ? 0.2 : 0.5),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showResetDialog(context, ref),
          borderRadius: BorderRadius.circular(28),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.warning_rounded,
                    color: Colors.redAccent,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Delete All Data',
                        style: TextStyle(
                          color: isDark ? Colors.red[300] : Colors.red[700],
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Wipe all local and cloud data',
                        style: TextStyle(
                          color: isDark
                              ? Colors.red[200]!.withValues(alpha: 0.7)
                              : Colors.red[900]!.withValues(alpha: 0.7),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.delete_forever_rounded,
                  color: Colors.redAccent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showResetDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Data'),
        content: const Text('Are you sure you want to wipe all local data? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              final activeProfileId = ref.read(profileManagerProvider).activeProfileId;
              final transBox = HiveHelper.getBoxName('transactions', activeProfileId);
              final accBox = HiveHelper.getBoxName('accounts', activeProfileId);
              
              if (Hive.isBoxOpen(transBox)) await Hive.box<Transaction>(transBox).clear();
              if (Hive.isBoxOpen(accBox)) await Hive.box(accBox).clear();
              if (Hive.isBoxOpen('settings')) await Hive.box('settings').clear();
              
              ref.invalidate(transactionsProvider);
              ref.invalidate(analyticsTransactionsProvider);
              ref.invalidate(accountsProvider);
              
              if (context.mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('All data cleared.')),
                );
              }
            },
            child: const Text('Reset', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _showCurrencyPicker(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.7,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 24),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? Colors.white12 : Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Text(
                context.tr('currency'),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black,
                ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                itemCount: worldCurrencies.length,
                separatorBuilder: (context, index) => Divider(
                  height: 1,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.grey[100],
                ),
                itemBuilder: (context, index) {
                  final c = worldCurrencies[index];
                  final isSelected = ref.watch(currencyProvider).code == c.code;
                  return ListTile(
                    onTap: () {
                      ref.read(currencyProvider.notifier).setCurrency(c);
                      Navigator.pop(context);
                    },
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF0F172A)
                            : Colors.grey[100],
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          c.symbol,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black,
                          ),
                        ),
                      ),
                    ),
                    title: Text(
                      '${c.name} (${c.code})',
                      style: TextStyle(
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: isDark ? Colors.white : Colors.black,
                      ),
                    ),
                    trailing: isSelected
                        ? const Icon(
                            Icons.check_circle,
                            color: AppTheme.primaryColor,
                          )
                        : null,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
  void _showFontPicker(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    
    final appFonts = [
      'Inter',
      'Arial', 'ComicSans', 'TimesNewRoman', 'Trebuchet', 'Verdana', 
      'Tahoma', 'Impact', 'Garamond', 'CooperBlack', 'Rockwell',
      'Kalpurush', 'SolaimanLipi', 'AmarBangla', 'BenSenHandwriting', 
      'BanglaAkademi', 'ShorifBongobondhu', 'Aranya', 'Sucharita', 
      'Akkhor', 'SrabonSajib',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.7,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 24),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? Colors.white12 : Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Text(
                'Select Font',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black,
                ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                itemCount: appFonts.length,
                separatorBuilder: (context, index) => Divider(
                  height: 1,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.grey[100],
                ),
                itemBuilder: (context, index) {
                  final f = appFonts[index];
                  final isSelected = ref.watch(fontProvider) == f;
                  return ListTile(
                    onTap: () {
                      ref.read(fontProvider.notifier).setFont(f);
                      Navigator.pop(context);
                    },
                    title: Text(
                      f == 'Inter' ? 'Default (Inter / Outfit / Hind Siliguri)' : f,
                      style: TextStyle(
                        fontFamily: f == 'Inter' ? null : f,
                        fontSize: 16,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isDark ? Colors.white : Colors.black,
                      ),
                    ),
                    subtitle: Text(
                      'The quick brown fox jumps over the lazy dog.\nআমার সোনার বাংলা আমি তোমায় ভালোবাসি।',
                      style: TextStyle(
                        fontFamily: f == 'Inter' ? null : f,
                        fontSize: 12,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                    trailing: isSelected
                        ? const Icon(
                            Icons.check_circle,
                            color: AppTheme.primaryColor,
                          )
                        : null,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
