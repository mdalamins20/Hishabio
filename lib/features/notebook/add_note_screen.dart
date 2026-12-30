import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';
import 'dart:convert';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import '../../models/note_model.dart';
import '../../providers/notes_provider.dart';
import '../../providers/profile_manager.dart';
import '../../core/theme/app_theme.dart';

class AddNoteScreen extends ConsumerStatefulWidget {
  final NoteModel? existingNote;

  const AddNoteScreen({super.key, this.existingNote});

  @override
  ConsumerState<AddNoteScreen> createState() => _AddNoteScreenState();
}

class _AddNoteScreenState extends ConsumerState<AddNoteScreen> {
  late TextEditingController _titleController;
  late quill.QuillController _quillController;
  late String _selectedColor;
  late DateTime _lastModified;
  late bool _isPinned;
  late String? _selectedFontFamily;
  final FocusNode _editorFocusNode = FocusNode();
  final ScrollController _editorScrollController = ScrollController();
  bool _isClosing = false;
  late bool _isReadOnly;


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
    
    final existingContent = widget.existingNote?.content ?? '';
    quill.Document document;
    if (existingContent.isNotEmpty) {
      try {
        final decoded = jsonDecode(existingContent);
        if (decoded is List) {
          document = quill.Document.fromJson(decoded);
        } else {
          document = quill.Document()..insert(0, existingContent);
        }
      } catch (e) {
        document = quill.Document()..insert(0, existingContent);
      }
    } else {
      document = quill.Document();
    }
    
    _isReadOnly = ref.read(profileManagerProvider).activeProfile?.isReadOnlyViewer ?? false;
    _quillController = quill.QuillController(
      document: document,
      selection: const TextSelection.collapsed(offset: 0),
      readOnly: _isReadOnly,
    );

    _selectedColor = widget.existingNote?.colorHex ?? '#FFFFFF';
    _lastModified = widget.existingNote?.dateModified ?? DateTime.now();
    _isPinned = widget.existingNote?.isPinned ?? false;
    _selectedFontFamily = widget.existingNote?.fontFamily;

    final initialText = _quillController.document.toPlainText().trim();
    _charCount = initialText.length;
    _wordCount = initialText.isEmpty ? 0 : initialText.split(RegExp(r'\s+')).length;
    _quillController.addListener(_updateCounts);
  }

  void _updateCounts() {
    if (!mounted) return;
    final text = _quillController.document.toPlainText().trim();
    final newChars = text.length;
    final newWords = text.isEmpty ? 0 : text.split(RegExp(r'\s+')).length;
    if (newChars == _charCount && newWords == _wordCount) return;
    setState(() {
      _charCount = newChars;
      _wordCount = newWords;
    });
  }

  @override
  void dispose() {
    _quillController.removeListener(_updateCounts);
    _titleController.dispose();
    _quillController.dispose();
    _editorFocusNode.dispose();
    _editorScrollController.dispose();
    super.dispose();
  }

  void _saveNote() {
    if (_isClosing) return;
    _isClosing = true;

    if (!_isReadOnly) {
      final title = _titleController.text.trim();
      final plainText = _quillController.document.toPlainText().trim();
      if (title.isNotEmpty || plainText.isNotEmpty) {
        final content = jsonEncode(_quillController.document.toDelta().toJson());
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
      }
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Color _hexToColor(BuildContext context, String hexString) {
    final fallback = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF0F172A)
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
          actions: _isReadOnly
              ? const []
              : [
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
                        readOnly: _isReadOnly,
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
                        child: DefaultTextStyle(
                          style: TextStyle(
                            fontFamily: _selectedFontFamily,
                            fontSize: 16,
                            height: 1.6,
                            color: textColor.withValues(alpha: 0.9),
                          ),
                          child: quill.QuillEditor.basic(
                            controller: _quillController,
                            focusNode: _editorFocusNode,
                            scrollController: _editorScrollController,
                            config: const quill.QuillEditorConfig(
                              expands: true,
                              placeholder: 'Start typing here...',
                              padding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Bottom Toolbar (hidden for view-only shared profiles)
              if (!_isReadOnly)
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
                child: quill.QuillSimpleToolbar(
                  controller: _quillController,
                  config: quill.QuillSimpleToolbarConfig(
                    showFontFamily: false,
                    showFontSize: false,
                    showColorButton: false,
                    showBackgroundColorButton: false,
                    showClearFormat: true,
                    showAlignmentButtons: false,
                    showHeaderStyle: true,
                    showLink: true,
                    showQuote: true,
                    showStrikeThrough: true,
                    showInlineCode: false,
                    showListBullets: true,
                    showListNumbers: true,
                    showListCheck: true,
                    showIndent: false,
                    showSearchButton: false,
                    showSubscript: false,
                    showSuperscript: false,
                    buttonOptions: quill.QuillSimpleToolbarButtonOptions(
                      linkStyle: quill.QuillToolbarLinkStyleButtonOptions(
                        linkRegExp: RegExp(r'^.*$'),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
