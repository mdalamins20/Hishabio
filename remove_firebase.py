import os
import re

providers_dir = 'lib/providers'

# We want to remove all lines that match FirebaseFirestore or syncServiceProvider
def clean_file(filepath):
    with open(filepath, 'r', encoding='utf-8') as f:
        content = f.read()

    # Pattern for Firebase sync block in addTransaction/etc.
    # We will just strip any block that checks syncServiceProvider or FirebaseFirestore
    # Since it's hard to regex full blocks reliably, let's do a naive approach:
    # Most of the firebase calls look like:
    # final isOnline = await syncServiceProvider.isOnline();
    # if (isOnline && user != null) { ... }
    
    # Actually, the user asked to stop *automatic* Firebase upload.
    # The safest way without breaking dart syntax with regex is to just comment out or replace
    # the entire sync block, or simply modify `sync_service.dart` to make `isOnline` always return false!
    pass

# Modifying main.dart
with open('lib/main.dart', 'r', encoding='utf-8') as f:
    main_content = f.read()

# 1. Remove syncServiceProvider.initialize()
main_content = main_content.replace('syncServiceProvider.initialize();', '// syncServiceProvider.initialize();')

# 2. Force navigation to MainLayout
# Replace the authState.when(...) block with just returning MainLayout
auth_block = re.search(r'return authState\.when\(.*?\);', main_content, re.DOTALL)
if auth_block:
    main_content = main_content.replace(auth_block.group(0), 'return const MainLayout();')

# 3. Clean up the error branch in splashFinished
main_content = main_content.replace('error: (err, stack) {', 'error: (err, stack) => const MainLayout(), // {')
main_content = main_content.replace('error: (err, stack) => const LoginScreen(),', 'error: (err, stack) => const MainLayout(),')

with open('lib/main.dart', 'w', encoding='utf-8') as f:
    f.write(main_content)

print("Main.dart modified")
