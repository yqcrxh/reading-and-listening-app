import 'package:sqflite/sqflite.dart';
import '../app_database.dart';
import '../../models/app_settings.dart';

class AppSettingsDao {
  Future<AppSettings> get() async {
    final db = await AppDatabase.instance;
    final rows = await db.query('app_settings', where: 'id = 1');
    if (rows.isEmpty) return const AppSettings();
    return AppSettings.fromMap(rows.first);
  }

  Future<void> save(AppSettings settings) async {
    final db = await AppDatabase.instance;
    await db.insert(
      'app_settings',
      settings.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
