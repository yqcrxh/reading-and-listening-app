import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/models/book.dart';
import '../../../data/models/chapter.dart';
import '../../../providers/book_providers.dart';
import '../../../providers/reading_providers.dart';
import '../../../providers/tts_providers.dart';
import '../../../providers/app_settings_provider.dart';
import '../../../services/tts/tts_service.dart';
import '../../widgets/highlighted_text.dart' show HighlightedText, HighlightedTextState;
import '../../widgets/tts_mini_bar.dart';
import '../../widgets/listen_bottom_sheet.dart';
import '../toc/toc_screen.dart';

class ReaderScreen extends ConsumerStatefulWidget {
  final String bookId;

  const ReaderScreen({super.key, required this.bookId});

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  final ScrollController _scrollController = ScrollController();
  final _firstChapterKey = GlobalKey<HighlightedTextState>();
  late String _bookId;
  double _fontSize = 18.0;


  // 连续滚动：已加载的章节列表
  final List<Chapter> _loadedChapters = [];
  int _firstLoadedIndex = 0; // _loadedChapters[0] 的真实章节号
  bool _loadingNext = false;
  bool _loadingPrev = false;
  int _totalChapters = 0;

  // 多章模式下用于判断当前可见章节
  final Map<int, GlobalKey> _chapterHeaderKeys = {};

  // 当前"主章节"（用于进度保存/TTS）
  int get _currentChapterIndex => _firstLoadedIndex + _loadedChapters.length - 1;

  // 当前屏幕上可见的章节（用于顶部标题显示）
  int _visibleChapterArrayIdx = 0;

  // AppBar 默认隐藏，点击左/右边缘呼出或收起
  bool _showAppBar = false;
  void _toggleAppBar() => setState(() => _showAppBar = !_showAppBar);

  @override
  void initState() {
    super.initState();
    _bookId = widget.bookId;
    _scrollController.addListener(_onScroll);
    _restoreProgress();
  }

  Future<void> _restoreProgress() async {
    final progress = await ref.read(readingProgressProvider(_bookId).future);
    final chapterIndex = progress.chapterIndex;

    final dao = ref.read(chapterDaoProvider);
    _totalChapters = await dao.countByBook(_bookId);
    final chapter = await dao.getChapter(_bookId, chapterIndex);

    if (mounted && chapter != null) {
      setState(() {
        _firstLoadedIndex = chapterIndex;
        _loadedChapters.clear();
        _loadedChapters.add(chapter);
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_scrollController.hasClients) return;
          final maxExtent = _scrollController.position.maxScrollExtent;

          if (progress.scrollOffset > 0) {
            // 单章模式：直接恢复精确像素位置，最准确
            _scrollController.jumpTo(
                progress.scrollOffset.clamp(0.0, maxExtent));
          } else if (progress.sentenceIndex > 0) {
            // 多章模式（scrollOffset=0）：先尝试按句子 key 定位
            final scrolled = _firstChapterKey.currentState
                ?.scrollToSentence(progress.sentenceIndex, immediate: true);
            // 兜底：按句子比例估算
            if (scrolled != true && _loadedChapters.isNotEmpty) {
              final ch = _loadedChapters.first;
              if (ch.sentences.isNotEmpty && maxExtent > 0) {
                final fraction =
                    progress.sentenceIndex / ch.sentences.length;
                _scrollController
                    .jumpTo((fraction * maxExtent).clamp(0.0, maxExtent));
              }
            }
          }

          // 延迟 300ms 后再检查短章节，避免 rebuild 打断位置恢复
          Future.delayed(const Duration(milliseconds: 300), () {
            if (mounted) _checkShortChapter();
          });
        });
      });
    }
  }

  // 章节内容不足一屏时自动加载下一章
  void _checkShortChapter() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent < 600) {
      _loadNextChapter();
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;

    // 更新顶部可见章节标题
    _updateVisibleChapter();

    // 保存阅读进度
    if (_loadedChapters.length == 1) {
      // 单章模式：按滚动比例估算句子索引
      final chapter = _loadedChapters.first;
      final notifier = ref.read(readingProgressProvider(_bookId).notifier);
      if (chapter.sentences.isNotEmpty && pos.maxScrollExtent > 0) {
        final fraction = (pos.pixels / pos.maxScrollExtent).clamp(0.0, 1.0);
        final sentenceIdx =
            (fraction * (chapter.sentences.length - 1)).round();
        notifier.saveProgress(
            scrollOffset: pos.pixels, sentenceIndex: sentenceIdx);
      } else {
        notifier.saveProgress(scrollOffset: pos.pixels);
      }
    } else {
      // 多章模式：根据章节标题的屏幕位置判断当前可见章节
      _saveMultiChapterProgress();
    }

    // 接近底部时加载下一章
    if (!_loadingNext && pos.pixels >= pos.maxScrollExtent - 600) {
      _loadNextChapter();
    }

    // 接近顶部时加载上一章
    if (!_loadingPrev && pos.pixels <= 300 && _firstLoadedIndex > 0) {
      _loadPrevChapter();
    }
  }

  void _updateVisibleChapter() {
    if (_loadedChapters.length <= 1) {
      if (_visibleChapterArrayIdx != 0) setState(() => _visibleChapterArrayIdx = 0);
      return;
    }
    int idx = 0;
    for (var i = _loadedChapters.length - 1; i >= 0; i--) {
      final box = _chapterHeaderKeys[i]
          ?.currentContext
          ?.findRenderObject() as RenderBox?;
      if (box == null) continue;
      if (box.localToGlobal(Offset.zero).dy <= 120) {
        idx = i;
        break;
      }
    }
    if (idx != _visibleChapterArrayIdx) setState(() => _visibleChapterArrayIdx = idx);
  }

  // 根据章节标题在屏幕上的位置判断当前可见章节，并估算章内句子索引，保存进度
  void _saveMultiChapterProgress() {
    if (!_scrollController.hasClients) return;

    // 找最后一个已滚过顶部的章节标题 → 当前可见章节
    int visibleArrayIdx = 0;
    for (var i = _loadedChapters.length - 1; i >= 0; i--) {
      final box = _chapterHeaderKeys[i]
          ?.currentContext
          ?.findRenderObject() as RenderBox?;
      if (box == null) continue;
      if (box.localToGlobal(Offset.zero).dy <= 120) {
        visibleArrayIdx = i;
        break;
      }
    }

    final chapter = _loadedChapters[visibleArrayIdx];
    final chapterIndex = _firstLoadedIndex + visibleArrayIdx;

    // 估算在该章节内的句子索引
    int sentenceIdx = 0;
    if (chapter.sentences.isNotEmpty) {
      final headerBox = _chapterHeaderKeys[visibleArrayIdx]
          ?.currentContext
          ?.findRenderObject() as RenderBox?;
      if (headerBox != null) {
        final chapterTopInViewport = headerBox.localToGlobal(Offset.zero).dy;
        final scrolledPast = -chapterTopInViewport; // 正值 = 已滚过章节标题多少px

        // 下一章标题位置（若存在）确定本章高度
        double chapterHeight;
        if (visibleArrayIdx + 1 < _loadedChapters.length) {
          final nextBox = _chapterHeaderKeys[visibleArrayIdx + 1]
              ?.currentContext
              ?.findRenderObject() as RenderBox?;
          if (nextBox != null) {
            chapterHeight =
                nextBox.localToGlobal(Offset.zero).dy - chapterTopInViewport;
          } else {
            chapterHeight = _scrollController.position.viewportDimension * 3;
          }
        } else {
          // 最后一章：剩余可滚动距离 + 已滚过部分
          final remaining = _scrollController.position.maxScrollExtent -
              _scrollController.position.pixels;
          chapterHeight = scrolledPast + remaining;
        }
        if (chapterHeight > 0) {
          final fraction = (scrolledPast / chapterHeight).clamp(0.0, 1.0);
          sentenceIdx = (fraction * (chapter.sentences.length - 1)).round();
        }
      }
    }

    ref.read(readingProgressProvider(_bookId).notifier).saveProgress(
          chapterIndex: chapterIndex,
          sentenceIndex: sentenceIdx,
          scrollOffset: 0,
        );
  }

  Future<void> _loadNextChapter() async {
    final nextIndex = _firstLoadedIndex + _loadedChapters.length;
    if (nextIndex >= _totalChapters) return;
    _loadingNext = true;

    final dao = ref.read(chapterDaoProvider);
    _totalChapters = await dao.countByBook(_bookId);
    if (nextIndex < _totalChapters) {
      final chapter = await dao.getChapter(_bookId, nextIndex);
      if (chapter != null && mounted) {
        setState(() => _loadedChapters.add(chapter));
        // 不在此处保存进度，由 _onScroll 中的 _saveMultiChapterProgress 负责
        WidgetsBinding.instance.addPostFrameCallback((_) => _checkShortChapter());
      }
    }
    _loadingNext = false;
  }

  Future<void> _loadPrevChapter() async {
    if (_firstLoadedIndex <= 0) return;
    _loadingPrev = true;

    final prevIndex = _firstLoadedIndex - 1;
    final dao = ref.read(chapterDaoProvider);
    final chapter = await dao.getChapter(_bookId, prevIndex);
    if (chapter != null && mounted) {
      final oldMax = _scrollController.hasClients
          ? _scrollController.position.maxScrollExtent
          : 0.0;
      final oldPixels = _scrollController.hasClients
          ? _scrollController.position.pixels
          : 0.0;
      setState(() {
        _loadedChapters.insert(0, chapter);
        _firstLoadedIndex = prevIndex;
      });
      // 插入内容在顶部，补偿滚动偏移使视图不跳动
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          final newMax = _scrollController.position.maxScrollExtent;
          final insertedHeight = newMax - oldMax;
          _scrollController.jumpTo(
            (oldPixels + insertedHeight).clamp(0.0, newMax),
          );
        }
      });
    }
    _loadingPrev = false;
  }

  // 从目录跳转章节：重置加载列表
  void _goToChapter(int index) async {
    ref.read(ttsServiceProvider).stop();
    ref.read(readingProgressProvider(_bookId).notifier).saveProgress(
          chapterIndex: index,
          sentenceIndex: 0,
          scrollOffset: 0,
        );

    final dao = ref.read(chapterDaoProvider);
    final chapter = await dao.getChapter(_bookId, index);
    if (chapter != null && mounted) {
      setState(() {
        _firstLoadedIndex = index;
        _loadedChapters.clear();
        _loadedChapters.add(chapter);
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) _scrollController.jumpTo(0);
        _checkShortChapter();
      });
    }
  }

  void _openToc(Book book) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        minChildSize: 0.4,
        expand: false,
        builder: (_, ctrl) => TocScreen(
          bookId: _bookId,
          currentChapterIndex: _currentChapterIndex,
          onChapterSelected: _goToChapter,
        ),
      ),
    );
  }

  void _openListenSheet() {
    if (_loadedChapters.isEmpty) return;

    final playState = ref.read(ttsPlayStateProvider).valueOrNull;
    final isActive = playState == TtsPlayState.playing ||
        playState == TtsPlayState.paused;

    Chapter chapter;
    int startSentenceIndex;

    if (isActive) {
      // 听书中：用 TTS 当前位置
      final ttsRange = ref.read(currentSentenceIndexProvider).valueOrNull;
      if (ttsRange != null) {
        chapter = _loadedChapters.firstWhere(
          (c) => c.id == ttsRange.$1,
          orElse: () => _loadedChapters.last,
        );
        startSentenceIndex = ttsRange.$2;
      } else {
        chapter = _loadedChapters.last;
        startSentenceIndex = 0;
      }
    } else {
      // 非听书中：章节从进度读，但句子索引直接从当前滚动位置计算（不用DB旧值）
      final progress = ref.read(readingProgressProvider(_bookId)).valueOrNull;
      final currentIdx = progress?.chapterIndex ?? _firstLoadedIndex;
      chapter = _loadedChapters.firstWhere(
        (c) => c.index == currentIdx,
        orElse: () => _loadedChapters.last,
      );
      // 单章模式下直接从滚动位置估算，避免读到 TTS 停止时写入的旧 sentenceIndex
      if (_loadedChapters.length == 1 &&
          _scrollController.hasClients &&
          chapter.sentences.isNotEmpty) {
        final pos = _scrollController.position;
        if (pos.maxScrollExtent > 0) {
          final fraction = (pos.pixels / pos.maxScrollExtent).clamp(0.0, 1.0);
          startSentenceIndex =
              (fraction * (chapter.sentences.length - 1)).round();
        } else {
          startSentenceIndex = 0;
        }
      } else {
        // 多章模式：_saveMultiChapterProgress 已在滚动时持续更新，直接用
        startSentenceIndex = progress?.sentenceIndex ?? 0;
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ListenBottomSheet(
        chapter: chapter,
        startSentenceIndex: startSentenceIndex,
      ),
    );
  }

  Future<void> _autoAdvanceChapter(String finishedChapterId) async {
    final finishedChapter =
        _loadedChapters.where((c) => c.id == finishedChapterId).firstOrNull;
    if (finishedChapter == null) return;

    final nextIndex = finishedChapter.index + 1;
    if (nextIndex >= _totalChapters) return; // 全书读完

    // 确保下一章已加载
    Chapter? nextChapter =
        _loadedChapters.where((c) => c.index == nextIndex).firstOrNull;
    if (nextChapter == null) {
      final dao = ref.read(chapterDaoProvider);
      nextChapter = await dao.getChapter(_bookId, nextIndex);
      if (nextChapter == null || !mounted) return;
      setState(() => _loadedChapters.add(nextChapter!));
      await Future.delayed(const Duration(milliseconds: 150));
    }

    if (!mounted) return;
    final config = ref.read(ttsConfigProvider).valueOrNull;
    if (config == null) return;

    ref.read(ttsServiceProvider).speakFrom(
          chapterId: nextChapter.id,
          sentences: nextChapter.sentences,
          startIndex: 0,
          config: config,
        );
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(currentBookProvider);
    if (book == null) {
      return const Scaffold(body: Center(child: Text('书籍未找到')));
    }

    final bgColorInt =
        ref.watch(appSettingsProvider).valueOrNull?.readerBgColor ?? 0;
    final playStateAsync = ref.watch(ttsPlayStateProvider);
    final isPlaying = playStateAsync.valueOrNull == TtsPlayState.playing ||
        playStateAsync.valueOrNull == TtsPlayState.paused;

    // 章节自然朗读完毕 → 自动接下一章
    ref.listen(chapterCompletedProvider, (_, next) {
      final chapterId = next.valueOrNull;
      if (chapterId != null) _autoAdvanceChapter(chapterId);
    });

    // TTS 推进时同步进度（同时保存章节索引和句子索引）
    ref.listen(currentSentenceIndexProvider, (_, next) {
      final range = next.valueOrNull;
      if (range != null) {
        final ttsChapter =
            _loadedChapters.where((c) => c.id == range.$1).firstOrNull;
        final notifier = ref.read(readingProgressProvider(_bookId).notifier);
        if (ttsChapter != null) {
          notifier.saveProgress(
              chapterIndex: ttsChapter.index, sentenceIndex: range.$2);
        } else {
          notifier.saveProgress(sentenceIndex: range.$2);
        }
      }
    });

    final bgColor = bgColorInt != 0
        ? Color(bgColorInt)
        : Theme.of(context).colorScheme.surface;
    final statusBarH = MediaQuery.of(context).padding.top;

    // 当前可见章节
    final visibleCh = _loadedChapters.isEmpty
        ? null
        : _loadedChapters[
            _visibleChapterArrayIdx.clamp(0, _loadedChapters.length - 1)];

    // 滚动内容 sliver 列表（提取出来供 Stack 内复用）
    final contentSlivers = <Widget>[
      for (var i = 0; i < _loadedChapters.length; i++) ...[
        SliverToBoxAdapter(
          child: Padding(
            key: _chapterHeaderKeys.putIfAbsent(i, () => GlobalKey()),
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            child: Text(
              _loadedChapters[i].title,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: HighlightedText(
            key: i == 0 ? _firstChapterKey : null,
            chapter: _loadedChapters[i],
            scrollController: _scrollController,
            fontSize: _fontSize,
          ),
        ),
      ],
      SliverToBoxAdapter(
        child: _firstLoadedIndex + _loadedChapters.length >= _totalChapters
            ? const Padding(
                padding: EdgeInsets.all(32),
                child: Center(
                    child:
                        Text('全书完', style: TextStyle(color: Colors.grey))),
              )
            : _loadingNext
                ? const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : const SizedBox(height: 80),
      ),
    ];

    return Scaffold(
      backgroundColor: bgColor,
      body: Stack(
        children: [
          // ── 主体内容层 ──
          Column(
            children: [
              // 章节标题栏（常驻，含状态栏高度）
              Container(
                width: double.infinity,
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withOpacity(0.6),
                padding: EdgeInsets.only(
                  top: statusBarH + 5,
                  bottom: 5,
                  left: 16,
                  right: 16,
                ),
                child: Text(
                  visibleCh == null
                      ? ''
                      : '第 ${visibleCh.index + 1} 章  ${visibleCh.title}',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              // 正文滚动区 + 左右边缘点击唤出 AppBar
              Expanded(
                child: _loadedChapters.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : Stack(
                        children: [
                          CustomScrollView(
                            controller: _scrollController,
                            slivers: contentSlivers,
                          ),
                          // 左边缘：点击呼出/收起 AppBar
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            width: 56,
                            child: GestureDetector(
                              onTap: _toggleAppBar,
                              behavior: HitTestBehavior.translucent,
                            ),
                          ),
                          // 右边缘：点击呼出/收起 AppBar
                          Positioned(
                            right: 0,
                            top: 0,
                            bottom: 0,
                            width: 56,
                            child: GestureDetector(
                              onTap: _toggleAppBar,
                              behavior: HitTestBehavior.translucent,
                            ),
                          ),
                        ],
                      ),
              ),
              const TtsMiniBar(),
            ],
          ),

          // ── AppBar 浮层（从顶部滑入，盖住章节标题栏）──
          IgnorePointer(
            ignoring: !_showAppBar,
            child: AnimatedSlide(
              offset: _showAppBar ? Offset.zero : const Offset(0, -1),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeInOut,
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                elevation: 4,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(height: statusBarH),
                    SizedBox(
                      height: kToolbarHeight,
                      child: Row(
                        children: [
                          BackButton(),
                          Expanded(
                            child: Text(
                              book.title,
                              style: const TextStyle(fontSize: 16),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.format_list_bulleted),
                            onPressed: () => _openToc(book),
                            tooltip: '目录',
                          ),
                          Stack(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.headphones_outlined),
                                onPressed: _openListenSheet,
                                tooltip: '听书',
                              ),
                              if (isPlaying)
                                Positioned(
                                  right: 8,
                                  top: 8,
                                  child: Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(Icons.text_fields),
                            onPressed: _showFontSizeDialog,
                            tooltip: '字体大小',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showFontSizeDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('字体大小'),
        content: StatefulBuilder(
          builder: (context, setDialogState) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${_fontSize.round()}px'),
              Slider(
                value: _fontSize,
                min: 14,
                max: 28,
                divisions: 7,
                label: '${_fontSize.round()}px',
                onChanged: (v) {
                  setDialogState(() {});
                  setState(() => _fontSize = v);
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }
}
