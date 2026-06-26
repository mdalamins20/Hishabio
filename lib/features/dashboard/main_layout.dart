import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dashboard_screen.dart';
import '../transactions/history_screen.dart';
import '../statistics/statistics_screen.dart';
import '../profile/app_profiles_screen.dart';

import '../../providers/categories_provider.dart';
import 'package:curved_navigation_bar/curved_navigation_bar.dart';

class MainLayout extends ConsumerStatefulWidget {
  const MainLayout({super.key});

  @override
  ConsumerState<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends ConsumerState<MainLayout> {
  int _currentIndex = 0;

  final List<Widget> _screens = const [
    DashboardScreen(),
    HistoryScreen(),
    StatisticsScreen(),
    AppProfilesScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(categoriesProvider.notifier).preseedDefaults();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),

      bottomNavigationBar: CurvedNavigationBar(
        index: _currentIndex,
        height: 60.0,
        items: <Widget>[
          Icon(Icons.home_rounded, size: 30, color: _currentIndex == 0 ? (isDark ? Colors.white : const Color(0xFF00714D)) : (isDark ? const Color(0xFFC2C7CF) : const Color(0xFF42474E))),
          Icon(Icons.history_rounded, size: 30, color: _currentIndex == 1 ? (isDark ? Colors.white : const Color(0xFF00714D)) : (isDark ? const Color(0xFFC2C7CF) : const Color(0xFF42474E))),
          Icon(Icons.leaderboard_rounded, size: 30, color: _currentIndex == 2 ? (isDark ? Colors.white : const Color(0xFF00714D)) : (isDark ? const Color(0xFFC2C7CF) : const Color(0xFF42474E))),
          Icon(Icons.person_rounded, size: 30, color: _currentIndex == 3 ? (isDark ? Colors.white : const Color(0xFF00714D)) : (isDark ? const Color(0xFFC2C7CF) : const Color(0xFF42474E))),
        ],
        color: isDark ? const Color(0xFF213145) : const Color(0xFFE5EEFF),
        buttonBackgroundColor: isDark ? const Color(0xFF006C49) : const Color(0xFF6CF8BB),
        backgroundColor: Colors.transparent,
        animationCurve: Curves.easeInOut,
        animationDuration: const Duration(milliseconds: 300),
        onTap: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        letIndexChange: (index) => true,
      ),
    );
  }
}
