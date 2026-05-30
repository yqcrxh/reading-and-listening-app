import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class AppDatabase {
  static const _dbName = 'reading_app.db';
  static const _dbVersion = 3;
  static Database? _instance;

  static Future<Database> get instance async {
    _instance ??= await _init();
    return _instance!;
  }

  static Future<Database> _init() async {
    final dbPath = join(await getDatabasesPath(), _dbName);
    return openDatabase(
      dbPath,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE books (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        author TEXT NOT NULL,
        format TEXT NOT NULL,
        status TEXT NOT NULL,
        storage_path TEXT NOT NULL,
        cover_image_path TEXT,
        total_chapters INTEGER DEFAULT 0,
        total_characters INTEGER DEFAULT 0,
        imported_at TEXT NOT NULL,
        last_read_at TEXT,
        group_id TEXT REFERENCES book_groups(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE chapters (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL,
        chapter_index INTEGER NOT NULL,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        char_offset INTEGER DEFAULT 0,
        sentences_json TEXT,
        FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
        'CREATE INDEX idx_chapters_book_id ON chapters(book_id)');

    await db.execute('''
      CREATE TABLE reading_progress (
        book_id TEXT PRIMARY KEY,
        chapter_index INTEGER NOT NULL DEFAULT 0,
        sentence_index INTEGER NOT NULL DEFAULT 0,
        scroll_offset REAL DEFAULT 0.0,
        global_progress REAL DEFAULT 0.0,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE tts_config (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        engine TEXT NOT NULL DEFAULT 'systemTts',
        edge_tts_voice TEXT DEFAULT 'zh-CN-XiaoxiaoNeural',
        system_tts_locale TEXT DEFAULT 'zh-CN',
        rate REAL DEFAULT 1.0,
        pitch REAL DEFAULT 1.0,
        volume REAL DEFAULT 1.0,
        highlight_current_sentence INTEGER DEFAULT 1,
        auto_scroll_on_tts INTEGER DEFAULT 1,
        xfy_tts_voice TEXT DEFAULT 'xiaoyan',
        local_tts_speaker INTEGER DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE app_settings (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        theme_mode TEXT DEFAULT 'system',
        reader_bg_color INTEGER DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE book_groups (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        sort_order INTEGER DEFAULT 0
      )
    ''');
  }

  static Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS app_settings (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          theme_mode TEXT DEFAULT 'system',
          reader_bg_color INTEGER DEFAULT 0
        )
      ''');

      await db.execute('''
        CREATE TABLE IF NOT EXISTS book_groups (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          sort_order INTEGER DEFAULT 0
        )
      ''');

      // books 表加 group_id 列
      try {
        await db.execute('ALTER TABLE books ADD COLUMN group_id TEXT');
      } catch (_) {}
    }
    if (oldVersion < 3) {
      try {
        await db.execute(
            "ALTER TABLE tts_config ADD COLUMN xfy_tts_voice TEXT DEFAULT 'xiaoyan'");
      } catch (_) {}
      try {
        await db.execute(
            'ALTER TABLE tts_config ADD COLUMN local_tts_speaker INTEGER DEFAULT 0');
      } catch (_) {}
    }
  }

  static Future<void> close() async {
    await _instance?.close();
    _instance = null;
  }
}
