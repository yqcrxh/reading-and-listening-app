class ReadingProgress {
  final String bookId;
  final int chapterIndex;
  final int sentenceIndex;
  final double scrollOffset;
  final double globalProgress;
  final DateTime updatedAt;

  const ReadingProgress({
    required this.bookId,
    required this.chapterIndex,
    required this.sentenceIndex,
    required this.scrollOffset,
    required this.globalProgress,
    required this.updatedAt,
  });

  ReadingProgress copyWith({
    String? bookId,
    int? chapterIndex,
    int? sentenceIndex,
    double? scrollOffset,
    double? globalProgress,
    DateTime? updatedAt,
  }) =>
      ReadingProgress(
        bookId: bookId ?? this.bookId,
        chapterIndex: chapterIndex ?? this.chapterIndex,
        sentenceIndex: sentenceIndex ?? this.sentenceIndex,
        scrollOffset: scrollOffset ?? this.scrollOffset,
        globalProgress: globalProgress ?? this.globalProgress,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toMap() => {
        'book_id': bookId,
        'chapter_index': chapterIndex,
        'sentence_index': sentenceIndex,
        'scroll_offset': scrollOffset,
        'global_progress': globalProgress,
        'updated_at': updatedAt.toIso8601String(),
      };

  factory ReadingProgress.fromMap(Map<String, dynamic> map) => ReadingProgress(
        bookId: map['book_id'] as String,
        chapterIndex: map['chapter_index'] as int,
        sentenceIndex: map['sentence_index'] as int,
        scrollOffset: (map['scroll_offset'] as num?)?.toDouble() ?? 0.0,
        globalProgress: (map['global_progress'] as num?)?.toDouble() ?? 0.0,
        updatedAt: DateTime.parse(map['updated_at'] as String),
      );

  factory ReadingProgress.initial(String bookId) => ReadingProgress(
        bookId: bookId,
        chapterIndex: 0,
        sentenceIndex: 0,
        scrollOffset: 0,
        globalProgress: 0,
        updatedAt: DateTime.now(),
      );
}
