import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/profile_manager.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../providers/settings_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/font_provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/localization/app_localizations.dart';
import '../../services/hive_helper.dart';
import '../../providers/transactions_provider.dart';
import '../../providers/accounts_provider.dart';
import '../../providers/savings_provider.dart';
import '../../providers/budgets_provider.dart';
import '../../providers/subscriptions_provider.dart';
import '../../providers/notes_provider.dart';
import '../../providers/loans_provider.dart';
import '../../providers/categories_provider.dart';
import '../../providers/split_bill_provider.dart';
import '../../providers/sync_logs_provider.dart';
import 'export_data_screen.dart';
import 'import_data_screen.dart';
import 'cloud_sync_screen.dart';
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
    final selectedCurrency = ref.watch(currencyProvider);
    final currentFont = ref.watch(fontProvider);
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        systemOverlayStyle: theme.brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          color: theme.colorScheme.onSurface,
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: Text('SETTINGS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: theme.colorScheme.onSurface.withValues(alpha: 0.5))),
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
                  theme,
                ),
                _buildModernSettingsGroup([

                  _buildModernActionTile(
                    icon: Icons.payments_rounded,
                    title: context.tr('currency'),
                    subtitle:
                        '${selectedCurrency.code} (${selectedCurrency.symbol})',
                    onTap: () => _showCurrencyPicker(context),
                    color: AppTheme.primaryColor,
                  ),
                  _buildModernActionTile(
                    icon: Icons.font_download_rounded,
                    title: 'Font Style',
                    subtitle: currentFont == 'Inter' ? 'Default' : currentFont,
                    onTap: () => _showFontPicker(context),
                    color: AppTheme.primaryColor,
                  ),
                ], theme),




                const SizedBox(height: 32),
                _buildModernSectionHeader(
                  context.tr('data_storage'),
                  Icons.sd_storage_rounded,
                  theme,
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
                  ),
                  _buildModernActionTile(
                    icon: Icons.cloud_sync_rounded,
                    title: 'Cloud Backup',
                    subtitle: 'Securely sync data to Google Drive',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const CloudSyncScreen(),
                      ),
                    ),
                    color: AppTheme.primaryColor,
                  ),
                ], theme),

                const SizedBox(height: 32),
                _buildModernSectionHeader(
                  context.tr('support'),
                  Icons.support_agent_rounded,
                  theme,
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
                  ),
                ], theme),
                
                const SizedBox(height: 40),
                _buildModernDangerZone(theme),


                const SizedBox(height: 40),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModernSectionHeader(String title, IconData icon, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 16),
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: theme.colorScheme.onSurfaceVariant,
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModernSettingsGroup(List<Widget> children, ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.shadow.withValues(alpha: 0.05),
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
                  color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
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
    Widget? extraTrailing,
  }) {
    final theme = Theme.of(context);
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
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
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
                inactiveThumbColor: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                inactiveTrackColor: theme.colorScheme.surfaceContainer,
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
  }) {
    final theme = Theme.of(context);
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
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModernDangerZone(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [theme.colorScheme.error.withValues(alpha: 0.2), theme.colorScheme.error.withValues(alpha: 0.05)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: theme.colorScheme.error.withValues(alpha: 0.5),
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
                    color: theme.colorScheme.error.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.warning_rounded,
                    color: theme.colorScheme.error,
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
                          color: theme.colorScheme.error,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Wipe all local and cloud data',
                        style: TextStyle(
                          color: theme.colorScheme.error.withValues(alpha: 0.7),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.delete_forever_rounded,
                  color: theme.colorScheme.error,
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
              final profiles = ref.read(profileManagerProvider).profiles;

              for (var profile in profiles) {
                final pId = profile.id;
                
                await Hive.deleteBoxFromDisk(HiveHelper.getBoxName('expenses', pId));
                await Hive.deleteBoxFromDisk(HiveHelper.getBoxName('transactions', pId));
                await Hive.deleteBoxFromDisk(HiveHelper.getBoxName('accounts', pId));
                await Hive.deleteBoxFromDisk(HiveHelper.getBoxName('loans', pId));
                await Hive.deleteBoxFromDisk(HiveHelper.getBoxName('savings_goals', pId));
                await Hive.deleteBoxFromDisk(HiveHelper.getBoxName('subscriptions', pId));
                await Hive.deleteBoxFromDisk(HiveHelper.getBoxName('notes', pId));
                await Hive.deleteBoxFromDisk(HiveHelper.getBoxName('categories', pId));
                await Hive.deleteBoxFromDisk(HiveHelper.getBoxName('budgets', pId));
                await Hive.deleteBoxFromDisk(HiveHelper.getBoxName('split_bill_data', pId));
                
                // Reopen them immediately so that providers don't crash when invalidated
                await HiveHelper.openProfileBoxes(pId);
              }
              
              if (Hive.isBoxOpen('sync_logs')) await Hive.box('sync_logs').clear();
              if (Hive.isBoxOpen('settings')) {
                await Hive.box('settings').delete('last_backup_cache');
              }
              
              ref.invalidate(transactionsProvider);
              ref.invalidate(analyticsTransactionsProvider);
              ref.invalidate(accountsProvider);
              ref.invalidate(savingsGoalsProvider);
              ref.invalidate(budgetsProvider);
              ref.invalidate(subscriptionsProvider);
              ref.invalidate(notesProvider);
              ref.invalidate(loansProvider);
              ref.invalidate(categoriesProvider);
              ref.invalidate(splitBillProvider);
              ref.invalidate(syncLogsProvider);
              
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
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.7,
        decoration: BoxDecoration(
          color: theme.cardTheme.color,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 24),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainer,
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
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                itemCount: worldCurrencies.length,
                separatorBuilder: (context, index) => Divider(
                  height: 1,
                  color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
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
                        color: theme.colorScheme.surfaceContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          c.symbol,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.onSurface,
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
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    trailing: isSelected
                        ? Icon(
                            Icons.check_circle,
                            color: theme.colorScheme.primary,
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
          color: theme.cardTheme.color,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 24),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainer,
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
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                itemCount: appFonts.length,
                separatorBuilder: (context, index) => Divider(
                  height: 1,
                  color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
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
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    subtitle: Text(
                      'The quick brown fox jumps over the lazy dog.\nআমার সোনার বাংলা আমি তোমায় ভালোবাসি।',
                      style: TextStyle(
                        fontFamily: f == 'Inter' ? null : f,
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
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
