import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

part 'transaction.g.dart';

@HiveType(typeId: 2)
enum TransactionType { 
  @HiveField(0)
  income, 
  @HiveField(1)
  expense 
}

@HiveType(typeId: 1)
class Transaction extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String title;

  @HiveField(2)
  final double amount;

  @HiveField(3)
  final DateTime date;

  @HiveField(4)
  final String category;

  @HiveField(5)
  final TransactionType type;

  @HiveField(6)
  final String note;

  @HiveField(7)
  final String account;

  Transaction({
    String? id,
    required this.title,
    required this.amount,
    required this.date,
    required this.category,
    required this.type,
    this.note = '',
    this.account = 'Cash',
  }) : id = id ?? const Uuid().v4();

  bool get isTransfer => category.trim().toLowerCase() == 'transfer';

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'amount': amount,
      'date': date.toIso8601String(),
      'category': category,
      'type': type == TransactionType.income ? 'INCOME' : 'EXPENSE',
      'note': note,
      'account': account,
    };
  }

  factory Transaction.fromMap(Map<String, dynamic> map) {
    return Transaction(
      id: map['id']?.toString(),
      title: map['title'] ?? 'Untitled',
      amount: (map['amount'] ?? 0).toDouble(),
      date: map['date'] != null ? DateTime.parse(map['date']) : DateTime.now(),
      category: map['category'] ?? 'General',
      type: map['type'] == 'INCOME' ? TransactionType.income : TransactionType.expense,
      note: map['note'] ?? '',
      account: map['account'] ?? 'Cash',
    );
  }
}
