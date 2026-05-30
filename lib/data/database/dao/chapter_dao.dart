import 'package:sqflite/sqflite.dart';
import '../../models/chapter.dart';
import '../app_database.dart';

class ChapterDao {
  Future<Database> get _db => AppDatabase.instance;

  Future<void> insertAll(List<Chapter> chapters) async {
    final db = await _db;
    final batch = db.batch();
    for (final chapter in chapters) {
      batch.insert(
        'chapters',
        chapter.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<Chapter?> getChapter(String bookId, int chapterIndex) async {
    final db = await _db;
    final maps = await db.query(
      'chapters',
      where: 'book_id = ? AND chapter_index = ?',
      whereArgs: [bookId, chapterIndex],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return Chapter.fromMap(maps.first);
  }

  Future<List<Chapter>> getTocForBook(String bookId) async {
    final db = await _db;
    // 目录只需要 id, title, index，不加载 content 和 sentences
    final maps = await db.query(
      'chapters',
      columns: ['id', 'book_id', 'chapter_index', 'title', 'char_offset'],
      where: 'book_id = ?',
      whereArgs: [bookId],
      orderBy: 'chapter_index ASC',
    );
    return maps
        .map((m) => Chapter(
              id: m['id'] as String,
              bookId: m['book_id'] as String,
              index: m['chapter_index'] as int,
              title: m['title'] as String,
              content: '',
              charOffset: m['char_offset'] as int? ?? 0,
            ))
        .toList();
  }

  Future<int> countByBook(String bookId) async {
    final db = await _db;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as cnt FROM chapters WHERE book_id = ?',
      [bookId],
    );
    return result.first['cnt'] as int;
  }

  Future<void> deleteByBook(String bookId) async {
    final db = await _db;
    await db.delete('chapters', where: 'book_id = ?', whereArgs: [bookId]);
  }
}
