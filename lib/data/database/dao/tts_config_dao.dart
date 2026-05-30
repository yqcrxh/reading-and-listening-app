import 'package:sqflite/sqflite.dart';
import '../../models/tts_config.dart';
import '../app_database.dart';

class TtsConfigDao {
  Future<Database> get _db => AppDatabase.instance;

  Future<TtsConfig> get() async {
    final db = await _db;
    final maps =
        await db.query('tts_config', where: 'id = ?', whereArgs: [1], limit: 1);
    if (maps.isEmpty) return const TtsConfig();
    return TtsConfig.fromMap(maps.first);
  }

  Future<void> save(TtsConfig config) async {
    final db = await _db;
    await db.insert(
      'tts_config',
      config.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
