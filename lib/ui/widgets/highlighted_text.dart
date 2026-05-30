import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/chapter.dart';
import '../../data/models/sentence_segment.dart';
import '../../providers/tts_providers.dart';
import '../../services/tts/tts_service.dart';

class HighlightedText extends ConsumerStatefulWidget {
  final Chapter chapter;
  final ScrollController scrollController;
  final double fontSize;

  const HighlightedText({
    super.key,
    required this.chapter,
    required this.scrollController,
    this.fontSize = 18,
  });

  @override
  ConsumerState<HighlightedText> createState() => HighlightedTextState();
}

class HighlightedTextState extends ConsumerState<HighlightedText> {
  // paragraph index → GlobalKey (scroll target)
  final Map<int, GlobalKey> _paraKeys = {};
  // sentence index → paragraph index
  final Map<int, int> _sentenceParaMap = {};
  // sentence index → tap recognizer (must be disposed)
  final Map<int, TapGestureRecognizer> _recognizers = {};

  List<List<SentenceSegment>> _paragraphs = [];
  String _highlightChapterId = '';
  int _highlightStart = -1;
  int _highlightEnd = -1;

  @override
  void initState() {
    super.initState();
    _rebuild();
  }

  @override
  void didUpdateWidget(HighlightedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chapter.id != widget.chapter.id) {
      _disposeRecognizers();
      _paraKeys.clear();
      _sentenceParaMap.clear();
      _highlightChapterId = '';
      _highlightStart = -1; _highlightEnd = -1;
      _rebuild();
    }
  }

  void _rebuild() {
    _paragraphs = [];
    for (final s in widget.chapter.sentences) {
      _paragraphs.add([s]); // Each sentence is its own paragraph
    }
    for (var i = 0; i < _paragraphs.length; i++) {
      _paraKeys[i] = GlobalKey();
      for (final s in _paragraphs[i]) {
        _sentenceParaMap[s.index] = i;
      }
    }
    _buildRecognizers();
  }

  void _buildRecognizers() {
    for (final s in widget.chapter.sentences) {
      final r = TapGestureRecognizer()..onTap = () => _onSentenceTap(s);
      _recognizers[s.index] = r;
    }
  }

  void _disposeRecognizers() {
    for (final r in _recognizers.values) r.dispose();
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  bool scrollToSentence(int index, {bool immediate = false}) {
    final paraIndex = _sentenceParaMap[index];
    if (paraIndex == null) return false;
    final key = _paraKeys[paraIndex];
    if (key?.currentContext != null) {
      Scrollable.ensureVisible(
        key!.currentContext!,
        duration: immediate ? Duration.zero : const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        alignment: 0.3,
      );
      return true;
    }
    return false;
  }

  void _onSentenceTap(SentenceSegment sentence) {
    final playState = ref.read(ttsPlayStateProvider).valueOrNull;
    if (playState == TtsPlayState.playing || playState == TtsPlayState.paused) {
      final config = ref.read(ttsConfigProvider).valueOrNull;
      if (config == null) return;
      ref.read(ttsServiceProvider).speakFrom(
            chapterId: widget.chapter.id,
            sentences: widget.chapter.sentences,
            startIndex: sentence.index,
            config: config,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(ttsPlayStateProvider, (prev, next) {
      final state = next.valueOrNull;
      if ((state == TtsPlayState.idle || state == TtsPlayState.error) &&
          _highlightStart >= 0) {
        setState(() {
          _highlightChapterId = '';
          _highlightStart = -1;
          _highlightEnd = -1;
        });
      }
    });

    ref.listen(currentSentenceIndexProvider, (prev, next) {
      final range = next.valueOrNull;
      if (range != null &&
          (range.$1 != _highlightChapterId || range.$2 != _highlightStart)) {
        setState(() {
          _highlightChapterId = range.$1;
          _highlightStart = range.$2;
          _highlightEnd = range.$3;
        });
        if (range.$1 == widget.chapter.id) {
          scrollToSentence(range.$2);
        }
      }
    });

    // "跳到当前朗读位置"按钮触发时滚动
    ref.listen(jumpToCurrentSentenceProvider, (prev, next) {
      final range = ref.read(currentSentenceIndexProvider).valueOrNull;
      if (range != null && range.$1 == widget.chapter.id) {
        scrollToSentence(range.$2);
      }
    });

    final highlightColor = Theme.of(context).colorScheme.primaryContainer;
    final highlightTextColor = Theme.of(context).colorScheme.onPrimaryContainer;
    final normalTextColor = Theme.of(context).colorScheme.onSurface;
    const lineHeight = 1.9;
    // 两个相邻 RichText 之间已有天然 (lineHeight-1)*fontSize 的间距（来自行高的上下留白）。
    // 只额外加 0.25 倍，使段落间距总共为段内行距的 1.25 倍。
    final paraSpacing = (lineHeight - 1) * widget.fontSize * 0.25;

    if (widget.chapter.sentences.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Text(
          widget.chapter.content,
          style: TextStyle(
            fontSize: widget.fontSize,
            height: lineHeight,
            color: normalTextColor,
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: _paragraphs.asMap().entries.map((entry) {
          final i = entry.key;
          final sentence = entry.value.first;

          // 空行：只渲染一个空白间距
          if (sentence.text.isEmpty) {
            return SizedBox(
              key: _paraKeys[i],
              height: widget.fontSize * lineHeight,
            );
          }

          final isHighlighted = _highlightChapterId == widget.chapter.id &&
              _highlightStart >= 0 &&
              sentence.index >= _highlightStart &&
              sentence.index < _highlightEnd;
          return Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : paraSpacing),
            child: SizedBox(
              key: _paraKeys[i],
              width: double.infinity,
              child: RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: '　　',
                      style: TextStyle(
                        fontSize: widget.fontSize,
                        height: lineHeight,
                        color: normalTextColor,
                      ),
                    ),
                    TextSpan(
                      text: sentence.text,
                      style: TextStyle(
                        fontSize: widget.fontSize,
                        height: lineHeight,
                        color: isHighlighted ? highlightTextColor : normalTextColor,
                        backgroundColor:
                            isHighlighted ? highlightColor : Colors.transparent,
                      ),
                      recognizer: _recognizers[sentence.index],
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
