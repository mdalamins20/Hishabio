import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/sync_log_model.dart';

final syncLogsProvider = NotifierProvider<SyncLogsNotifier, List<SyncLogModel>>(() {
  return SyncLogsNotifier();
});

class SyncLogsNotifier extends Notifier<List<SyncLogModel>> {
  late Box _box;

  @override
  List<SyncLogModel> build() {
    _box = Hive.box('sync_logs');
    return _loadLogs();
  }

  List<SyncLogModel> _loadLogs() {
    final List<SyncLogModel> logs = [];
    for (var key in _box.keys) {
      final value = _box.get(key);
      if (value != null) {
        logs.add(SyncLogModel.fromMap(Map<String, dynamic>.from(value)));
      }
    }
    // Sort descending by timestamp
    logs.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return logs;
  }

  Future<void> addLog(SyncLogModel log) async {
    await _box.put(log.id, log.toMap());
    state = [log, ...state]; // Add to top of list
  }

  Future<void> clearLogs() async {
    await _box.clear();
    state = [];
  }
}
