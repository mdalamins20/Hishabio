import os
import re

files_info = [
    ('lib/features/transactions/history_screen.dart', 'TRANSACTIONS HISTORY'),
    ('lib/features/wallet/wallet_screen.dart', 'ADD NEW ACCOUNT'),
    ('lib/features/savings/savings_goals_screen.dart', 'SAVINGS GOALS'),
    ('lib/features/settings/budget_management_screen.dart', 'BUDGET MANAGEMENT'),
    ('lib/features/loans/loans_screen.dart', 'LOANS'),
    ('lib/features/statistics/statistics_screen.dart', 'STATISTICS'),
    ('lib/features/profile/app_profiles_screen.dart', 'PROFILES'),
    ('lib/features/subscriptions/subscriptions_screen.dart', 'SUBSCRIPTIONS'),
    ('lib/features/tools/split_bill_screen.dart', 'SPLIT BILL'),
    ('lib/features/settings/settings_screen.dart', 'SETTINGS'),
    ('lib/features/settings/category_management_screen.dart', 'MANAGE CATEGORIES'),
    ('lib/features/loans/add_loan_screen.dart', 'ADD LOAN'),
    ('lib/features/settings/export_data_screen.dart', 'EXPORT DATA'),
    ('lib/features/settings/privacy_policy_screen.dart', 'PRIVACY POLICY'),
    ('lib/features/settings/help_center_screen.dart', 'HELP CENTER'),
]

template = """centerTitle: true,
        title: Text('{title}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26)),"""

for f_path, title in files_info:
    if not os.path.exists(f_path):
        continue
    with open(f_path, 'r') as f:
        content = f.read()

    # Special handling for files where title is in a Padding>Row structure
    # For savings, budget, loans, statistics, etc.
    content = re.sub(
        r'titleSpacing:\s*0,\s*title:\s*Padding\(\s*padding:.*?\),\s*\),\s*\),',
        template.format(title=title),
        content,
        flags=re.DOTALL
    )
    
    # For normal titles
    content = re.sub(
        r"title:\s*Text\('[^']*',\s*style:\s*TextStyle\([^)]*\)\),",
        template.format(title=title),
        content
    )
    content = re.sub(
        r'title:\s*Text\(\s*context\.tr\([^)]*\),\s*style:\s*TextStyle\([^)]*\)\),',
        template.format(title=title),
        content
    )
    content = re.sub(
        r"title:\s*Text\([^,]+,\s*style:\s*const\s*TextStyle\([^)]*\)\),",
        template.format(title=title),
        content
    )

    with open(f_path, 'w') as f:
        f.write(content)
    print(f"Updated {f_path}")

