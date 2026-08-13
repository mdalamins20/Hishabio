import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

part 'savings_goal.g.dart';

@HiveType(typeId: 3)
class SavingsGoal extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String title;

  @HiveField(2)
  final double targetAmount;

  @HiveField(3)
  final double currentAmount;

  @HiveField(4)
  final String categoryIcon;

  @HiveField(5)
  final int colorHex;

  @HiveField(6)
  final DateTime? deadline;

  @HiveField(7)
  final DateTime createdAt;

  SavingsGoal({
    String? id,
    required this.title,
    required this.targetAmount,
    this.currentAmount = 0.0,
    this.categoryIcon = 'savings',
    this.colorHex = 0xFF2196F3,
    this.deadline,
    DateTime? createdAt,
  }) : 
    id = id ?? const Uuid().v4(),
    createdAt = createdAt ?? DateTime.now();

  double get progress => targetAmount > 0 ? currentAmount / targetAmount : 0.0;
  bool get isReached => currentAmount >= targetAmount;

  SavingsGoal copyWith({
    String? title,
    double? targetAmount,
    double? currentAmount,
    String? categoryIcon,
    int? colorHex,
    DateTime? deadline,
  }) {
    return SavingsGoal(
      id: id,
      title: title ?? this.title,
      targetAmount: targetAmount ?? this.targetAmount,
      currentAmount: currentAmount ?? this.currentAmount,
      categoryIcon: categoryIcon ?? this.categoryIcon,
      colorHex: colorHex ?? this.colorHex,
      deadline: deadline ?? this.deadline,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'targetAmount': targetAmount,
      'currentAmount': currentAmount,
      'categoryIcon': categoryIcon,
      'colorHex': colorHex,
      'deadline': deadline?.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory SavingsGoal.fromMap(Map<String, dynamic> map) {
    return SavingsGoal(
      id: map['id'] as String?,
      title: map['title'] as String? ?? 'Goal',
      targetAmount: (map['targetAmount'] as num?)?.toDouble() ?? 0.0,
      currentAmount: (map['currentAmount'] as num?)?.toDouble() ?? 0.0,
      categoryIcon: map['categoryIcon'] as String? ?? 'savings',
      colorHex: map['colorHex'] as int? ?? 0xFF2196F3,
      deadline: map['deadline'] != null ? DateTime.parse(map['deadline'] as String) : null,
      createdAt: map['createdAt'] != null ? DateTime.parse(map['createdAt'] as String) : null,
    );
  }
}
