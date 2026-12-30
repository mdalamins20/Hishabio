import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'profile_manager.dart';
import '../services/hive_helper.dart';
const String membersKey = 'members';
const String expensesKey = 'expenses';

final splitBillProvider = NotifierProvider<SplitBillNotifier, SplitBillState>(() {
  return SplitBillNotifier();
});

class SplitBillState {
  final List<GroupMember> members;
  final List<TripExpense> expenses;

  SplitBillState({required this.members, required this.expenses});

  double get totalCollected => double.parse(members.fold(0.0, (sum, m) => sum + m.deposit).toStringAsFixed(2));
  double get totalSpent => double.parse(expenses.fold(0.0, (sum, e) => sum + e.amount).toStringAsFixed(2));
  double get balance => double.parse((totalCollected - totalSpent).toStringAsFixed(2));
  
  // Round to 2 decimal places for consistent display and calculation
  // Added zero check to prevent DivideByZeroException
  double get sharePerPerson {
    if (members.isEmpty || members.isEmpty) return 0.0;
    return double.parse((totalSpent / members.length).toStringAsFixed(2));
  }

  // Calculate specific share for each member, assigning the remainder to the first member
  double getMemberShare(int index) {
    if (members.isEmpty) return 0;
    if (index == 0) {
      // First member takes the remainder to ensure sum equals totalSpent exactly
      final totalOthersShare = sharePerPerson * (members.length - 1);
      return double.parse((totalSpent - totalOthersShare).toStringAsFixed(2));
    }
    return sharePerPerson;
  }
}

class SplitBillNotifier extends Notifier<SplitBillState> {
  String get _boxName {
    final profileId = ref.read(profileManagerProvider).activeProfileId;
    return HiveHelper.getBoxName('split_bill_data', profileId);
  }

  Box get _box => Hive.box(_boxName);

  @override
  SplitBillState build() {
    final profileState = ref.watch(profileManagerProvider);
    final activeProfileName = profileState.activeProfile?.name;
    final defaultUserName = (activeProfileName != null && activeProfileName.trim().isNotEmpty)
        ? activeProfileName.trim()
        : 'Me';

    if (!Hive.isBoxOpen(_boxName)) {
      return SplitBillState(members: [GroupMember(name: defaultUserName, deposit: 0)], expenses: []);
    }
    
    final membersData = _box.get(membersKey, defaultValue: []);
    final expensesData = _box.get(expensesKey, defaultValue: []);

    final members = (membersData as List).map((m) => GroupMember.fromMap(Map<String, dynamic>.from(m))).toList();
    final expenses = (expensesData as List).map((e) => TripExpense.fromMap(Map<String, dynamic>.from(e))).toList();

    if (members.isEmpty) {
      members.add(GroupMember(name: defaultUserName, deposit: 0));
    }

    return SplitBillState(members: members, expenses: expenses);
  }

  void addMember(String name, {double deposit = 0}) {
    final newMembers = [...state.members, GroupMember(name: name, deposit: deposit)];
    state = SplitBillState(members: newMembers, expenses: state.expenses);
    _save();
  }

  void updateMember(int index, {String? name, double? deposit}) {
    final newMembers = List<GroupMember>.from(state.members);
    if (name != null) newMembers[index].name = name;
    if (deposit != null) newMembers[index].deposit = deposit;
    state = SplitBillState(members: newMembers, expenses: state.expenses);
    _save();
  }

  void removeMember(int index) {
    if (state.members.length <= 1) return;
    final newMembers = List<GroupMember>.from(state.members)..removeAt(index);
    state = SplitBillState(members: newMembers, expenses: state.expenses);
    _save();
  }

  void addExpense(String title, double amount) {
    final newExpenses = [...state.expenses, TripExpense(title: title, amount: amount, date: DateTime.now())];
    state = SplitBillState(members: state.members, expenses: newExpenses);
    _save();
  }

  void removeExpense(int index) {
    final newExpenses = List<TripExpense>.from(state.expenses)..removeAt(index);
    state = SplitBillState(members: state.members, expenses: newExpenses);
    _save();
  }

  void reset() {
    state = SplitBillState(members: [GroupMember(name: 'You', deposit: 0)], expenses: []);
    _save();
  }

  void _save() {
    if (!Hive.isBoxOpen(_boxName)) return;
    _box.put(membersKey, state.members.map((m) => m.toMap()).toList());
    _box.put(expensesKey, state.expenses.map((e) => e.toMap()).toList());
  }
}

class GroupMember {
  String name;
  double deposit;
  GroupMember({required this.name, required this.deposit});

  Map<String, dynamic> toMap() => {'name': name, 'deposit': deposit};
  factory GroupMember.fromMap(Map<String, dynamic> map) => GroupMember(
        name: map['name']?.toString() ?? 'Member',
        deposit: (map['deposit'] as num?)?.toDouble() ?? 0.0,
      );
}

class TripExpense {
  String title;
  double amount;
  DateTime date;
  TripExpense({required this.title, required this.amount, required this.date});

  Map<String, dynamic> toMap() => {'title': title, 'amount': amount, 'date': date.toIso8601String()};
  factory TripExpense.fromMap(Map<String, dynamic> map) => TripExpense(
        title: map['title']?.toString() ?? 'Expense',
        amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
        date: map['date'] != null ? (DateTime.tryParse(map['date'].toString()) ?? DateTime.now()) : DateTime.now(),
      );
}
