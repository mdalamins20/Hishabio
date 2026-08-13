import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

part 'budget_model.g.dart';

@HiveType(typeId: 9)
class BudgetModel extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String categoryId;

  @HiveField(2)
  final double limitAmount;

  @HiveField(3)
  final int month;

  @HiveField(4)
  final int year;

  BudgetModel({
    String? id,
    required this.categoryId,
    required this.limitAmount,
    required this.month,
    required this.year,
  }) : id = id ?? const Uuid().v4();

  Map<String, dynamic> toJson() => {
    'id': id,
    'categoryId': categoryId,
    'limitAmount': limitAmount,
    'month': month,
    'year': year,
  };

  factory BudgetModel.fromJson(Map<String, dynamic> json) => BudgetModel(
    id: json['id']?.toString(),
    categoryId: json['categoryId'] ?? '',
    limitAmount: (json['limitAmount'] as num? ?? 0).toDouble(),
    month: json['month'] ?? 1,
    year: json['year'] ?? 2024,
  );
}
