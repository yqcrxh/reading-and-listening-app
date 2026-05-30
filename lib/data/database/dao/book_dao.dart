import 'package:sqflite/sqflite.dart';
import '../../models/book.dart';
import '../app_database.dart';

class BookDao {
  Future<Database> get _db => AppDatabase.instance;

  Future<void> insert(Book book) async {
    final db = await _db;
    await db.insert(
      'books',
      book.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> update(Book book) async {
    final db = await _db;
    await db.update(
      'books',
      book.toMap(),
      where: 'id = ?',
      whereArgs: [book.id],
    );
  }

  Future<void> delete(String id) async {
    final db = await _db;
    await db.delete('books', where: 'id = ?', whereArgs: [id]);
  }

  Future<Book?> getById(String id) async {
    final db = await _db;
    final maps =
        await db.query('books', where: 'id = ?', whereArgs: [id], limit: 1);
    if (maps.isEmpty) return null;
    return Book.fromMap(maps.first);
  }

  Future<List<Book>> getAll() async {
    final db = await _db;
    final maps =
        await db.query('books', orderBy: 'last_read_at DESC, imported_at DESC');
    return maps.map(Book.fromMap).toList();
  }

  Future<void> updateLastReadAt(String id) async {
    final db = await _db;
    await db.update(
      'books',
      {'last_read_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> setGroup(String bookId, String? groupId) async {
    final db = await _db;
    await db.update(
      'books',
      {'group_id': groupId},
      where: 'id = ?',
      whereArgs: [bookId],
    );
  }

  Future<List<Book>> getByGroup(String? groupId) async {
    final db = await _db;
    final maps = groupId == null
        ? await db.query('books',
            where: 'group_id IS NULL',
            orderBy: 'last_read_at DESC, imported_at DESC')
        : await db.query('books',
            where: 'group_id = ?',
            whereArgs: [groupId],
            orderBy: 'last_read_at DESC, imported_at DESC');
    return maps.map(Book.fromMap).toList();
  }
}
