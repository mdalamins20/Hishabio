import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

part 'note_model.g.dart';

@HiveType(typeId: 7)
class NoteModel extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String title;

  @HiveField(2)
  final String content;

  @HiveField(3)
  final DateTime dateCreated;

  @HiveField(4)
  final DateTime dateModified;

  @HiveField(5)
  final String colorHex;

  @HiveField(6)
  final bool isPinned;

  @HiveField(7)
  final String? fontFamily;

  NoteModel({
    String? id,
    this.title = '',
    this.content = '',
    DateTime? dateCreated,
    DateTime? dateModified,
    this.colorHex = '#FFFFFF',
    this.isPinned = false,
    this.fontFamily,
  })  : id = id ?? const Uuid().v4(),
        dateCreated = dateCreated ?? DateTime.now(),
        dateModified = dateModified ?? DateTime.now();

  NoteModel copyWith({
    String? id,
    String? title,
    String? content,
    DateTime? dateCreated,
    DateTime? dateModified,
    String? colorHex,
    bool? isPinned,
    String? fontFamily,
  }) {
    return NoteModel(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      dateCreated: dateCreated ?? this.dateCreated,
      dateModified: dateModified ?? this.dateModified,
      colorHex: colorHex ?? this.colorHex,
      isPinned: isPinned ?? this.isPinned,
      fontFamily: fontFamily ?? this.fontFamily,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'content': content,
      'dateCreated': dateCreated.toIso8601String(),
      'dateModified': dateModified.toIso8601String(),
      'colorHex': colorHex,
      'isPinned': isPinned,
      'fontFamily': fontFamily,
    };
  }

  factory NoteModel.fromJson(Map<String, dynamic> json) {
    return NoteModel(
      id: json['id']?.toString(),
      title: json['title'] ?? '',
      content: json['content'] ?? '',
      dateCreated: json['dateCreated'] != null ? DateTime.parse(json['dateCreated']) : DateTime.now(),
      dateModified: json['dateModified'] != null ? DateTime.parse(json['dateModified']) : DateTime.now(),
      colorHex: json['colorHex'] ?? '#FFFFFF',
      isPinned: json['isPinned'] ?? false,
      fontFamily: json['fontFamily'],
    );
  }
}
