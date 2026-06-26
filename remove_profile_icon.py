import os
import re

files = [
    'lib/features/transactions/history_screen.dart',
    'lib/features/wallet/wallet_screen.dart',
    'lib/features/transactions/add_transaction_screen.dart',
    'lib/features/savings/savings_goals_screen.dart',
    'lib/features/settings/budget_management_screen.dart',
    'lib/features/loans/loans_screen.dart',
    'lib/features/loans/add_loan_screen.dart'
]

for f in files:
    with open(f, 'r') as file:
        lines = file.readlines()
    
    start_idx = -1
    end_idx = -1
    
    for i, line in enumerate(lines):
        if 'final profileState = ref.watch(profileManagerProvider);' in line and start_idx == -1:
            # backtrack to find Consumer(
            for j in range(i, -1, -1):
                if 'Consumer(' in lines[j]:
                    start_idx = j
                    break
        
        if start_idx != -1 and 'const SizedBox(width: 12),' in line and i > start_idx:
            end_idx = i
            break
            
    if start_idx != -1 and end_idx != -1:
        del lines[start_idx:end_idx+1]
        with open(f, 'w') as file:
            file.writelines(lines)
        print(f"Removed from {f}")
    else:
        print(f"Could not find exact block in {f}")

