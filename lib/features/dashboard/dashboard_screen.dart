import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/transactions_provider.dart';
import '../../providers/categories_provider.dart';
import '../../models/category_model.dart';
import '../../models/transaction.dart';
import '../transactions/add_transaction_screen.dart';
import '../wallet/wallet_screen.dart';
import '../wallet/balance_transfer_screen.dart';
import '../transactions/history_screen.dart';
import '../transactions/transaction_receipt_screen.dart';
import '../loans/loans_screen.dart';
import '../subscriptions/subscriptions_screen.dart';
import '../savings/savings_goals_screen.dart';

import '../settings/budget_management_screen.dart';
import '../settings/settings_screen.dart';
import '../tools/split_bill_screen.dart';
import '../../providers/user_provider.dart';
import '../../providers/accounts_provider.dart';
import '../profile/app_profiles_screen.dart';
import '../profile/profile_share_screen.dart';
import '../../providers/profile_manager.dart';
import '../../providers/settings_provider.dart';
import '../../services/auto_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';

class ToolItem {
  final String id;
  final IconData icon;
  final String labelKey;
  final String defaultLabel;
  final Color color;
  final Widget screen;

  ToolItem({
    required this.id,
    required this.icon,
    required this.labelKey,
    required this.defaultLabel,
    required this.color,
    required this.screen,
  });
}

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  List<ToolItem> _tools = [];

  @override
  void initState() {
    super.initState();
    _initPermissionsAndData();
    _loadToolsOrder();
  }

  Future<void> _initPermissionsAndData() async {
    await _requestNotificationPermission();
  }

  void _loadToolsOrder() async {
    final prefs = await SharedPreferences.getInstance();
    final savedOrder = prefs.getStringList('tools_order');
    final allTools = [
      ToolItem(id: 'loans', icon: Icons.handshake_rounded, labelKey: 'loans', defaultLabel: 'Debits', color: const Color(0xFFD97706), screen: const LoansScreen()),
      ToolItem(id: 'savings', icon: Icons.savings_rounded, labelKey: 'savings', defaultLabel: 'Savings', color: const Color(0xFF059669), screen: const SavingsGoalsScreen()),
      ToolItem(id: 'subscriptions', icon: Icons.subscriptions_rounded, labelKey: 'subscriptions', defaultLabel: 'Subscriptions', color: const Color(0xFF6366F1), screen: const SubscriptionsScreen()),
      ToolItem(id: 'budgets', icon: Icons.pie_chart_rounded, labelKey: 'budgets', defaultLabel: 'Budgets', color: const Color(0xFF0284C7), screen: const BudgetManagementScreen()),
      ToolItem(id: 'split_bill', icon: Icons.groups_rounded, labelKey: 'split_bill', defaultLabel: 'Split Bill', color: const Color(0xFF2563EB), screen: const SplitBillScreen()),
      ToolItem(id: 'transfer', icon: Icons.swap_horiz_rounded, labelKey: 'transfer', defaultLabel: 'Transfer', color: const Color(0xFF0D9488), screen: const BalanceTransferScreen()),
    ];

    if (savedOrder != null && savedOrder.isNotEmpty) {
      allTools.sort((a, b) {
        int indexA = savedOrder.indexOf(a.id);
        int indexB = savedOrder.indexOf(b.id);
        if (indexA == -1) indexA = 999;
        if (indexB == -1) indexB = 999;
        return indexA.compareTo(indexB);
      });
    }

    if (mounted) {
      setState(() {
        _tools = allTools;
      });
    }
  }



  Future<void> _requestNotificationPermission() async {
    if (await Permission.notification.isDenied) {
      await Permission.notification.request();
    }
  }


  void _showCreateWalletDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: theme.scaffoldBackgroundColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.account_balance_wallet_rounded, color: AppTheme.primaryColor),
              ),
              const SizedBox(width: 12),
              const Expanded(child: Text('Create Wallet', style: TextStyle(fontWeight: FontWeight.bold))),
            ],
          ),
          content: const Text('You don\'t have any wallets set up for this profile. Would you like to create one now?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel', style: TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600])),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(builder: (context) => const WalletScreen()));
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Create Wallet'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final transactionsAsync = ref.watch(transactionsStreamProvider);
    final theme = Theme.of(context);
    final currency = ref.watch(currencyProvider);
    final currencySymbol = currency.symbol;
    final categories = ref.watch(categoriesProvider);

    // Watch filtered transactions from provider instead of local logic
    final filtered = ref.watch(filteredTransactionsProvider);

    final accounts = ref.watch(accountsProvider);
    final settingsBox = Hive.box('settings');
    final hasPrompted = settingsBox.get('has_prompted_wallet_create', defaultValue: false);

    if (accounts.isEmpty) {
      if (!hasPrompted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          settingsBox.put('has_prompted_wallet_create', true);
          if (mounted) {
            _showCreateWalletDialog();
          }
        });
      }
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        leadingWidth: 56,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16.0),
          child: Center(
            child: Consumer(
              builder: (context, ref, child) {
                final profileState = ref.watch(profileManagerProvider);
                final activeProfile = profileState.activeProfile;
                final iconData = activeProfile?.iconCodePoint != null
                    // ignore: non_const_argument_for_const_parameter
                    ? IconData(activeProfile!.iconCodePoint!, fontFamily: 'MaterialIcons')
                    : Icons.person_rounded;
                
                // final localPath = ref.watch(profileImageProvider);
                final userProfile = ref.watch(userProfileProvider);
                
                ImageProvider? getImage() {
                  if (activeProfile?.imagePath != null) {
                    final imagePath = activeProfile!.imagePath!;
                    if (imagePath.startsWith('http')) {
                      return NetworkImage(imagePath);
                    }
                    if (!kIsWeb) {
                      final file = File(imagePath);
                      if (file.existsSync()) {
                        return FileImage(file);
                      }
                    }
                  }
                  if (userProfile?['photoUrl'] != null) {
                    return NetworkImage(userProfile!['photoUrl']);
                  }
                  return null;
                }
                
                final image = getImage();
                
                return GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const AppProfilesScreen()),
                  ),
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: theme.colorScheme.surfaceContainer,
                    backgroundImage: image,
                    child: image == null
                        ? Icon(iconData, color: theme.colorScheme.onSurface, size: 24)
                        : null,
                  ),
                );
              },
            ),
          ),
        ),
        title: Text(
          'Hishabio',
          style: TextStyle(
            fontFamily: 'NatureBeauty',
            fontSize: 28,
            color: theme.colorScheme.primary,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            color: theme.colorScheme.onSurface,
            onPressed: () {
               Navigator.push(context, MaterialPageRoute(builder: (context) => const SettingsScreen()));
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: transactionsAsync.when(
              data: (allTransactions) {
                double income = 0;
                double expense = 0;
                final displayTxs = filtered.isNotEmpty ? filtered : allTransactions;
                for (var t in displayTxs) {
                  if (t.isTransfer) continue;
                  if (t.type == TransactionType.income) {
                    income += t.amount;
                  } else {
                    expense += t.amount;
                  }
                }

                final accountsAsync = ref.watch(accountsStreamProvider);
                final totalBalance = accountsAsync.maybeWhen(
                  data: (accounts) => accounts.fold<double>(0, (sum, acc) => sum + acc.balance),
                  orElse: () => income - expense,
                );

                final activeProfile = ref.watch(profileManagerProvider).activeProfile;
                final isSharedSyncing = ref.watch(sharedSyncInProgressProvider);

                Widget scrollContent = SingleChildScrollView(
                  physics: activeProfile?.isShared == true
                      ? const AlwaysScrollableScrollPhysics()
                      : const ClampingScrollPhysics(),
                  child: Column(
                    children: [
                      const SizedBox(height: 16),
                      if (activeProfile != null && activeProfile.isShared) ...[
                        _buildSharedProfileBanner(activeProfile, isSharedSyncing, theme),
                        const SizedBox(height: 12),
                      ],
                      _buildBalanceCard(
                        totalBalance,
                        income,
                        expense,
                        activeProfile?.name ?? 'User',
                        theme,
                        currencySymbol,
                      ),
                      const SizedBox(height: 16),
                      _buildMainActionButtons(context),
                      const SizedBox(height: 24),
                      _buildToolsGrid(context, theme),
                      const SizedBox(height: 24),
                      _buildMyWallets(context, theme, currencySymbol),
                      const SizedBox(height: 24),
                      _buildRecentTransactions(context, allTransactions, theme, currencySymbol, categories),
                      const SizedBox(height: 120),
                    ],
                  ),
                );

                if (activeProfile != null && activeProfile.isShared) {
                  return RefreshIndicator(
                    color: const Color(0xFF0A3D62),
                    onRefresh: () async {
                      await ref.read(autoSyncProvider).syncActiveSharedProfile(pushLocalChanges: true);
                    },
                    child: scrollContent,
                  );
                }
                return scrollContent;
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, s) => Center(child: Text('Error: $e')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBalanceCard(double balance, double income, double expense, String profileName, ThemeData theme, String currencySymbol) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.shadow.withValues(alpha: 0.1),
            blurRadius: 16,
            offset: const Offset(0, 8),
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'TOTAL BALANCE',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
              fontFamily: 'Inter',
            ),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '$currencySymbol${NumberFormat('#,##0.00').format(balance)}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 40,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.8,
                fontFamily: 'Inter',
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.arrow_downward_rounded, color: Color(0xFF4ADE80), size: 16),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('INCOME', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)),
                          Text(
                            '+$currencySymbol${NumberFormat('#,##0').format(income)}',
                            style: const TextStyle(color: Color(0xFF4ADE80), fontSize: 15, fontWeight: FontWeight.w700, fontFamily: 'Inter'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.arrow_upward_rounded, color: Color(0xFFFF7B7B), size: 16),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('EXPENSE', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)),
                          Text(
                            '-$currencySymbol${NumberFormat('#,##0').format(expense)}',
                            style: const TextStyle(color: Color(0xFFFF7B7B), fontSize: 15, fontWeight: FontWeight.w700, fontFamily: 'Inter'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSharedProfileBanner(ProfileInfo profile, bool isSyncing, ThemeData theme) {
    final isViewer = profile.isReadOnlyViewer;
    final badgeColor = isViewer ? const Color(0xFFD97706) : const Color(0xFF059669);
    final statusText = isViewer
        ? 'View-Only Shared Profile • By ${profile.ownerName ?? 'Owner'}'
        : profile.isSharedOwner
            ? 'Family Share Active • Owner'
            : 'Shared Family Profile • Editor';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: GestureDetector(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => ProfileShareScreen(profileId: profile.id)),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: theme.cardTheme.color,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
          ),
          child: Row(
            children: [
              Icon(
                isViewer ? Icons.visibility_outlined : Icons.groups_rounded,
                size: 18,
                color: badgeColor,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isSyncing)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0A3D62)),
                )
              else
                Icon(Icons.chevron_right_rounded, size: 18, color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMainActionButtons(BuildContext context) {
    void guardViewerOrRun(VoidCallback action) {
      final active = ref.read(profileManagerProvider).activeProfile;
      if (active != null && active.isReadOnlyViewer) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('View-Only access: Ask the profile owner for Editor role to add entries.'),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
        return;
      }
      action();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
            child: _buildActionButton(
              context,
              icon: Icons.arrow_downward_rounded,
              label: 'Income',
              color: const Color(0xFF10B981),
              onTap: () => guardViewerOrRun(() {
                final accounts = ref.read(accountsProvider);
                if (accounts.isEmpty) {
                  _showCreateWalletDialog();
                } else {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (context) => const AddTransactionScreen(),
                    settings: const RouteSettings(arguments: 'Income'),
                  ));
                }
              }),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: _buildActionButton(
              context,
              icon: Icons.arrow_upward_rounded,
              label: 'Expense',
              color: const Color(0xFFF43F5E),
              onTap: () => guardViewerOrRun(() {
                final accounts = ref.read(accountsProvider);
                if (accounts.isEmpty) {
                  _showCreateWalletDialog();
                } else {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (context) => const AddTransactionScreen(),
                    settings: const RouteSettings(arguments: 'Expense'),
                  ));
                }
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(BuildContext context, {required IconData icon, required String label, required Color color, required VoidCallback onTap}) {
    return ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: color.withValues(alpha: 0.1),
        foregroundColor: color,
        elevation: 0,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildToolsGrid(BuildContext context, ThemeData theme) {
    if (_tools.isEmpty) return const SizedBox.shrink();
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text('More Features', style: TextStyle(fontFamily: 'Inter', fontSize: 18, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface)),
        ),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 16,
            crossAxisSpacing: 12,
            childAspectRatio: 0.85,
          ),
          itemCount: _tools.length,
          itemBuilder: (context, index) {
            final tool = _tools[index];
            return GestureDetector(
              onTap: () {
                Navigator.push(context, MaterialPageRoute(builder: (context) => tool.screen));
              },
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(tool.icon, color: tool.color, size: 26),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tool.defaultLabel,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, fontFamily: 'Inter', color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Color _getAccountColor(Account account) {
    final name = account.name.toLowerCase();
    final type = account.type.toUpperCase();
    if (name.contains('nagad') || name.contains('nogod') || type.contains('NAGAD')) {
      return const Color(0xFFF7941D);
    } else if (name.contains('rocket') || type.contains('ROCKET')) {
      return const Color(0xFF8C3494);
    } else if (name.contains('upay') || type.contains('UPAY')) {
      return const Color(0xFF005696);
    } else if (name.contains('bkash') || type.contains('BKASH')) {
      return const Color(0xFFE2136E);
    } else if (name.contains('bank') || type.contains('BANK')) {
      return const Color(0xFF2563EB);
    } else if (name.contains('card') || type.contains('CARD')) {
      return const Color(0xFF7C3AED);
    } else if (name.contains('cash') || type.contains('CASH')) {
      return const Color(0xFF059669);
    }
    try {
      final cleanHex = account.color.replaceAll('#', '');
      if (cleanHex.length == 6) {
        return Color(int.parse('0xFF$cleanHex'));
      }
    } catch (_) {}
    return const Color(0xFF0284C7);
  }

  IconData _getAccountIcon(Account account) {
    final name = account.name.toLowerCase();
    final type = account.type.toUpperCase();
    if (name.contains('bkash') || name.contains('nagad') || name.contains('nogod') || name.contains('rocket') || type.contains('MFS')) {
      return Icons.phone_android_rounded;
    } else if (name.contains('bank') || type.contains('BANK')) {
      return Icons.account_balance_rounded;
    } else if (name.contains('card') || type.contains('CARD')) {
      return Icons.credit_card_rounded;
    } else if (name.contains('cash') || type.contains('CASH')) {
      return Icons.payments_rounded;
    }
    return Icons.account_balance_wallet_rounded;
  }

  Widget _buildMyWallets(BuildContext context, ThemeData theme, String currencySymbol) {
    final accountsAsync = ref.watch(accountsStreamProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('My Wallets', style: TextStyle(fontFamily: 'Inter', fontSize: 18, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface)),
              GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const WalletScreen())),
                child: Text('See All', style: TextStyle(color: theme.colorScheme.secondary, fontWeight: FontWeight.bold, fontSize: 14)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 130,
          child: accountsAsync.when(
            data: (accounts) {
              if (accounts.isEmpty) return const Center(child: Text('No wallets found.'));
              return ListView.builder(
                scrollDirection: Axis.horizontal,
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: accounts.length,
                itemBuilder: (context, index) {
                  final account = accounts[index];
                  final walletColor = _getAccountColor(account);
                  final walletIcon = _getAccountIcon(account);

                  return Container(
                    width: 200,
                    margin: const EdgeInsets.only(right: 16),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: theme.cardTheme.color,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
                      boxShadow: [
                        BoxShadow(color: theme.colorScheme.shadow.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4))
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainer,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(walletIcon, color: walletColor, size: 17),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(account.name, style: TextStyle(fontWeight: FontWeight.bold, overflow: TextOverflow.ellipsis, color: theme.colorScheme.onSurface))),
                          ],
                        ),
                        const Spacer(),
                        Text('Balance', style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant)),
                        const SizedBox(height: 4),
                        Text(
                          '$currencySymbol${NumberFormat('#,##0.00').format(account.balance)}',
                          style: TextStyle(fontSize: 18, color: theme.colorScheme.onSurface, fontWeight: FontWeight.bold, fontFamily: 'Inter'),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => const Center(child: Text('Error loading wallets')),
          ),
        ),
      ],
    );
  }

  Widget _buildRecentTransactions(
    BuildContext context,
    List<Transaction> transactions,
    ThemeData theme,
    String currencySymbol,
    List<CategoryModel> categories,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Recent Transactions', style: TextStyle(fontFamily: 'Inter', fontSize: 18, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface)),
              GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const HistoryScreen())),
                child: Text('History', style: TextStyle(color: theme.colorScheme.secondary, fontWeight: FontWeight.bold, fontSize: 14)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (transactions.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text('No recent transactions.'),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: transactions.length > 4 ? 4 : transactions.length,
            separatorBuilder: (context, index) => const SizedBox(height: 16),
            itemBuilder: (context, index) {
              final t = transactions[index];
              final isIncome = t.type == TransactionType.income;
              final sign = isIncome ? '+' : '-';
              final amountColor = isIncome ? theme.colorScheme.secondary : theme.colorScheme.primary;

              IconData iconData = Icons.receipt_long;
              Color iconColor = theme.colorScheme.primary;
              Color bgColor = theme.colorScheme.primary.withValues(alpha: 0.1);

              if (t.isTransfer) {
                iconData = Icons.swap_horiz_rounded;
                iconColor = const Color(0xFF6366F1);
                bgColor = const Color(0xFF6366F1).withValues(alpha: 0.1);
              } else {
                final categoryModel = categories.where((c) => c.id == t.category || c.name.toLowerCase() == t.category.toLowerCase()).firstOrNull;

                if (categoryModel != null) {
                  // ignore: non_const_argument_for_const_parameter
                  iconData = IconData(categoryModel.iconCodePoint, fontFamily: 'MaterialIcons');
                  iconColor = Color(categoryModel.colorValue);
                  bgColor = iconColor.withValues(alpha: 0.1);
                } else {
                  final cat = t.category.toLowerCase();
                  if (cat.contains('food') || cat.contains('eat') || cat.contains('restaurant')) {
                    iconData = Icons.restaurant;
                    iconColor = Colors.orange[600]!;
                    bgColor = Colors.orange[100]!;
                  } else if (cat.contains('transport') || cat.contains('bus') || cat.contains('bike') || cat.contains('uber')) {
                    iconData = Icons.commute;
                    iconColor = Colors.grey[600]!;
                    bgColor = Colors.grey[100]!;
                  } else if (cat.contains('shop') || cat.contains('buy') || cat.contains('apple')) {
                    iconData = Icons.shopping_bag;
                    iconColor = Colors.blue[600]!;
                    bgColor = Colors.blue[100]!;
                  } else if (cat.contains('sub') || cat.contains('movie') || cat.contains('netflix')) {
                    iconData = Icons.movie;
                    iconColor = Colors.purple[600]!;
                    bgColor = Colors.purple[100]!;
                  } else if (isIncome) {
                    iconData = Icons.payments;
                    iconColor = theme.colorScheme.secondary;
                    bgColor = theme.colorScheme.secondaryContainer;
                  }
                }
              }

              if (theme.brightness == Brightness.dark) {
                bgColor = iconColor.withValues(alpha: 0.2);
              }

              
              return GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => TransactionReceiptScreen(
                        transaction: t,
                        currencySymbol: currencySymbol,
                      ),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.cardTheme.color,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(color: theme.colorScheme.shadow.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4))
                    ],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(color: bgColor, shape: BoxShape.circle),
                        child: Icon(iconData, color: iconColor),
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
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: theme.colorScheme.onSurface),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              DateFormat('MMM dd, yyyy').format(t.date),
                              style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '$sign$currencySymbol${NumberFormat('#,##0.00').format(t.amount)}',
                        style: TextStyle(
                          color: amountColor,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'Inter',
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
