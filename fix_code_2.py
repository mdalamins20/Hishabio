import os
import re

def main():
    # Fix category management screen
    path = r'lib\features\settings\category_management_screen.dart'
    if os.path.exists(path):
        with open(path, 'r', encoding='utf-8') as f:
            content = f.read()
        content = content.replace('color.value.toRadixString(16)', 'color.toARGB32().toRadixString(16)')
        with open(path, 'w', encoding='utf-8') as f:
            f.write(content)
            
    # Fix settings screen
    path = r'lib\features\settings\settings_screen.dart'
    if os.path.exists(path):
        with open(path, 'r', encoding='utf-8') as f:
            content = f.read()
        content = content.replace('activeColor:', 'activeTrackColor:')
        with open(path, 'w', encoding='utf-8') as f:
            f.write(content)
            
    # Fix statistics screen
    path = r'lib\features\statistics\statistics_screen.dart'
    if os.path.exists(path):
        with open(path, 'r', encoding='utf-8') as f:
            content = f.read()
        content = content.replace('Table.fromTextArray', 'TableHelper.fromTextArray')
        with open(path, 'w', encoding='utf-8') as f:
            f.write(content)
            
    # Fix calculator screen
    path = r'lib\features\tools\calculator_screen.dart'
    if os.path.exists(path):
        with open(path, 'r', encoding='utf-8') as f:
            content = f.read()
        content = content.replace('Parser()', 'GrammarParser()')
        content = content.replace('bool _showHistory = false;', '')
        content = content.replace('.evaluate(EvaluationType.REAL,', '.evaluate(EvaluationType.REAL,') # Wait, RealEvaluator?
        content = content.replace('.evaluate(EvaluationType.REAL, contextModel)', '?.evaluate(EvaluationType.REAL, contextModel) /* Wait, need to check evaluator */')
        with open(path, 'w', encoding='utf-8') as f:
            f.write(content)

    # Replace constant names
    replacements = {
        'TRANSACTIONS_BOX': 'transactionsBox',
        'COIN_BOX': 'coinBox',
        'COIN_KEY': 'coinKey',
        'LOANS_BOX': 'loansBox',
        'NOTIFICATIONS_BOX': 'notificationsBox',
        'SPLIT_BILL_BOX': 'splitBillBox',
        'MEMBERS_KEY': 'membersKey',
        'EXPENSES_KEY': 'expensesKey',
        'ACCOUNTS_BOX': 'accountsBox',
        'PROFILE_BOX': 'profileBox',
        'PROFILE_KEY': 'profileKey',
        'LAST_NOTIFIED_PLACE': 'lastNotifiedPlace',
    }
    
    directory = 'lib'
    for root, _, files in os.walk(directory):
        for file in files:
            if file.endswith('.dart'):
                filepath = os.path.join(root, file)
                with open(filepath, 'r', encoding='utf-8') as f:
                    content = f.read()
                
                new_content = content
                for old, new in replacements.items():
                    # only replace as exact word
                    new_content = re.sub(r'\b' + old + r'\b', new, new_content)
                
                if new_content != content:
                    with open(filepath, 'w', encoding='utf-8') as f:
                        f.write(new_content)
                        print(f"Updated constants in {filepath}")

if __name__ == '__main__':
    main()
