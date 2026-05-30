const _sentinel = Object();

enum BookFormat { txt, epub, web }

enum BookStatus { importing, ready, error }

class Book {
  final String id;
  final String title;
  final String author;
  final BookFormat format;
  final BookStatus status;
  final String storagePath;
  final String? coverImagePath;
  final int totalChapters;
  final int totalCharacters;
  final DateTime importedAt;
  final DateTime? lastReadAt;
  final String? groupId;

  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.format,
    required this.status,
    required this.storagePath,
    this.coverImagePath,
    this.totalChapters = 0,
    this.totalCharacters = 0,
    required this.importedAt,
    this.lastReadAt,
    this.groupId,
  });

  Book copyWith({
    String? id,
    String? title,
    String? author,
    BookFormat? format,
    BookStatus? status,
    String? storagePath,
    String? coverImagePath,
    int? totalChapters,
    int? totalCharacters,
    DateTime? importedAt,
    DateTime? lastReadAt,
    Object? groupId = _sentinel,
  }) =>
      Book(
        id: id ?? this.id,
        title: title ?? this.title,
        author: author ?? this.author,
        format: format ?? this.format,
        status: status ?? this.status,
        storagePath: storagePath ?? this.storagePath,
        coverImagePath: coverImagePath ?? this.coverImagePath,
        totalChapters: totalChapters ?? this.totalChapters,
        totalCharacters: totalCharacters ?? this.totalCharacters,
        importedAt: importedAt ?? this.importedAt,
        lastReadAt: lastReadAt ?? this.lastReadAt,
        groupId: groupId == _sentinel ? this.groupId : groupId as String?,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'author': author,
        'format': format.name,
        'status': status.name,
        'storage_path': storagePath,
        'cover_image_path': coverImagePath,
        'total_chapters': totalChapters,
        'total_characters': totalCharacters,
        'imported_at': importedAt.toIso8601String(),
        'last_read_at': lastReadAt?.toIso8601String(),
        'group_id': groupId,
      };

  factory Book.fromMap(Map<String, dynamic> map) => Book(
        id: map['id'] as String,
        title: map['title'] as String,
        author: map['author'] as String,
        format: BookFormat.values.byName(map['format'] as String),
        status: BookStatus.values.byName(map['status'] as String),
        storagePath: map['storage_path'] as String,
        coverImagePath: map['cover_image_path'] as String?,
        totalChapters: map['total_chapters'] as int? ?? 0,
        totalCharacters: map['total_characters'] as int? ?? 0,
        importedAt: DateTime.parse(map['imported_at'] as String),
        lastReadAt: map['last_read_at'] != null
            ? DateTime.parse(map['last_read_at'] as String)
            : null,
        groupId: map['group_id'] as String?,
      );
}
