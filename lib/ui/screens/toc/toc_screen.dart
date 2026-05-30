import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../providers/reading_providers.dart';

const _segmentSize = 100; // 每段显示多少章

class TocScreen extends ConsumerStatefulWidget {
  final String bookId;
  final int currentChapterIndex;
  final void Function(int chapterIndex) onChapterSelected;

  const TocScreen({
    super.key,
    required this.bookId,
    required this.currentChapterIndex,
    required this.onChapterSelected,
  });

  @override
  ConsumerState<TocScreen> createState() => _TocScreenState();
}

class _TocScreenState extends ConsumerState<TocScreen> {
  int? _selectedSegment; // null = 显示段列表，非null = 显示该段章节

  @override
  Widget build(BuildContext context) {
    final tocAsync = ref.watch(bookTocProvider(widget.bookId));

    return Scaffold(
      appBar: AppBar(
        title: _selectedSegment == null
            ? const Text('目录')
            : Text('第 ${_selectedSegment! * _segmentSize + 1} - '
                '${(_selectedSegment! + 1) * _segmentSize} 章'),
        automaticallyImplyLeading: false,
        leading: _selectedSegment != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => _selectedSegment = null),
              )
            : null,
        actions: [
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      body: tocAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (chapters) {
          // 章节数 ≤ 100 时直接显示，不分段
          if (chapters.length <= _segmentSize) {
            return _buildChapterList(context, chapters);
          }

          // 分段模式
          if (_selectedSegment == null) {
            // 显示段列表
            final segCount = (chapters.length / _segmentSize).ceil();
            return ListView.builder(
              itemCount: segCount,
              itemBuilder: (context, i) {
                final start = i * _segmentSize;
                final end = ((i + 1) * _segmentSize).clamp(0, chapters.length);
                final hasCurrent = widget.currentChapterIndex >= start &&
                    widget.currentChapterIndex < end;
                return ListTile(
                  leading: hasCurrent
                      ? Icon(Icons.bookmark,
                          color: Theme.of(context).colorScheme.primary,
                          size: 18)
                      : Icon(Icons.list,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withOpacity(0.4),
                          size: 18),
                  title: Text(
                    '第 ${start + 1} - $end 章',
                    style: hasCurrent
                        ? TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w600)
                        : null,
                  ),
                  subtitle: Text('共 ${end - start} 章'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => setState(() => _selectedSegment = i),
                );
              },
            );
          }

          // 显示选定段的章节列表
          final start = _selectedSegment! * _segmentSize;
          final end =
              ((_selectedSegment! + 1) * _segmentSize).clamp(0, chapters.length);
          return _buildChapterList(context, chapters.sublist(start, end));
        },
      ),
    );
  }

  Widget _buildChapterList(BuildContext context, List chapters) {
    return ListView.builder(
      itemCount: chapters.length,
      itemBuilder: (context, index) {
        final chapter = chapters[index];
        final isCurrent = chapter.index == widget.currentChapterIndex;
        return ListTile(
          title: Text(
            chapter.title,
            style: isCurrent
                ? TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  )
                : null,
          ),
          leading: isCurrent
              ? Icon(Icons.bookmark,
                  color: Theme.of(context).colorScheme.primary, size: 18)
              : Text(
                  '${chapter.index + 1}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withOpacity(0.4),
                      ),
                ),
          onTap: () {
            Navigator.pop(context);
            widget.onChapterSelected(chapter.index);
          },
        );
      },
    );
  }
}
