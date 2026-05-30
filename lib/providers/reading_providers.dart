import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/database/dao/chapter_dao.dart';
import '../data/database/dao/progress_dao.dart';
import '../data/models/book.dart';
import '../data/models/chapter.dart';
import '../data/models/reading_progress.dart';
import 'book_providers.dart';

final progressDaoProvider = Provider<ProgressDao>((ref) => ProgressDao());

// 当前打开的书籍
final currentBookProvider = StateProvider<Book?>((ref) => null);

// 阅读进度 Notifier
final readingProgressProvider =
    AsyncNotifierProviderFamily<ReadingProgressNotifier, ReadingProgress, String>(
  ReadingProgressNotifier.new,
);

class ReadingProgressNotifier
    extends FamilyAsyncNotifier<ReadingProgress, String> {
  @override
  Future<ReadingProgress> build(String bookId) async {
    final dao = ref.watch(progressDaoProvider);
    return await dao.getProgress(bookId) ??
        ReadingProgress.initial(bookId);
  }

  Future<void> saveProgress({
    int? chapterIndex,
    int? sentenceIndex,
    double? scrollOffset,
    double? globalProgress,
  }) async {
    final current = state.valueOrNull;
    if (current == null) return;

    final updated = current.copyWith(
      chapterIndex: chapterIndex ?? current.chapterIndex,
      sentenceIndex: sentenceIndex ?? current.sentenceIndex,
      scrollOffset: scrollOffset ?? current.scrollOffset,
      globalProgress: globalProgress ?? current.globalProgress,
      updatedAt: DateTime.now(),
    );
    state = AsyncData(updated);

    // 立即写库，不防抖，保证退出时数据不丢失
    final dao = ref.read(progressDaoProvider);
    await dao.upsert(updated);
  }
}

// 当前章节（懒加载，按需请求）
final currentChapterProvider =
    FutureProviderFamily<Chapter?, ({String bookId, int chapterIndex})>(
  (ref, args) async {
    final dao = ref.watch(chapterDaoProvider);
    return dao.getChapter(args.bookId, args.chapterIndex);
  },
);

// 书籍目录（章节列表，仅加载 title）
final bookTocProvider =
    FutureProviderFamily<List<Chapter>, String>((ref, bookId) async {
  final dao = ref.watch(chapterDaoProvider);
  return dao.getTocForBook(bookId);
});
