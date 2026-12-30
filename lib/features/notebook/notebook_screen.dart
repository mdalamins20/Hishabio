import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:convert';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:intl/intl.dart';
import '../../models/note_model.dart';
import '../../providers/notes_provider.dart';
import '../../providers/profile_manager.dart';
import 'add_note_screen.dart';

class NotebookScreen extends ConsumerWidget {
  const NotebookScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(notesProvider);
    final isReadOnlyViewer = ref.watch(profileManagerProvider).activeProfile?.isReadOnlyViewer ?? false;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        centerTitle: true,
        title: Text('NOTEBOOK', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 2, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5))),
        actions: [
          if (!isReadOnlyViewer)
            Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: IconButton(
                icon: const Icon(Icons.add, size: 28),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const AddNoteScreen()),
                  );
                },
              ),
            ),
        ],
      ),
      body: notes.isEmpty
          ? _buildEmptyState(context, isReadOnlyViewer)
          : _buildNotesGrid(context, notes, ref, isReadOnlyViewer),
    );
  }

  Widget _buildEmptyState(BuildContext context, bool isReadOnlyViewer) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.edit_note_rounded, size: 100, color: Colors.grey.withValues(alpha: 0.5)),
          const SizedBox(height: 16),
          Text(
            'Your notebook is empty',
            style: TextStyle(fontSize: 18, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 8),
          Text(
            isReadOnlyViewer ? 'View-only shared profile' : 'Tap + at the top right to create a note',
            style: TextStyle(fontSize: 14, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  Widget _buildNotesGrid(BuildContext context, List<NoteModel> notes, WidgetRef ref, bool isReadOnlyViewer) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.8,
      ),
      itemCount: notes.length,
      itemBuilder: (context, index) {
        final note = notes[index];
        return _NoteCard(note: note, ref: ref, isReadOnlyViewer: isReadOnlyViewer);
      },
    );
  }
}

class _NoteCard extends StatelessWidget {
  final NoteModel note;
  final WidgetRef ref;
  final bool isReadOnlyViewer;

  const _NoteCard({required this.note, required this.ref, required this.isReadOnlyViewer});

  Color _hexToColor(BuildContext context, String hexString) {
    final fallback = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF1E293B)
        : Colors.white;
    final trimmed = hexString.trim();
    if (trimmed.isEmpty || trimmed.toUpperCase() == '#FFFFFF') {
      return fallback;
    }
    final buffer = StringBuffer();
    if (trimmed.length == 6 || trimmed.length == 7) buffer.write('ff');
    buffer.write(trimmed.replaceFirst('#', ''));
    final parsed = int.tryParse(buffer.toString(), radix: 16);
    return parsed != null ? Color(parsed) : fallback;
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = _hexToColor(context, note.colorHex);
    final isDark = bgColor.computeLuminance() < 0.5;
    final textColor = isDark ? Colors.white : Colors.black87;

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => AddNoteScreen(existingNote: note)),
        );
      },
      onLongPress: isReadOnlyViewer ? null : () => _showDeleteDialog(context),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
          border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (note.title.isNotEmpty || note.isPinned) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      note.title,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: textColor,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (note.isPinned)
                    Icon(Icons.push_pin_rounded, size: 16, color: textColor.withValues(alpha: 0.7)),
                ],
              ),
              const SizedBox(height: 8),
            ],
            Expanded(
              child: Text(
                _getPlainText(note.content),
                style: TextStyle(
                  fontSize: 14,
                  color: textColor.withValues(alpha: 0.9),
                ),
                overflow: TextOverflow.fade,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              DateFormat('MMM d, yyyy').format(note.dateModified),
              style: TextStyle(
                fontSize: 10,
                color: textColor.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Note'),
        content: const Text('Are you sure you want to delete this note?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              ref.read(notesProvider.notifier).deleteNote(note);
              Navigator.pop(context);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  String _getPlainText(String content) {
    if (content.isEmpty) return '';
    try {
      final decoded = jsonDecode(content);
      if (decoded is List) {
        final document = quill.Document.fromJson(decoded);
        return document.toPlainText();
      }
      return content;
    } catch (e) {
      return content;
    }
  }
}
