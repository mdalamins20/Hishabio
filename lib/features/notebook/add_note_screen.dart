import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';
import '../../models/note_model.dart';
import '../../providers/notes_provider.dart';
import '../../core/theme/app_theme.dart';

class AddNoteScreen extends ConsumerStatefulWidget {
  final NoteModel? existingNote;

  const AddNoteScreen({super.key, this.existingNote});

  @override
  ConsumerState<AddNoteScreen> createState() => _AddNoteScreenState();
}

class _AddNoteScreenState extends ConsumerState<AddNoteScreen> {
  late TextEditingController _titleController;
  late TextEditingController _contentController;
  late String _selectedColor;
  late DateTime _lastModified;
  late bool _isPinned;
  late String? _selectedFontFamily;

  final UndoHistoryController _undoController = UndoHistoryController();

  int _wordCount = 0;
  int _charCount = 0;

  final List<String> _colors = [
    '#FFFFFF', '#FFCDD2', '#F8BBD0', '#E1BEE7', '#D1C4E9',
    '#C5CAE9', '#BBDEFB', '#B3E5FC', '#B2EBF2', '#B2DFDB',
    '#C8E6C9', '#DCEDC8', '#F0F4C3', '#FFF9C4', '#FFECB3',
  ];

  final List<String> _fonts = [
    'System', 'NotoSansBengali', 'Arial', 'ComicSans', 'TimesNewRoman', 
    'Trebuchet', 'Verdana', 'Tahoma', 'Impact', 'Garamond', 
    'CooperBlack', 'Rockwell', 'Kalpurush', 'SolaimanLipi', 
    'AmarBangla', 'BenSenHandwriting', 'BanglaAkademi', 
    'ShorifBongobondhu', 'Aranya', 'Sucharita', 'Akkhor', 'SrabonSajib'
  ];

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.existingNote?.title ?? '');
    _contentController = TextEditingController(text: widget.existingNote?.content ?? '');
    _selectedColor = widget.existingNote?.colorHex ?? '#FFFFFF';
    _lastModified = widget.existingNote?.dateModified ?? DateTime.now();
    _isPinned = widget.existingNote?.isPinned ?? false;
    _selectedFontFamily = widget.existingNote?.fontFamily;

    _contentController.addListener(_updateCounts);
    _updateCounts();
  }

  void _updateCounts() {
    final text = _contentController.text;
    setState(() {
      _charCount = text.length;
      _wordCount = text.trim().isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _undoController.dispose();
    super.dispose();
  }

  void _saveNote() {
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();

    if (title.isEmpty && content.isEmpty) {
      Navigator.pop(context);
      return;
    }

    final now = DateTime.now();
    final note = NoteModel(
      id: widget.existingNote?.id ?? const Uuid().v4(),
      title: title,
      content: content,
      dateCreated: widget.existingNote?.dateCreated ?? now,
      dateModified: now,
      colorHex: _selectedColor,
      isPinned: _isPinned,
      fontFamily: _selectedFontFamily,
    );

    ref.read(notesProvider.notifier).addOrUpdateNote(note);
    Navigator.pop(context);
  }

  Color _hexToColor(BuildContext context, String hexString) {
    if (hexString.toUpperCase() == '#FFFFFF') {
      return Theme.of(context).brightness == Brightness.dark 
          ? const Color(0xFF0F172A) // Dark background
          : Colors.white;
    }
    final buffer = StringBuffer();
    if (hexString.length == 6 || hexString.length == 7) buffer.write('ff');
    buffer.write(hexString.replaceFirst('#', ''));
    return Color(int.parse(buffer.toString(), radix: 16));
  }

  void _showColorPicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Choose Background Color', 
                style: TextStyle(
                  fontSize: 18, 
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 200,
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 5,
                    crossAxisSpacing: 15,
                    mainAxisSpacing: 15,
                  ),
                  itemCount: _colors.length,
                  itemBuilder: (context, index) {
                    final colorHex = _colors[index];
                    final isSelected = _selectedColor == colorHex;
                    final color = _hexToColor(context, colorHex);
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _selectedColor = colorHex;
                        });
                        Navigator.pop(context);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected 
                              ? (color.computeLuminance() > 0.5 ? Colors.black87 : Colors.white)
                              : Colors.grey.withValues(alpha: 0.3),
                            width: isSelected ? 3 : 1,
                          ),
                          boxShadow: [
                            if (isSelected)
                              BoxShadow(
                                color: color.withValues(alpha: 0.4),
                                blurRadius: 8,
                                spreadRadius: 2,
                              )
                          ],
                        ),
                        child: isSelected 
                          ? Icon(
                              Icons.check, 
                              color: color.computeLuminance() > 0.5 ? Colors.black87 : Colors.white,
                              size: 20,
                            ) 
                          : null,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showFontPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.6,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Material(
            color: Colors.transparent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Choose Font', 
                  style: TextStyle(
                    fontSize: 18, 
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 20),
                Expanded(
                  child: ListView.builder(
                  itemCount: _fonts.length,
                  itemBuilder: (context, index) {
                    final font = _fonts[index];
                    final isSelected = (_selectedFontFamily == null && font == 'System') || _selectedFontFamily == font;
                    return ListTile(
                      title: Text(
                        font,
                        style: TextStyle(
                          fontFamily: font == 'System' ? null : font,
                          fontSize: 18,
                          color: Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87,
                        ),
                      ),
                      trailing: isSelected ? Icon(Icons.check, color: AppTheme.primaryColor) : null,
                      onTap: () {
                        setState(() {
                          _selectedFontFamily = font == 'System' ? null : font;
                        });
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
              ),
            ],
            ),
          ),
        );
      },
    );
  }

  void _insertText(String textToInsert) {
    final int cursorPos = _contentController.selection.base.offset;
    if (cursorPos < 0) {
      _contentController.text += textToInsert;
    } else {
      final String text = _contentController.text;
      final String newText = text.substring(0, cursorPos) + textToInsert + text.substring(cursorPos);
      _contentController.value = _contentController.value.copyWith(
        text: newText,
        selection: TextSelection.collapsed(offset: cursorPos + textToInsert.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = _hexToColor(context, _selectedColor);
    final isDarkColor = bgColor.computeLuminance() < 0.5;
    
    // If the selected color is very dark, text should be white, else black
    final textColor = isDarkColor ? Colors.white : const Color(0xFF1E293B);
    final hintColor = isDarkColor ? Colors.white54 : Colors.black45;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _saveNote();
      },
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: isDarkColor ? Brightness.light : Brightness.dark,
            statusBarBrightness: isDarkColor ? Brightness.dark : Brightness.light,
          ),
          leading: IconButton(
            icon: Icon(Icons.arrow_back_ios_new_rounded, color: textColor),
            onPressed: _saveNote,
          ),
          actions: [
            IconButton(
              icon: Icon(
                _isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined, 
                color: textColor
              ),
              tooltip: 'Pin Note',
              onPressed: () {
                setState(() => _isPinned = !_isPinned);
              },
            ),
            IconButton(
              icon: Icon(Icons.color_lens_rounded, color: textColor),
              tooltip: 'Change Color',
              onPressed: _showColorPicker,
            ),
            IconButton(
              icon: Icon(Icons.font_download_outlined, color: textColor),
              tooltip: 'Change Font',
              onPressed: _showFontPicker,
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: IconButton(
                icon: Icon(Icons.check_circle_rounded, color: textColor, size: 28),
                tooltip: 'Save',
                onPressed: _saveNote,
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _titleController,
                        style: TextStyle(
                          fontFamily: _selectedFontFamily,
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: textColor,
                          letterSpacing: -0.5,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Title',
                          hintStyle: TextStyle(
                            fontFamily: _selectedFontFamily,
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: hintColor,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        maxLines: null,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text(
                            'Last edited: ${DateFormat('MMM d, h:mm a').format(_lastModified)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: hintColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '$_wordCount words | $_charCount chars',
                            style: TextStyle(
                              fontSize: 12,
                              color: hintColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Expanded(
                        child: TextField(
                          controller: _contentController,
                          style: TextStyle(
                            fontFamily: _selectedFontFamily,
                            fontSize: 16,
                            height: 1.6,
                            color: textColor.withValues(alpha: 0.9),
                          ),
                          decoration: InputDecoration(
                            hintText: 'Start typing here...',
                            hintStyle: TextStyle(
                              fontFamily: _selectedFontFamily,
                              fontSize: 16,
                              color: hintColor,
                            ),
                            border: InputBorder.none,
                          ),
                          maxLines: null,
                          keyboardType: TextInputType.multiline,
                          undoController: _undoController,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Bottom Toolbar
              Container(
                padding: EdgeInsets.only(
                  left: 16, 
                  right: 16, 
                  bottom: MediaQuery.of(context).viewInsets.bottom > 0 ? 8 : 16,
                  top: 8
                ),
                decoration: BoxDecoration(
                  color: textColor.withValues(alpha: 0.05),
                  border: Border(top: BorderSide(color: textColor.withValues(alpha: 0.1))),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(Icons.check_box_outlined, color: textColor),
                      tooltip: 'Add Checkbox',
                      onPressed: () => _insertText('- [ ] '),
                    ),
                    IconButton(
                      icon: Icon(Icons.format_list_bulleted_rounded, color: textColor),
                      tooltip: 'Add Bullet',
                      onPressed: () => _insertText('• '),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(Icons.undo_rounded, color: textColor),
                      tooltip: 'Undo',
                      onPressed: () {
                        if (_undoController.value.canUndo) _undoController.undo();
                      },
                    ),
                    IconButton(
                      icon: Icon(Icons.redo_rounded, color: textColor),
                      tooltip: 'Redo',
                      onPressed: () {
                        if (_undoController.value.canRedo) _undoController.redo();
                      },
                    ),
                    IconButton(
                      icon: Icon(Icons.delete_sweep_rounded, color: textColor),
                      tooltip: 'Clear All',
                      onPressed: () {
                        _contentController.clear();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
