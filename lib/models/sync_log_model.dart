import 'dart:convert';
import 'package:uuid/uuid.dart';

class SyncLogModel {
  final String id;
  final DateTime timestamp;
  final String operationType; // 'Backup' or 'Restore'
  final bool isSuccess;
  final Map<String, List<String>> details;

  SyncLogModel({
    String? id,
    required this.timestamp,
    required this.operationType,
    required this.isSuccess,
    required this.details,
  }) : id = id ?? const Uuid().v4();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'timestamp': timestamp.toIso8601String(),
      'operationType': operationType,
      'isSuccess': isSuccess,
      'details': details,
    };
  }

  factory SyncLogModel.fromMap(Map<dynamic, dynamic> map) {
    return SyncLogModel(
      id: map['id'] as String,
      timestamp: DateTime.parse(map['timestamp'] as String),
      operationType: map['operationType'] as String,
      isSuccess: map['isSuccess'] as bool,
      details: (map['details'] as Map).map((key, value) {
        return MapEntry(key.toString(), (value as List).map((e) => e.toString()).toList());
      }),
    );
  }

  String toJson() => json.encode(toMap());

  factory SyncLogModel.fromJson(String source) => SyncLogModel.fromMap(json.decode(source));
}
