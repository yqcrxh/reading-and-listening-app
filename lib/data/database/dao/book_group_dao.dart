import 'package:sqflite/sqflite.dart';
import '../app_database.dart';
import '../../models/book_group.dart';

class BookGroupDao {
  Future<List<BookGroup>> getAll() async {
    final db = await AppDatabase.instance;
    final rows = await db.query('book_groups', orderBy: 'sort_order ASC, name ASC');
    return rows.map(BookGroup.fromMap).toList();
  }

  Future<void> insert(BookGroup group) async {
    final db = await AppDatabase.instance;
    await db.insert('book_groups', group.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> rename(String id, String newName) async {
    final db = await AppDatabase.instance;
    await db.update('book_groups', {'name': newName},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> delete(String id) async {
    final db = await AppDatabase.instance;
    // 删除分组时，将该分组内书籍移回未分组
    await db.update('books', {'group_id': null},
        where: 'group_id = ?', whereArgs: [id]);
    await db.delete('book_groups', where: 'id = ?', whereArgs: [id]);
  }
}
