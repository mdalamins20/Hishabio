import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class CurrencyInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.isEmpty) {
      return newValue.copyWith(text: '');
    }

    // Remove any non-digit characters except for a single decimal point
    String newText = newValue.text.replaceAll(RegExp(r'[^0-9.]'), '');
    
    // Prevent multiple decimal points
    if (newText.indexOf('.') != newText.lastIndexOf('.')) {
      newText = newText.substring(0, newText.lastIndexOf('.'));
    }

    // Split into integer and decimal parts
    List<String> parts = newText.split('.');
    String integerPart = parts[0];
    String decimalPart = parts.length > 1 ? '.${parts[1]}' : '';

    if (integerPart.isEmpty) {
      integerPart = '0';
    }

    final intValue = int.tryParse(integerPart) ?? 0;
    
    // Format the integer part with commas
    final formattedInt = NumberFormat('#,##0').format(intValue);
    
    // Combine back
    final formattedText = formattedInt + decimalPart;

    return TextEditingValue(
      text: formattedText,
      selection: TextSelection.collapsed(offset: formattedText.length),
    );
  }
}
