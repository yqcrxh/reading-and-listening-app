import 'dart:io';
import 'package:uuid/uuid.dart';
import '../../core/utils/chinese_sentence_splitter.dart';
import '../../data/models/book.dart';
import '../../data/models/chapter.dart';

class ParsedBook {
  final String title;
  final String author;
  final List<Chapter> chapters;
  final List<int>? coverImageBytes;

  const ParsedBook({
    required this.title,
    required this.author,
    required this.chapters,
    this.coverImageBytes,
  });
}

class TxtParser {
  static const _uuid = Uuid();

  // 常见章节标题正则：第X章、第X节、Chapter X、卷X 等，[^\n]* 匹配到行尾
  static final RegExp _chapterPattern = RegExp(
    r'^[\s　]*((第[零一二三四五六七八九十百千万\d]+[章节卷回集篇])|(Chapter\s+\d+)|(CHAPTER\s+\d+)|(序章|楔子|前言|后记|尾声|番外|终章))[^\n]*',
    multiLine: true,
  );

  Future<ParsedBook> parse(String filePath, String bookTitle) async {
    final file = File(filePath);
    final content = await file.readAsString();

    final title = bookTitle.isNotEmpty ? bookTitle : _extractTitle(content);
    final rawChapters = _splitChapters(content);

    final bookId = _uuid.v4();
    int globalOffset = 0;
    final chapters = <Chapter>[];

    for (int i = 0; i < rawChapters.length; i++) {
      final raw = rawChapters[i];
      final chapterContent = raw.content.trim();
      if (chapterContent.isEmpty) continue;

      final sentences = ChineseSentenceSplitter.split(chapterContent);
      chapters.add(Chapter(
        id: _uuid.v4(),
        bookId: bookId,
        index: chapters.length,
        title: raw.title,
        content: chapterContent,
        charOffset: globalOffset,
        sentences: sentences,
      ));
      globalOffset += chapterContent.length;
    }

    // 如果没有识别到章节，整个文件作为一章
    if (chapters.isEmpty) {
      final trimmed = content.trim();
      final sentences = ChineseSentenceSplitter.split(trimmed);
      chapters.add(Chapter(
        id: _uuid.v4(),
        bookId: bookId,
        index: 0,
        title: title,
        content: trimmed,
        charOffset: 0,
        sentences: sentences,
      ));
    }

    return ParsedBook(
      title: title,
      author: '未知作者',
      chapters: chapters,
    );
  }

  String _extractTitle(String content) {
    final firstLine = content.trimLeft().split('\n').first.trim();
    if (firstLine.length <= 30 && firstLine.isNotEmpty) return firstLine;
    return '未知书名';
  }

  List<_RawChapter> _splitChapters(String content) {
    final matches = _chapterPattern.allMatches(content).toList();
    if (matches.isEmpty) return [_RawChapter('全文', content)];

    final result = <_RawChapter>[];

    // 第一章之前的内容（前言/简介）
    if (matches.first.start > 0) {
      final preContent = content.substring(0, matches.first.start).trim();
      if (preContent.isNotEmpty) {
        result.add(_RawChapter('前言', preContent));
      }
    }

    for (int i = 0; i < matches.length; i++) {
      final match = matches[i];
      final end = i + 1 < matches.length ? matches[i + 1].start : content.length;
      final chapterTitle = content.substring(match.start, match.end).trim();
      final chapterContent = content.substring(match.end, end).trim();
      result.add(_RawChapter(chapterTitle, chapterContent));
    }

    return result;
  }
}

class _RawChapter {
  final String title;
  final String content;
  const _RawChapter(this.title, this.content);
}
