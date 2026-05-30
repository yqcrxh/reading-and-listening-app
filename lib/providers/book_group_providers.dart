import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../data/database/dao/book_group_dao.dart';
import '../data/models/book_group.dart';
import 'book_providers.dart';

final bookGroupDaoProvider =
    Provider<BookGroupDao>((ref) => BookGroupDao());

final bookGroupProvider =
    AsyncNotifierProvider<BookGroupNotifier, List<BookGroup>>(
        BookGroupNotifier.new);

class BookGroupNotifier extends AsyncNotifier<List<BookGroup>> {
  static const _uuid = Uuid();

  @override
  Future<List<BookGroup>> build() async {
    final dao = ref.watch(bookGroupDaoProvider);
    return dao.getAll();
  }

  Future<BookGroup> createGroup(String name) async {
    final group = BookGroup(id: _uuid.v4(), name: name);
    await ref.read(bookGroupDaoProvider).insert(group);
    state = AsyncData([...state.valueOrNull ?? [], group]);
    return group;
  }

  Future<void> renameGroup(String id, String newName) async {
    await ref.read(bookGroupDaoProvider).rename(id, newName);
    state = AsyncData(
      (state.valueOrNull ?? [])
          .map((g) => g.id == id ? BookGroup(id: g.id, name: newName, sortOrder: g.sortOrder) : g)
          .toList(),
    );
  }

  Future<void> deleteGroup(String id) async {
    await ref.read(bookGroupDaoProvider).delete(id);
    state = AsyncData(
        (state.valueOrNull ?? []).where((g) => g.id != id).toList());
    // 刷新书单（被删分组内书籍移回未分组）
    ref.invalidate(bookListNotifierProvider);
  }

  Future<void> moveBook(String bookId, String? groupId) async {
    await ref.read(bookDaoProvider).setGroup(bookId, groupId);
    ref.invalidate(bookListNotifierProvider);
  }
}
