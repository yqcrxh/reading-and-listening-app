import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/database/dao/book_dao.dart';
import '../data/database/dao/chapter_dao.dart';
import '../data/models/book.dart';
import '../services/import/book_import_service.dart';

final bookDaoProvider = Provider<BookDao>((ref) => BookDao());
final chapterDaoProvider = Provider<ChapterDao>((ref) => ChapterDao());

final bookImportServiceProvider = Provider<BookImportService>((ref) {
  return BookImportService(
    ref.watch(bookDaoProvider),
    ref.watch(chapterDaoProvider),
  );
});

final bookListProvider = StreamProvider<List<Book>>((ref) {
  // 通过 AsyncNotifier 触发刷新
  return ref.watch(bookListNotifierProvider.notifier).stream;
});

final bookListNotifierProvider =
    AsyncNotifierProvider<BookListNotifier, List<Book>>(BookListNotifier.new);

class BookListNotifier extends AsyncNotifier<List<Book>> {
  late final _controller = _BooksStreamController();

  Stream<List<Book>> get stream => _controller.stream;

  @override
  Future<List<Book>> build() async {
    final dao = ref.watch(bookDaoProvider);
    final books = await dao.getAll();
    _controller.add(books);
    return books;
  }

  Future<Book> importBook(String filePath) async {
    final service = ref.read(bookImportServiceProvider);
    final book = await service.importFromFile(filePath);
    state = AsyncData([book, ...state.valueOrNull ?? []]);
    _controller.add(state.valueOrNull ?? []);
    return book;
  }

  Future<void> deleteBook(Book book) async {
    final service = ref.read(bookImportServiceProvider);
    await service.deleteBook(book.id, book.storagePath);
    final updated =
        (state.valueOrNull ?? []).where((b) => b.id != book.id).toList();
    state = AsyncData(updated);
    _controller.add(updated);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    final dao = ref.read(bookDaoProvider);
    final books = await dao.getAll();
    state = AsyncData(books);
    _controller.add(books);
  }
}

class _BooksStreamController {
  final _controller = StreamController<List<Book>>.broadcast();
  Stream<List<Book>> get stream => _controller.stream;
  void add(List<Book> books) => _controller.add(books);
}
