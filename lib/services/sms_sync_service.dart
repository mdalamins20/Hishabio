import 'package:flutter/foundation.dart';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'notification_service.dart';
import '../models/transaction.dart';

class SMSSyncService {
  static const EventChannel _eventChannel = EventChannel('com.alamin.hishabio/sms');

  static void initialize() {
    if (!Platform.isAndroid) return; // Prevent iOS crash

    _eventChannel.receiveBroadcastStream().listen((dynamic event) {
      if (event is String) {
        _handleSms(event);
      }
    }, onError: (dynamic error) {
      debugPrint('SMS Sync Error: $error');
    });
  }

  static void _handleSms(String body) {
    if (body.isEmpty) return;

    // Detection Logic
    ParsedTransaction? tx = _parseMessage(body);

    if (tx != null) {
      final payloadData = jsonEncode({
        'type': tx.type == TransactionType.income ? 'Income' : 'Expense',
        'amount': tx.amount,
        'title': tx.source,
      });

      NotificationService.showNotification(
        id: 888,
        title: "Transaction Detected!",
        body: "Detected ${tx.type == TransactionType.income ? 'Income' : 'Expense'} of ${tx.amount} TK from ${tx.source}. Tap to save.",
        payload: payloadData,
      );
    }
  }

  static ParsedTransaction? _parseMessage(String body) {
    // 1. bKash / General Payment Pattern
    final paymentRegex = RegExp(r"(?:Payment|Spent|Paid) (?:of )?Tk ([0-9,.]+)(?: to | at )([^.]+)", caseSensitive: false);
    
    // 2. Received Money Pattern
    final receivedRegex = RegExp(r"(?:received|Cash In) (?:Tk )?([0-9,.]+)(?: from | via )([^.]+)", caseSensitive: false);

    var match = paymentRegex.firstMatch(body);
    if (match != null) {
      return ParsedTransaction(
        amount: double.tryParse(match.group(1)?.replaceAll(',', '') ?? '0') ?? 0,
        source: match.group(2)?.trim() ?? "Merchant",
        type: TransactionType.expense,
      );
    }

    match = receivedRegex.firstMatch(body);
    if (match != null) {
      return ParsedTransaction(
        amount: double.tryParse(match.group(1)?.replaceAll(',', '') ?? '0') ?? 0,
        source: match.group(2)?.trim() ?? "Sender",
        type: TransactionType.income,
      );
    }

    return null;
  }
}

class ParsedTransaction {
  final double amount;
  final String source;
  final TransactionType type;

  ParsedTransaction({required this.amount, required this.source, required this.type});
}
