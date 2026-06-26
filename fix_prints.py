import os
import re

def main():
    directory = 'lib/services'
    for root, _, files in os.walk(directory):
        for file in files:
            if file.endswith('.dart'):
                filepath = os.path.join(root, file)
                with open(filepath, 'r', encoding='utf-8') as f:
                    content = f.read()
                
                # if there is print, add import package:flutter/foundation.dart
                if 'print(' in content:
                    new_content = content.replace('print(', 'debugPrint(')
                    if 'import \'package:flutter/foundation.dart\';' not in new_content:
                        new_content = 'import \'package:flutter/foundation.dart\';\n' + new_content
                    with open(filepath, 'w', encoding='utf-8') as f:
                        f.write(new_content)
                        print(f"Updated {filepath}")

if __name__ == '__main__':
    main()
