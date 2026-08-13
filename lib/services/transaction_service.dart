import 'package:hive_flutter/hive_flutter.dart';
import '../models/transaction.dart' as model;

class TransactionService {
  final String _boxName = 'transactions';

  Future<void> addTransaction(model.Transaction transaction) async {
    final box = Hive.box<model.Transaction>(_boxName);
    
    // Save to Hive
    await box.put(transaction.id, transaction);
    
    // Update local accounts if needed (handled by accounts provider usually)
  }

  Stream<List<model.Transaction>> getTransactions() {
    final box = Hive.box<model.Transaction>(_boxName);
    
    // Convert box events to a stream of transaction lists
    return box.watch().map((_) => _getTransactionList()).startWith(_getTransactionList());
  }

  List<model.Transaction> _getTransactionList() {
    final box = Hive.box<model.Transaction>(_boxName);
    return box.values.toList()..sort((a, b) => b.date.compareTo(a.date));
  }
}

// Extension to help with initial stream value
extension StreamExtension<T> on Stream<T> {
  Stream<T> startWith(T value) async* {
    yield value;
    yield* this;
  }
}
