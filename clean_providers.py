import os
import re

providers_dir = '/media/muhammad-al-amin/Drive_126GB/My project/Project/smartwallet/lib/providers'
files_to_clean = [
    'accounts_provider.dart',
    'budgets_provider.dart',
    'categories_provider.dart',
    'expense_provider.dart',
    'loans_provider.dart',
    'subscriptions_provider.dart'
]

for filename in files_to_clean:
    filepath = os.path.join(providers_dir, filename)
    if not os.path.exists(filepath):
        continue
        
    with open(filepath, 'r') as f:
        content = f.read()

    # Remove imports
    content = re.sub(r"import 'package:cloud_firestore/cloud_firestore\.dart'.*\n", "", content)
    content = re.sub(r"import '../services/sync_service\.dart';\n", "", content)
    content = re.sub(r"import 'auth_provider\.dart';\n", "", content)
    
    # Remove _subscription and related
    content = re.sub(r"StreamSubscription\?\s*_subscription;\n*", "", content)
    content = re.sub(r"ref\.onDispose\(\(\) => _subscription\?\.cancel\(\)\);\n*", "", content)
    content = re.sub(r"_listenToFirestore\(\);\n*", "", content)
    
    # Remove _listenToFirestore function block
    # Simple heuristic: find 'void _listenToFirestore()' and remove until the next function
    content = re.sub(r"void _listenToFirestore\(\)\s*\{.*?\n  }\n", "", content, flags=re.DOTALL)
    
    # Also remove some leftover empty listener blocks if any
    content = re.sub(r"void _listenToFirestore\(\)\s*\{[\s\S]*?\}\n", "", content)

    # Remove sync logic in add/update methods
    # e.g. final user = ref.read(authServiceProvider).currentUser;
    content = re.sub(r"\s*final user\s*=\s*ref\.read\(authServiceProvider\)\.currentUser;\n", "\n", content)
    content = re.sub(r"\s*final isOnline\s*=\s*await syncServiceProvider\.isOnline\(\);\n", "\n", content)
    
    # Remove the if (isOnline && user != null) { ... } block
    content = re.sub(r"\s*if \(isOnline(?: && user != null)?\) \{[\s\S]*?\}\n", "\n", content)
    content = re.sub(r"\s*if \(user != null\) \{[\s\S]*?\}\n", "\n", content)

    with open(filepath, 'w') as f:
        f.write(content)

