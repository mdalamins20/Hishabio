import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/note_model.dart';
import 'profile_manager.dart';
import '../services/hive_helper.dart';

class NotesNotifier extends Notifier<List<NoteModel>> {

  String get _boxName {
    final profileId = ref.read(profileManagerProvider).activeProfileId;
    return HiveHelper.getBoxName('notes', profileId);
  }

  @override
  List<NoteModel> build() {
    ref.watch(profileManagerProvider);
    if (!Hive.isBoxOpen(_boxName)) return [];
    final box = Hive.box<NoteModel>(_boxName);
    return box.values.toList()..sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      return b.dateModified.compareTo(a.dateModified);
    });
  }

  Future<void> addOrUpdateNote(NoteModel note) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<NoteModel>(_boxName);

    // Always update local for instant UI change
    await box.put(note.id, note);
    state = box.values.toList()..sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      return b.dateModified.compareTo(a.dateModified);
    });
  }

  Future<void> deleteNote(NoteModel note) async {
    if (!Hive.isBoxOpen(_boxName)) return;
    final box = Hive.box<NoteModel>(_boxName);

    await box.delete(note.id);
    state = box.values.toList()..sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      return b.dateModified.compareTo(a.dateModified);
    });
  }
}

final notesProvider = NotifierProvider<NotesNotifier, List<NoteModel>>(() {
  return NotesNotifier();
});
