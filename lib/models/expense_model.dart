import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

part 'expense_model.g.dart';

@HiveType(typeId: 0)
class ExpenseModel extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final double amount;

  @HiveField(2)
  final bool isIncome;

  @HiveField(3)
  final String category;

  @HiveField(4)
  final DateTime date;

  @HiveField(5)
  final String note;

  ExpenseModel({
    String? id,
    this.amount = 0.0,
    this.isIncome = false,
    this.category = 'General',
    DateTime? date,
    this.note = '',
  })  : id = id ?? const Uuid().v4(),
        date = date ?? DateTime.now();

  Map<String, dynamic> toJson() => {
    'id': id,
    'amount': amount,
    'isIncome': isIncome,
    'category': category,
    'date': date.toIso8601String(),
    'note': note,
  };

  factory ExpenseModel.fromJson(Map<String, dynamic> json) => ExpenseModel(
    id: json['id']?.toString(),
    amount: (json['amount'] ?? 0).toDouble(),
    isIncome: json['isIncome'] ?? false,
    category: json['category'] ?? 'General',
    date: json['date'] != null ? DateTime.parse(json['date']) : DateTime.now(),
    note: json['note'] ?? '',
  );
}
