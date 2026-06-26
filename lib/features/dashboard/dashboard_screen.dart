import 'dart:io';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hive/hive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/transactions_provider.dart';
import '../../providers/categories_provider.dart';
import '../../models/transaction.dart';
import '../transactions/add_transaction_screen.dart';
import '../wallet/wallet_screen.dart';
import '../transactions/history_screen.dart';
import '../loans/loans_screen.dart';
import '../subscriptions/subscriptions_screen.dart';
import '../savings/savings_goals_screen.dart';
import '../notebook/notebook_screen.dart';
import '../tools/calculator_screen.dart';
import '../settings/budget_management_screen.dart';
import '../tools/split_bill_screen.dart';
import '../../providers/user_provider.dart';
import '../../providers/accounts_provider.dart';
import '../profile/app_profiles_screen.dart';
import '../../providers/profile_manager.dart';
import '../../providers/settings_provider.dart';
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
    await _checkLocationPermission();
  }

  void _loadToolsOrder() async {
    final prefs = await SharedPreferences.getInstance();
    final savedOrder = prefs.getStringList('tools_order');
    
    final allTools = [

      ToolItem(id: 'loans', icon: Icons.handshake_rounded, labelKey: 'loans', defaultLabel: 'Loans', color: AppTheme.primaryColor, screen: const LoansScreen()),
      ToolItem(id: 'savings', icon: Icons.savings_rounded, labelKey: 'savings', defaultLabel: 'Savings', color: AppTheme.primaryColor, screen: const SavingsGoalsScreen()),
      ToolItem(id: 'subscriptions', icon: Icons.subscriptions_rounded, labelKey: 'subscriptions', defaultLabel: 'Subscriptions', color: AppTheme.primaryColor, screen: const SubscriptionsScreen()),

      ToolItem(id: 'notebook', icon: Icons.edit_note_rounded, labelKey: 'notebook', defaultLabel: 'Notebook', color: AppTheme.primaryColor, screen: const NotebookScreen()),
      ToolItem(id: 'calculator', icon: Icons.calculate_rounded, labelKey: 'calculator', defaultLabel: 'Calculator', color: AppTheme.primaryColor, screen: const CalculatorScreen()),
      ToolItem(id: 'budgets', icon: Icons.pie_chart_rounded, labelKey: 'budgets', defaultLabel: 'Budgets', color: AppTheme.primaryColor, screen: const BudgetManagementScreen()),
      ToolItem(id: 'split_bill', icon: Icons.groups_rounded, labelKey: 'split_bill', defaultLabel: 'Split Bill', color: AppTheme.primaryColor, screen: const SplitBillScreen()),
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
  Future<void> _checkLocationPermission() async {
    bool serviceEnabled;
    LocationPermission permission;

    try {
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) return;
      }
      
      if (permission == LocationPermission.deniedForever) return;

      if (permission == LocationPermission.always || permission == LocationPermission.whileInUse) {
        // No need to request again if already granted
      }
      
      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 5),
        ),
      );
      final settingsBox = Hive.box('settings');
      await settingsBox.put('last_lat', position.latitude);
      await settingsBox.put('last_lng', position.longitude);
    } catch (e) {
      debugPrint('Location permission/service error: $e');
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
    final isDark = theme.brightness == Brightness.dark;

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
                    return FileImage(File(activeProfile!.imagePath!));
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
                    backgroundColor: isDark ? AppTheme.darkTheme.cardTheme.color : AppTheme.primaryContainer,
                    backgroundImage: image,
                    child: image == null
                        ? Icon(iconData, color: isDark ? Colors.white : AppTheme.onPrimaryContainer, size: 24)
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
            color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            color: isDark ? AppTheme.onPrimary : AppTheme.primaryColor,
            onPressed: () {
               // Notifications logic
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: transactionsAsync.when(
              data: (_) {
                double income = 0;
                double expense = 0;
                for (var t in filtered) {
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

                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: Column(
                    children: [
                      const SizedBox(height: 16),
                      Builder(
                        builder: (context) {
                          final activeProfileName = ref.watch(profileManagerProvider).activeProfile?.name ?? 'User';
                          return _buildBalanceCard(totalBalance, income, expense, activeProfileName, isDark);
                        }
                      ),
                      const SizedBox(height: 16),
                      _buildMainActionButtons(context),
                      const SizedBox(height: 24),
                      _buildToolsGrid(context, isDark),
                      const SizedBox(height: 24),
                      _buildMyWallets(context, isDark),
                      const SizedBox(height: 24),
                      _buildRecentTransactions(context, filtered, isDark),
                      const SizedBox(height: 120),
                    ],
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, s) => Center(child: Text('Error: $e')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBalanceCard(double balance, double income, double expense, String profileName, bool isDark) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppTheme.primaryContainer, 
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x330A3D62), // primaryContainer shadow
            blurRadius: 16, 
            offset: Offset(0, 8)
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TOTAL BALANCE',
            style: TextStyle(
              color: AppTheme.onPrimaryContainer,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
              fontFamily: 'Inter'
            ),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${ref.watch(currencyProvider).symbol}${NumberFormat('#,##0.00').format(balance)}',
              style: const TextStyle(
                color: Colors.white, 
                fontSize: 40, 
                fontWeight: FontWeight.w700, 
                letterSpacing: -0.8,
                fontFamily: 'Inter'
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
                        color: AppTheme.secondaryColor.withValues(alpha: 0.2), 
                        shape: BoxShape.circle
                      ),
                      child: const Icon(Icons.arrow_downward_rounded, color: AppTheme.secondaryColor, size: 16),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('INCOME', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)),
                          Text(
                            '+${ref.watch(currencyProvider).symbol}${NumberFormat('#,##0').format(income)}', 
                            style: const TextStyle(color: AppTheme.secondaryContainer, fontSize: 14, fontWeight: FontWeight.w600, fontFamily: 'Inter'),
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
                        color: AppTheme.error.withValues(alpha: 0.2), 
                        shape: BoxShape.circle
                      ),
                      child: const Icon(Icons.arrow_upward_rounded, color: AppTheme.error, size: 16),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('EXPENSE', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)),
                          Text(
                            '-${ref.watch(currencyProvider).symbol}${NumberFormat('#,##0').format(expense)}', 
                            style: const TextStyle(color: AppTheme.errorContainer, fontSize: 14, fontWeight: FontWeight.w600, fontFamily: 'Inter'),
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

  Widget _buildMainActionButtons(BuildContext context) {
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
              onTap: () {
                final accounts = ref.read(accountsProvider);
                if (accounts.isEmpty) {
                  _showCreateWalletDialog();
                } else {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (context) => const AddTransactionScreen(),
                    settings: const RouteSettings(arguments: 'Income'),
                  ));
                }
              },
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: _buildActionButton(
              context,
              icon: Icons.arrow_upward_rounded,
              label: 'Expense',
              color: const Color(0xFFF43F5E),
              onTap: () {
                final accounts = ref.read(accountsProvider);
                if (accounts.isEmpty) {
                  _showCreateWalletDialog();
                } else {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (context) => const AddTransactionScreen(),
                    settings: const RouteSettings(arguments: 'Expense'),
                  ));
                }
              },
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

  Widget _buildToolsGrid(BuildContext context, bool isDark) {
    if (_tools.isEmpty) return const SizedBox.shrink();
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text('More Features', style: TextStyle(fontFamily: 'Inter', fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? Colors.white : const Color(0xFF0F172A))),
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
                      color: isDark ? const Color(0xFF334155) : AppTheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(tool.icon, color: isDark ? Colors.white : AppTheme.primaryColor, size: 24),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tool.defaultLabel,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, fontFamily: 'Inter', color: isDark ? Colors.white : AppTheme.onSurfaceVariant),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildMyWallets(BuildContext context, bool isDark) {
    final accountsAsync = ref.watch(accountsStreamProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('My Wallets', style: TextStyle(fontFamily: 'Inter', fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? Colors.white : const Color(0xFF0F172A))),
              GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const WalletScreen())),
                child: Text('See All', style: TextStyle(color: AppTheme.secondaryColor, fontWeight: FontWeight.bold, fontSize: 14)),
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
                  return Container(
                    width: 200,
                    margin: const EdgeInsets.only(right: 16),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.2)),
                      boxShadow: [
                        BoxShadow(color: const Color(0x0D0A3D62), blurRadius: 12, offset: const Offset(0, 4))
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
                              decoration: BoxDecoration(color: (isDark ? Colors.white : AppTheme.primaryColor).withValues(alpha: 0.1), shape: BoxShape.circle),
                              child: Icon(Icons.account_balance_wallet, color: isDark ? Colors.white : AppTheme.primaryColor, size: 16),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(account.name, style: const TextStyle(fontWeight: FontWeight.bold, overflow: TextOverflow.ellipsis))),
                          ],
                        ),
                        const Spacer(),
                        const Text('Balance', style: TextStyle(fontSize: 12, color: AppTheme.onSurfaceVariant)),
                        const SizedBox(height: 4),
                        Text(
                          '${ref.watch(currencyProvider).symbol}${NumberFormat('#,##0.00').format(account.balance)}',
                          style: TextStyle(fontSize: 18, color: isDark ? Colors.white : AppTheme.primaryColor, fontWeight: FontWeight.bold, fontFamily: 'Inter'),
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

  Widget _buildRecentTransactions(BuildContext context, List<Transaction> transactions, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Recent Transactions', style: TextStyle(fontFamily: 'Inter', fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? Colors.white : const Color(0xFF0F172A))),
              GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const HistoryScreen())),
                child: Text('History', style: TextStyle(color: AppTheme.secondaryColor, fontWeight: FontWeight.bold, fontSize: 14)),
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
              final amountColor = isIncome ? AppTheme.secondaryColor : (isDark ? Colors.white : AppTheme.primaryColor);

              IconData iconData = Icons.receipt_long;
              Color iconColor = AppTheme.primaryColor;
              Color bgColor = AppTheme.primaryColor.withValues(alpha: 0.1);

              final categories = ref.watch(categoriesProvider);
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
                  iconColor = AppTheme.secondaryColor;
                  bgColor = AppTheme.secondaryContainer;
                }
              }

              if (isDark) {
                bgColor = iconColor.withValues(alpha: 0.2);
              }

              
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.darkTheme.cardTheme.color : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(color: const Color(0x0D0A3D62), blurRadius: 12, offset: const Offset(0, 4))
                  ],
                ),
                child: Row(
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
                          Text(t.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          Text(
                            DateFormat('MMM dd, yyyy').format(t.date),
                            style: const TextStyle(fontSize: 12, color: AppTheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '$sign${ref.watch(currencyProvider).symbol}${NumberFormat('#,##0.00').format(t.amount)}',
                      style: TextStyle(
                        color: amountColor,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Inter',
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
