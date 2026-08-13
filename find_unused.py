import os
import re

def resolve_import(current_file, import_path):
    if import_path.startswith('package:hishabio/'):
        return os.path.join('lib', import_path[len('package:hishabio/'):])
    if import_path.startswith('package:'):
        return None # External package
    if import_path.startswith('dart:'):
        return None # Dart core library
    
    # Relative import
    current_dir = os.path.dirname(current_file)
    target_path = os.path.normpath(os.path.join(current_dir, import_path))
    return target_path

def main():
    used_files = set()
    queue = ['lib/main.dart']
    used_files.add('lib/main.dart')
    
    # Regular expression to find imports/parts
    # Matches: import 'path'; or part 'path';
    pattern = re.compile(r"(?:import|part)\s+['\"]([^'\"]+)['\"]")
    
    while queue:
        current_file = queue.pop(0)
        if not os.path.exists(current_file):
            continue
            
        with open(current_file, 'r', encoding='utf-8') as f:
            try:
                content = f.read()
            except Exception:
                continue
                
        matches = pattern.findall(content)
        for match in matches:
            resolved = resolve_import(current_file, match)
            if resolved and resolved.endswith('.dart'):
                if resolved not in used_files:
                    used_files.add(resolved)
                    queue.append(resolved)
                    
    # Find all dart files in lib
    all_files = set()
    for root, _, files in os.walk('lib'):
        for file in files:
            if file.endswith('.dart'):
                all_files.add(os.path.normpath(os.path.join(root, file)))
                
    unused_files = all_files - used_files
    
    if unused_files:
        print("Unused files found:")
        for f in sorted(unused_files):
            print(f)
    else:
        print("No unused files found.")

if __name__ == '__main__':
    main()
