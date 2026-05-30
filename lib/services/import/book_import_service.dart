import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../data/database/dao/book_dao.dart';
import '../../data/database/dao/chapter_dao.dart';
import '../../data/models/book.dart';
import '../../data/models/chapter.dart';
import 'txt_parser.dart';
import 'epub_parser.dart';

class BookImportService {
  final BookDao _bookDao;
  final ChapterDao _chapterDao;
  static const _uuid = Uuid();

  BookImportService(this._bookDao, this._chapterDao);

  Future<Book> importFromFile(String sourcePath) async {
    final ext = p.extension(sourcePath).toLowerCase();
    final bookId = _uuid.v4();

    // 复制文件到应用沙盒
    final destPath = await _copyToSandbox(sourcePath, bookId, ext);

    final bookTitle = p.basenameWithoutExtension(sourcePath);

    ParsedBook parsed;
    BookFormat format;

    if (ext == '.epub') {
      parsed = await EpubParser().parse(destPath);
      format = BookFormat.epub;
    } else {
      parsed = await TxtParser().parse(destPath, bookTitle);
      format = BookFormat.txt;
    }

    // 保存封面图片
    String? coverPath;
    if (parsed.coverImageBytes != null) {
      coverPath = await _saveCover(bookId, parsed.coverImageBytes!);
    }

    // 构建 Book 对象
    final book = Book(
      id: bookId,
      title: parsed.title,
      author: parsed.author,
      format: format,
      status: BookStatus.ready,
      storagePath: destPath,
      coverImagePath: coverPath,
      totalChapters: parsed.chapters.length,
      totalCharacters: parsed.chapters
          .fold(0, (sum, c) => sum + c.content.length),
      importedAt: DateTime.now(),
    );

    // 更新章节的 bookId（解析时用占位符）
    final chapters = parsed.chapters
        .map((c) => c.copyWith(bookId: bookId))
        .toList();

    await _bookDao.insert(book);
    await _chapterDao.insertAll(chapters);

    return book;
  }

  Future<String> _copyToSandbox(
      String sourcePath, String bookId, String ext) async {
    final appDir = await getApplicationDocumentsDirectory();
    final booksDir = Directory(p.join(appDir.path, 'books'));
    if (!booksDir.existsSync()) booksDir.createSync(recursive: true);
    final destPath = p.join(booksDir.path, '$bookId$ext');
    await File(sourcePath).copy(destPath);
    return destPath;
  }

  Future<String> _saveCover(String bookId, List<int> bytes) async {
    final appDir = await getApplicationDocumentsDirectory();
    final coversDir = Directory(p.join(appDir.path, 'covers'));
    if (!coversDir.existsSync()) coversDir.createSync(recursive: true);
    final coverPath = p.join(coversDir.path, '$bookId.jpg');
    await File(coverPath).writeAsBytes(bytes);
    return coverPath;
  }

  Future<void> deleteBook(String bookId, String storagePath) async {
    await _bookDao.delete(bookId);
    // 删除文件
    final file = File(storagePath);
    if (file.existsSync()) await file.delete();
  }
}
