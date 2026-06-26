import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/loan.dart';
import 'profile_manager.dart';
import '../services/hive_helper.dart';

class LoansNotifier extends Notifier<List<Loan>> {
  String get _boxName {
    final profileId = ref.read(profileManagerProvider).activeProfileId;
    return HiveHelper.getBoxName('loans', profileId);
  }

  @override
  List<Loan> build() {
    ref.watch(profileManagerProvider);
    _loadLoans();
    return state;
  }

  void _loadLoans() {
    if (Hive.isBoxOpen(_boxName)) {
      final box = Hive.box(_boxName);
      state = box.values.map((e) => Loan.fromMap(Map<String, dynamic>.from(e))).toList();
    } else {
      state = [];
    }
  }

  Future<void> addLoan(Loan loan) async {
    final box = Hive.box(_boxName);
    await box.put(loan.id, loan.toMap());
    state = [...state, loan];
  }

  Future<void> markAsPaid(String loanId) async {
    final box = Hive.box(_boxName);
    final loanMap = box.get(loanId);
    if (loanMap != null) {
      final updatedMap = Map<String, dynamic>.from(loanMap);
      updatedMap['isPaid'] = true;
      await box.put(loanId, updatedMap);
      state = [
        for (final l in state)
          if (l.id == loanId) Loan.fromMap(updatedMap) else l
      ];
    }
  }

  Future<void> deleteLoan(String loanId) async {
    final box = Hive.box(_boxName);
    await box.delete(loanId);
    state = state.where((l) => l.id != loanId).toList();
  }
}

final loansProvider = NotifierProvider<LoansNotifier, List<Loan>>(() {
  return LoansNotifier();
});

final activeLoansProvider = Provider<List<Loan>>((ref) {
  final loans = ref.watch(loansProvider);
  return loans.where((l) => !l.isPaid).toList();
});

final totalLentProvider = Provider<double>((ref) {
  final loans = ref.watch(activeLoansProvider);
  return loans
      .where((l) => l.type == LoanType.lent)
      .fold(0.0, (sum, l) => sum + l.amount);
});

final totalBorrowedProvider = Provider<double>((ref) {
  final loans = ref.watch(activeLoansProvider);
  return loans
      .where((l) => l.type == LoanType.borrowed)
      .fold(0.0, (sum, l) => sum + l.amount);
});
