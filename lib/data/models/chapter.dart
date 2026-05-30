import 'sentence_segment.dart';

class Chapter {
  final String id;
  final String bookId;
  final int index;
  final String title;
  final String content;
  final int charOffset;
  final List<SentenceSegment> sentences;

  const Chapter({
    required this.id,
    required this.bookId,
    required this.index,
    required this.title,
    required this.content,
    required this.charOffset,
    this.sentences = const [],
  });

  Chapter copyWith({
    String? id,
    String? bookId,
    int? index,
    String? title,
    String? content,
    int? charOffset,
    List<SentenceSegment>? sentences,
  }) =>
      Chapter(
        id: id ?? this.id,
        bookId: bookId ?? this.bookId,
        index: index ?? this.index,
        title: title ?? this.title,
        content: content ?? this.content,
        charOffset: charOffset ?? this.charOffset,
        sentences: sentences ?? this.sentences,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'book_id': bookId,
        'chapter_index': index,
        'title': title,
        'content': content,
        'char_offset': charOffset,
        'sentences_json': sentences.isEmpty
            ? null
            : SentenceSegment.encodeList(sentences),
      };

  factory Chapter.fromMap(Map<String, dynamic> map) => Chapter(
        id: map['id'] as String,
        bookId: map['book_id'] as String,
        index: map['chapter_index'] as int,
        title: map['title'] as String,
        content: map['content'] as String,
        charOffset: map['char_offset'] as int? ?? 0,
        sentences: map['sentences_json'] != null
            ? SentenceSegment.decodeList(map['sentences_json'] as String)
            : const [],
      );
}
