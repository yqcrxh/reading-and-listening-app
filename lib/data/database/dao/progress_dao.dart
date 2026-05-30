import 'package:sqflite/sqflite.dart';
import '../../models/reading_progress.dart';
import '../app_database.dart';

class ProgressDao {
  Future<Database> get _db => AppDatabase.instance;

  Future<ReadingProgress?> getProgress(String bookId) async {
    final db = await _db;
    final maps = await db.query(
      'reading_progress',
      where: 'book_id = ?',
      whereArgs: [bookId],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return ReadingProgress.fromMap(maps.first);
  }

  Future<void> upsert(ReadingProgress progress) async {
    final db = await _db;
    await db.insert(
      'reading_progress',
      progress.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> delete(String bookId) async {
    final db = await _db;
    await db.delete(
        'reading_progress', where: 'book_id = ?', whereArgs: [bookId]);
  }
}
