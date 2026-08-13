import os
import re

files_info = [
    ('lib/features/savings/savings_goals_screen.dart', 'SAVINGS GOALS'),
    ('lib/features/settings/budget_management_screen.dart', 'BUDGET MANAGEMENT'),
    ('lib/features/loans/loans_screen.dart', 'LOANS'),
    ('lib/features/statistics/statistics_screen.dart', 'STATISTICS'),
]

template = """centerTitle: true,
        title: Text('{title}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26)),"""

for f_path, title in files_info:
    if not os.path.exists(f_path):
        continue
    with open(f_path, 'r') as f:
        content = f.read()

    # Find the title: Padding( ... )
    # Since these are dart files, I'll carefully regex the Padding part only
    content = re.sub(
        r'titleSpacing:\s*0,\s*title:\s*Padding\(\s*padding:\s*const\s*EdgeInsets\.only\(left:\s*16\.0\),\s*child:\s*Row\(\s*children:\s*\[\s*Consumer\(\s*builder:\s*\(context,\s*ref,\s*child\)\s*\{\s*final\s*profileState.*?return.*?;\s*\},\s*\),\s*const\s*SizedBox\(width:\s*12\),\s*Text\([^)]+\),\s*\],\s*\),\s*\),',
        template.format(title=title),
        content,
        flags=re.DOTALL
    )
    
    # For statistics_screen.dart which doesn't have titleSpacing: 0,
    content = re.sub(
        r'titleSpacing:\s*0,\s*title:\s*Padding\(\s*padding:\s*const\s*EdgeInsets\.only\(left:\s*16\.0\),\s*child:\s*Row\(\s*children:\s*\[\s*Consumer\(\s*builder:\s*\(context,\s*ref,\s*child\)\s*\{\s*final\s*profileState.*?return.*?;\s*\},\s*\),\s*const\s*SizedBox\(width:\s*12\),\s*Text\([^)]+\),\s*\],\s*\),\s*\),',
        template.format(title=title),
        content,
        flags=re.DOTALL
    )

    with open(f_path, 'w') as f:
        f.write(content)
    print(f"Updated {f_path}")

