import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:math_expressions/math_expressions.dart' hide Stack;
import '../../core/theme/app_theme.dart';

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  String _expression = '';
  String _result = '0';
  final List<String> _history = [];

  void _onButtonPressed(String text) {
    HapticFeedback.mediumImpact();

    setState(() {
      if (text == 'C') {
        _expression = '';
        _result = '0';
      } else if (text == '⌫') {
        if (_expression.isNotEmpty) {
          _expression = _expression.substring(0, _expression.length - 1);
        }
      } else if (text == '=') {
        _evaluateExpression();
      } else if (text == '()') {
        final openCount = '('.allMatches(_expression).length;
        final closeCount = ')'.allMatches(_expression).length;
        final lastChar = _expression.isNotEmpty ? _expression[_expression.length - 1] : '';
        if (openCount > closeCount && lastChar.isNotEmpty && !_isOperator(lastChar) && lastChar != '(') {
          _expression += ')';
        } else {
          if (lastChar.isNotEmpty && (RegExp(r'[0-9)]').hasMatch(lastChar))) {
            _expression += '×(';
          } else {
            _expression += '(';
          }
        }
      } else if (text == '+/-') {
        if (_expression.isEmpty) {
          _expression = '-';
        } else if (_expression.startsWith('-')) {
          _expression = _expression.substring(1);
        } else {
          _expression = '-$_expression';
        }
      } else if (text == '.') {
        final lastOpIndex = _expression.lastIndexOf(RegExp(r'[+\-×÷%]'));
        final currentOperand = lastOpIndex == -1
            ? _expression
            : _expression.substring(lastOpIndex + 1);
        if (currentOperand.contains('.')) return;
        if (currentOperand.isEmpty) {
          _expression += '0.';
        } else {
          _expression += '.';
        }
      } else {
        // Prevent starting with operators
        if (_expression.isEmpty && _isOperator(text) && text != '-') return;
        
        // Replace consecutive operators
        if (_isOperator(text) && _expression.isNotEmpty && _isOperator(_expression[_expression.length - 1])) {
          _expression = _expression.substring(0, _expression.length - 1) + text;
        } else {
          _expression += text;
        }
      }
    });
  }

  bool _isOperator(String text) {
    return text == '+' || text == '-' || text == '×' || text == '÷' || text == '%';
  }

  void _evaluateExpression() {
    if (_expression.isEmpty) return;

    String finalExpression = _expression.replaceAll('×', '*').replaceAll('÷', '/').replaceAll('%', '/100');

    try {
      // ignore: deprecated_member_use
      Parser p = Parser();
      Expression exp = p.parse(finalExpression);
      ContextModel cm = ContextModel();
      // ignore: deprecated_member_use
      double eval = exp.evaluate(EvaluationType.REAL, cm);
      
      if (eval.isInfinite || eval.isNaN) {
        setState(() {
          _result = 'Cannot divide by 0';
        });
        return;
      }

      String res;
      if (eval == eval.roundToDouble()) {
        res = eval.toInt().toString();
      } else {
        res = double.parse(eval.toStringAsPrecision(10)).toString();
        if (res.endsWith('.0')) {
          res = res.substring(0, res.length - 2);
        }
      }

      setState(() {
        _result = res;
        _history.insert(0, '$_expression = $_result');
        if (_history.length > 20) _history.removeLast();
        _expression = _result; 
      });
    } catch (e) {
      setState(() {
        _result = 'Error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF171717) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: 0, // Hidden but provides overlay style
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(isDark),
            _buildDisplayArea(isDark),
            _buildKeypadArea(isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar(bool isDark) {
    final canPop = Navigator.canPop(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8),
      child: Row(
        children: [
          if (canPop)
            IconButton(
              onPressed: () => Navigator.maybePop(context),
              icon: Icon(Icons.arrow_back_ios_new_rounded, color: isDark ? Colors.white70 : Colors.black87, size: 20),
            )
          else
            const SizedBox(width: 40),
          const Spacer(),
          Text(
            'CALCULATOR',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
              color: isDark ? Colors.white.withValues(alpha: 0.5) : Colors.black26,
            ),
          ),
          const Spacer(),
          const SizedBox(width: 40), // Balance the back button
        ],
      ),
    );
  }

  Widget _buildDisplayArea(bool isDark) {
    return Expanded(
      flex: 3,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _expression.isEmpty ? '0' : _expression,
                  style: TextStyle(fontSize: 56, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  InkWell(
                    onTap: () => _showHistoryBottomSheet(context, isDark),
                    borderRadius: BorderRadius.circular(4),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 4.0, horizontal: 8.0),
                      child: Text('HISTORY', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                  ),
                  IconButton(
                    onPressed: () => _onButtonPressed('⌫'),
                    icon: Icon(Icons.backspace_outlined, color: isDark ? Colors.white38 : Colors.black26, size: 18),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKeypadArea(bool isDark) {
    return Expanded(
      flex: 7,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        decoration: BoxDecoration(
          color: isDark ? Colors.black : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          boxShadow: isDark ? [] : [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 20, offset: const Offset(0, -5))],
        ),
        child: Column(
          children: [
            Expanded(child: _buildButtonRow(['C', '+/-', '%', '÷'])),
            Expanded(child: _buildButtonRow(['7', '8', '9', '×'])),
            Expanded(child: _buildButtonRow(['4', '5', '6', '-'])),
            Expanded(child: _buildButtonRow(['1', '2', '3', '+'])),
            Expanded(child: _buildButtonRow(['0', '()', '.', '='])),
          ],
        ),
      ),
    );
  }

  Widget _buildButtonRow(List<String> labels) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: labels.map((label) => _buildButton(label, Theme.of(context).brightness == Brightness.dark)).toList(),
    );
  }

  Widget _buildButton(String label, bool isDark) {
    final bool isTopOrRight = ['C', '+/-', '%', '÷', '×', '-', '+', '='].contains(label);
    
    Color btnColor;
    Color contentColor;

    if (isTopOrRight) {
      btnColor = AppTheme.primaryColor;
      contentColor = Colors.white;
    } else {
      btnColor = isDark ? const Color(0xFF262626) : const Color(0xFFF8FAFC);
      contentColor = isDark ? Colors.white : Colors.black87;
    }

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4.0),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.maxHeight < constraints.maxWidth ? constraints.maxHeight : constraints.maxWidth;
            return Center(
              child: SizedBox(
                width: size,
                height: size,
                child: ElevatedButton(
                  onPressed: () => _onButtonPressed(label),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: btnColor,
                    foregroundColor: contentColor,
                    shape: const CircleBorder(),
                    padding: EdgeInsets.zero,
                    elevation: 2,
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: size * 0.35,
                      fontWeight: FontWeight.bold,
                      color: contentColor,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
  void _showHistoryBottomSheet(BuildContext context, bool isDark) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return SizedBox(
          height: MediaQuery.of(context).size.height * 0.6,
          child: Material(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            clipBehavior: Clip.antiAlias,
            child: Column(
            children: [
              const SizedBox(height: 16),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Calculation History',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _history.isEmpty
                    ? Center(
                        child: Text(
                          'No history yet',
                          style: TextStyle(color: isDark ? Colors.white54 : Colors.black54),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _history.length,
                        itemBuilder: (context, index) {
                          return ListTile(
                            title: Text(
                              _history[index],
                              style: TextStyle(
                                fontSize: 16,
                                color: isDark ? Colors.white70 : Colors.black87,
                              ),
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.copy, size: 18),
                              color: AppTheme.primaryColor,
                              onPressed: () {
                                final parts = _history[index].split(' = ');
                                if (parts.length == 2) {
                                  Clipboard.setData(ClipboardData(text: parts[1]));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Copied to clipboard'), duration: Duration(seconds: 1)),
                                  );
                                }
                              },
                            ),
                            onTap: () {
                              final parts = _history[index].split(' = ');
                              if (parts.length == 2) {
                                setState(() {
                                  _expression = parts[0];
                                });
                                Navigator.pop(context);
                              }
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
          ),
        );
      },
    );
  }
}

