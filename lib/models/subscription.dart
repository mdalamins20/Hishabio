import 'package:hive/hive.dart';

class Subscription extends HiveObject {
  final String id;
  final String title;
  final double amount;
  final DateTime nextRenewal;
  final String frequency; // 'Monthly', 'Yearly'
  final String category;
  final bool? isActive;
  final String? paymentAccountId;

  Subscription({
    required this.id,
    required this.title,
    required this.amount,
    required this.nextRenewal,
    required this.frequency,
    required this.category,
    this.isActive = true,
    this.paymentAccountId,
  });

  int get daysLeft {
    return nextRenewal.difference(DateTime.now()).inDays;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'amount': amount,
      'nextRenewal': nextRenewal.toIso8601String(),
      'frequency': frequency,
      'category': category,
      'isActive': isActive,
      'paymentAccountId': paymentAccountId,
    };
  }

  factory Subscription.fromMap(Map<String, dynamic> map) {
    return Subscription(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? 'Subscription',
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      nextRenewal: DateTime.parse(map['nextRenewal'] as String),
      frequency: map['frequency'] as String? ?? 'Monthly',
      category: map['category'] as String? ?? 'Entertainment',
      isActive: map['isActive'] as bool? ?? true,
      paymentAccountId: map['paymentAccountId'] as String?,
    );
  }
}

// Manual Adapter to bypass build_runner issues
class SubscriptionAdapter extends TypeAdapter<Subscription> {
  @override
  final int typeId = 6;

  @override
  Subscription read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return Subscription(
      id: fields[0] as String,
      title: fields[1] as String,
      amount: fields[2] as double,
      nextRenewal: fields[3] as DateTime,
      frequency: fields[4] as String,
      category: fields[5] as String,
      isActive: fields[6] as bool?,
      paymentAccountId: fields[7] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, Subscription obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.title)
      ..writeByte(2)
      ..write(obj.amount)
      ..writeByte(3)
      ..write(obj.nextRenewal)
      ..writeByte(4)
      ..write(obj.frequency)
      ..writeByte(5)
      ..write(obj.category)
      ..writeByte(6)
      ..write(obj.isActive)
      ..writeByte(7)
      ..write(obj.paymentAccountId);
  }
}
