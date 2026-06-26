import re

path = 'lib/features/settings/settings_screen.dart'
with open(path, 'r', encoding='utf-8') as f:
    content = f.read()

# Fix the mess at the end if any
content = re.sub(r'Container\(.*?padding: const EdgeInsets.all\(16\),.*?_showResetDialog\(context, ref\).*?}\n}\n', '}\n}\n', content, flags=re.DOTALL)

# Add _showResetDialog method
reset_method = """
  void _showResetDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset All Data?'),
        content: const Text('This will delete all your local transactions and settings. This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              import 'package:hive_flutter/hive_flutter.dart';
              await Hive.box('transactions').clear();
              await Hive.box('accounts').clear();
              await Hive.box('settings').clear();
              if (context.mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('All data cleared.')));
              }
            },
            child: const Text('Reset', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
"""

if '_showResetDialog' not in content:
    content = content.replace('  Widget _buildSectionHeader(String title, ThemeData theme) {', reset_method + '\n  Widget _buildSectionHeader(String title, ThemeData theme) {')

with open(path, 'w', encoding='utf-8') as f:
    f.write(content)
