import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

part 'category_model.g.dart';

@HiveType(typeId: 8)
class CategoryModel extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String name;

  @HiveField(2)
  final int iconCodePoint;

  @HiveField(3)
  final int colorValue;

  @HiveField(4)
  final bool isIncome;

  CategoryModel({
    String? id,
    required this.name,
    required this.iconCodePoint,
    required this.colorValue,
    this.isIncome = false,
  }) : id = id ?? const Uuid().v4();

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'iconCodePoint': iconCodePoint,
    'colorValue': colorValue,
    'isIncome': isIncome,
  };

  factory CategoryModel.fromJson(Map<String, dynamic> json) => CategoryModel(
    id: json['id']?.toString(),
    name: json['name'] ?? 'Category',
    iconCodePoint: json['iconCodePoint'] ?? 0,
    colorValue: json['colorValue'] ?? 0,
    isIncome: json['isIncome'] ?? false,
  );
}
