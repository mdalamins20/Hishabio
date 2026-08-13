import os
import re

files_info = [
    ('lib/features/transactions/history_screen.dart', 'TRANSACTIONS'),
    ('lib/features/wallet/wallet_screen.dart', 'WALLET'),
    ('lib/features/savings/savings_goals_screen.dart', 'SAVINGS GOALS'),
    ('lib/features/settings/budget_management_screen.dart', 'BUDGET MANAGEMENT'),
    ('lib/features/loans/loans_screen.dart', 'LOANS'),
    ('lib/features/statistics/statistics_screen.dart', 'STATISTICS'),
    ('lib/features/profile/app_profiles_screen.dart', 'PROFILES'),
    ('lib/features/subscriptions/subscriptions_screen.dart', 'SUBSCRIPTIONS'),
    ('lib/features/tools/split_bill_screen.dart', 'SPLIT BILL'),
    ('lib/features/settings/settings_screen.dart', 'SETTINGS'),
    ('lib/features/settings/category_management_screen.dart', 'CATEGORIES'),
    ('lib/features/loans/add_loan_screen.dart', 'ADD LOAN'),
    ('lib/features/transactions/add_transaction_screen.dart', 'ADD TRANSACTION'),
]

replacement_template = """centerTitle: true,
        title: Text(
          '{title}',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
            color: isDark ? Colors.white.withOpacity(0.5) : Colors.black26,
          ),
        ),"""

for f_path, title in files_info:
    if not os.path.exists(f_path):
        continue
        
    with open(f_path, 'r') as file:
        content = file.read()
    
    # We want to find the first occurrence of `title:` inside the `AppBar` or `SliverAppBar`
    # and replace it. Since `add_transaction_screen.dart` has dynamic title, we might have to be careful.
    # Let's use a regex that matches `title: Text(...,)` or `title: Padding(...)` up to the matching closing bracket?
    # It's better to just write a smart script or do it via AST.
    pass
