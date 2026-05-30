import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../data/models/book.dart';
import '../../../data/models/book_group.dart';
import '../../../providers/book_providers.dart';
import '../../../providers/reading_providers.dart';
import '../../../providers/book_group_providers.dart';

class ShelfScreen extends ConsumerStatefulWidget {
  const ShelfScreen({super.key});

  @override
  ConsumerState<ShelfScreen> createState() => _ShelfScreenState();
}

class _ShelfScreenState extends ConsumerState<ShelfScreen> {
  // null = 顶层（全部），非null = 进入了某个分组
  String? _currentGroupId;
  String? _currentGroupName;

  @override
  Widget build(BuildContext context) {
    final booksAsync = ref.watch(bookListNotifierProvider);
    final groupsAsync = ref.watch(bookGroupProvider);
    final groups = groupsAsync.valueOrNull ?? [];
    final allBooks = booksAsync.valueOrNull ?? [];

    // 当前视图的书籍
    final List<Book> books = _currentGroupId == null
        ? allBooks.where((b) => b.groupId == null).toList()
        : allBooks.where((b) => b.groupId == _currentGroupId).toList();

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        title: Text(_currentGroupName ?? '我的书架'),
        centerTitle: true,
        leading: _currentGroupId != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() {
                  _currentGroupId = null;
                  _currentGroupName = null;
                }),
              )
            : null,
        actions: [
          if (_currentGroupId == null)
            IconButton(
              icon: const Icon(Icons.create_new_folder_outlined),
              tooltip: '新建分组',
              onPressed: () => _createGroup(context),
            ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: booksAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (_) {
          final isEmpty = books.isEmpty && (_currentGroupId != null || groups.isEmpty);
          if (isEmpty) {
            return _EmptyShelf(
              onImport: _currentGroupId == null
                  ? () => _importBook(context, ref)
                  : null,
            );
          }

          return GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              childAspectRatio: 0.6,
              crossAxisSpacing: 12,
              mainAxisSpacing: 16,
            ),
            itemCount: (_currentGroupId == null ? groups.length : 0) + books.length,
            itemBuilder: (context, index) {
              // 顶层：先显示分组文件夹，再显示未分组书籍
              if (_currentGroupId == null && index < groups.length) {
                final group = groups[index];
                final groupBooks = allBooks.where((b) => b.groupId == group.id).toList();
                return _GroupCard(
                  group: group,
                  books: groupBooks,
                  onTap: () => setState(() {
                    _currentGroupId = group.id;
                    _currentGroupName = group.name;
                  }),
                  onRename: () => _renameGroup(context, group),
                  onDelete: () => _deleteGroup(context, group),
                );
              }
              final bookIndex = _currentGroupId == null
                  ? index - groups.length
                  : index;
              final book = books[bookIndex];
              return _BookCard(
                book: book,
                groups: groups,
                currentGroupId: _currentGroupId,
                onTap: () => _openBook(context, ref, book),
                onMoveToGroup: (groupId) =>
                    ref.read(bookGroupProvider.notifier).moveBook(book.id, groupId),
                onDelete: () => _deleteBook(context, ref, book),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _importBook(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('导入书籍'),
      ),
    );
  }

  Future<void> _importBook(BuildContext context, WidgetRef ref) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['txt', 'epub'],
    );
    if (result == null || result.files.single.path == null) return;
    final path = result.files.single.path!;
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(
      content: Text('正在导入，请稍候…'),
      duration: Duration(seconds: 60),
    ));
    try {
      await ref.read(bookListNotifierProvider.notifier).importBook(path);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(const SnackBar(content: Text('导入成功')));
    } catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text('导入失败：$e')));
    }
  }

  void _openBook(BuildContext context, WidgetRef ref, Book book) {
    ref.read(currentBookProvider.notifier).state = book;
    context.push('/reader/${book.id}');
  }

  Future<void> _deleteBook(BuildContext context, WidgetRef ref, Book book) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除书籍'),
        content: Text('确定删除《${book.title}》？此操作不可恢复。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('删除', style: TextStyle(color: Colors.red.shade400))),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(bookListNotifierProvider.notifier).deleteBook(book);
    }
  }

  Future<void> _createGroup(BuildContext context) async {
    final name = await _showNameDialog(context, title: '新建分组', hint: '分组名称');
    if (name != null && name.isNotEmpty) {
      await ref.read(bookGroupProvider.notifier).createGroup(name);
    }
  }

  Future<void> _renameGroup(BuildContext context, BookGroup group) async {
    final name = await _showNameDialog(context,
        title: '重命名分组', hint: '分组名称', initial: group.name);
    if (name != null && name.isNotEmpty) {
      await ref.read(bookGroupProvider.notifier).renameGroup(group.id, name);
    }
  }

  Future<void> _deleteGroup(BuildContext context, BookGroup group) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除分组'),
        content: Text('确定删除「${group.name}」？分组内书籍将移回未分组。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('删除', style: TextStyle(color: Colors.red.shade400))),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(bookGroupProvider.notifier).deleteGroup(group.id);
    }
  }

  Future<String?> _showNameDialog(BuildContext context,
      {required String title, required String hint, String initial = ''}) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(hintText: hint),
          autofocus: true,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('确定')),
        ],
      ),
    );
  }
}

// ──────────────────────────────────────────
// 分组文件夹卡片
// ──────────────────────────────────────────
class _GroupCard extends StatelessWidget {
  final BookGroup group;
  final List<Book> books;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  const _GroupCard({
    required this.group,
    required this.books,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: () => _showGroupMenu(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: _FolderCover(books: books),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            group.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          Text(
            '${books.length} 本',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5),
                ),
          ),
        ],
      ),
    );
  }

  void _showGroupMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('重命名'),
              onTap: () {
                Navigator.pop(context);
                onRename();
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: Colors.red.shade400),
              title: Text('删除分组',
                  style: TextStyle(color: Colors.red.shade400)),
              onTap: () {
                Navigator.pop(context);
                onDelete();
              },
            ),
          ],
        ),
      ),
    );
  }
}

// 文件夹封面（最多4本书拼贴）
class _FolderCover extends StatelessWidget {
  final List<Book> books;
  const _FolderCover({required this.books});

  @override
  Widget build(BuildContext context) {
    final covers = books.take(4).toList();
    if (covers.isEmpty) {
      return Container(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Icon(Icons.folder_outlined,
            size: 40,
            color: Theme.of(context).colorScheme.onPrimaryContainer),
      );
    }
    return Container(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: GridView.count(
        crossAxisCount: 2,
        physics: const NeverScrollableScrollPhysics(),
        children: List.generate(4, (i) {
          if (i >= covers.length) {
            return Container(
                color: Theme.of(context)
                    .colorScheme
                    .primaryContainer
                    .withOpacity(0.5));
          }
          final book = covers[i];
          if (book.coverImagePath != null) {
            final f = File(book.coverImagePath!);
            if (f.existsSync()) {
              return Image.file(f, fit: BoxFit.cover);
            }
          }
          return Container(
            color: Theme.of(context).colorScheme.secondaryContainer,
            alignment: Alignment.center,
            child: Text(
              book.title.characters.take(2).toString(),
              style: const TextStyle(fontSize: 12),
            ),
          );
        }),
      ),
    );
  }
}

// ──────────────────────────────────────────
// 书籍卡片
// ──────────────────────────────────────────
class _BookCard extends StatelessWidget {
  final Book book;
  final List<BookGroup> groups;
  final String? currentGroupId;
  final VoidCallback onTap;
  final void Function(String? groupId) onMoveToGroup;
  final VoidCallback onDelete;

  const _BookCard({
    required this.book,
    required this.groups,
    required this.currentGroupId,
    required this.onTap,
    required this.onMoveToGroup,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: () => _showBookMenu(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: _cover(context),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            book.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(fontWeight: FontWeight.w500),
          ),
          Text(
            book.author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5),
                ),
          ),
        ],
      ),
    );
  }

  Widget _cover(BuildContext context) {
    if (book.coverImagePath != null) {
      final file = File(book.coverImagePath!);
      if (file.existsSync()) {
        return Image.file(file,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _placeholder(context));
      }
    }
    return _placeholder(context);
  }

  Widget _placeholder(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.primaryContainer,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: Text(
        book.title.characters.take(4).toString(),
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 14,
          color: Theme.of(context).colorScheme.onPrimaryContainer,
        ),
      ),
    );
  }

  void _showBookMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (groups.isNotEmpty) ...[
              ListTile(
                leading: const Icon(Icons.drive_file_move_outlined),
                title: const Text('移入分组…'),
                onTap: () {
                  Navigator.pop(context);
                  _showGroupPicker(context);
                },
              ),
              if (book.groupId != null)
                ListTile(
                  leading: const Icon(Icons.folder_off_outlined),
                  title: const Text('移出分组'),
                  onTap: () {
                    Navigator.pop(context);
                    onMoveToGroup(null);
                  },
                ),
              const Divider(height: 1),
            ],
            ListTile(
              leading: Icon(Icons.delete_outline, color: Colors.red.shade400),
              title: Text('删除书籍',
                  style: TextStyle(color: Colors.red.shade400)),
              onTap: () {
                Navigator.pop(context);
                onDelete();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showGroupPicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text('选择分组',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            ),
            ...groups.map((g) => ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(g.name),
                  trailing: book.groupId == g.id
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () {
                    Navigator.pop(context);
                    onMoveToGroup(g.id);
                  },
                )),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _EmptyShelf extends StatelessWidget {
  final VoidCallback? onImport;
  const _EmptyShelf({this.onImport});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.menu_book_outlined,
              size: 80,
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.3)),
          const SizedBox(height: 16),
          Text('书架空空如也',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withOpacity(0.5))),
          if (onImport != null) ...[
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onImport,
              icon: const Icon(Icons.add),
              label: const Text('导入第一本书'),
            ),
          ],
        ],
      ),
    );
  }
}
