import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/utils/chinese_sentence_splitter.dart';
import '../../data/models/chapter.dart';
import '../../data/models/sentence_segment.dart';
import '../../data/models/tts_config.dart'
    show TtsConfig, TtsEngine, kXfyTtsVoices, kLocalTtsSpeakers;
import '../../providers/tts_providers.dart';
import '../../services/tts/tts_service.dart';

class ListenBottomSheet extends ConsumerStatefulWidget {
  final Chapter chapter;
  final int startSentenceIndex;

  const ListenBottomSheet({
    super.key,
    required this.chapter,
    required this.startSentenceIndex,
  });

  @override
  ConsumerState<ListenBottomSheet> createState() => _ListenBottomSheetState();
}

class _ListenBottomSheetState extends ConsumerState<ListenBottomSheet> {
  @override
  Widget build(BuildContext context) {
    final configAsync = ref.watch(ttsConfigProvider);
    final playStateAsync = ref.watch(ttsPlayStateProvider);
    final config = configAsync.valueOrNull ?? const TtsConfig();
    final playState = playStateAsync.valueOrNull ?? TtsPlayState.idle;
    final isPlaying = playState == TtsPlayState.playing;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 拖拽手柄
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 章节句子数（诊断信息）
            Text(
              '${widget.chapter.title}  ·  共 ${widget.chapter.sentences.length} 句',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5),
                  ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),

            // 主按钮：开始/暂停
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _togglePlay(config, playState),
                icon: Icon(isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                label: Text(isPlaying ? '暂停朗读' : '从当前位置开始'),
                style: FilledButton.styleFrom(padding: const EdgeInsets.all(14)),
              ),
            ),
            if (isPlaying || playState == TtsPlayState.paused) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      ref.read(ttsServiceProvider).stop();
                      ref.read(sleepTimerProvider.notifier).cancel();
                    },
                    icon: const Icon(Icons.stop_rounded),
                    label: const Text('停止朗读'),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      ref.read(jumpToCurrentSentenceProvider.notifier).state++;
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.my_location_outlined),
                    label: const Text('跳到当前朗读位置'),
                  ),
                ),
              ),
            ],
            if (playState == TtsPlayState.error)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  switch (config.engine) {
                    TtsEngine.xfyTts =>
                      '讯飞朗读失败，请检查网络。部分音色（小芳/凌峰/叶子）需在讯飞平台单独购买',
                    TtsEngine.localTts =>
                      '本地引擎出错，请重启 App 重试',
                    TtsEngine.systemTts =>
                      '朗读出错，请检查系统TTS是否已安装中文语音包',
                  },
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 13,
                  ),
                ),
              ),
            // 系统引擎下：测试发音 + 安装指引
            if (config.engine == TtsEngine.systemTts &&
                playState != TtsPlayState.playing &&
                playState != TtsPlayState.paused) ...[
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextButton.icon(
                  icon: const Icon(Icons.volume_up_outlined, size: 18),
                  label: const Text('测试发音（说"你好"）'),
                  onPressed: () {
                    final testSentence = SentenceSegment(
                      index: 0,
                      startOffset: 0,
                      endOffset: 2,
                      text: '你好，这是语音测试。',
                    );
                    ref.read(ttsServiceProvider).speakFrom(
                          chapterId: '__test__',
                          sentences: [testSentence],
                          startIndex: 0,
                          config: config,
                        );
                  },
                ),
              ),
              const _TtsInstallGuide(),
            ],

            const Divider(height: 28),

            // 音色选择（讯飞 / 本地）
            if (config.engine == TtsEngine.xfyTts ||
                config.engine == TtsEngine.localTts) ...[
              Text('音色', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              _VoiceSelector(config: config),
              const SizedBox(height: 16),
            ],

            // 本地模型下载区域
            if (config.engine == TtsEngine.localTts) ...[
              _LocalModelPanel(),
              const SizedBox(height: 8),
            ],

            // 引擎切换
            Row(
              children: [
                Text('语音引擎', style: Theme.of(context).textTheme.labelLarge),
                const Spacer(),
                SegmentedButton<TtsEngine>(
                  segments: const [
                    ButtonSegment(
                        value: TtsEngine.systemTts, label: Text('系统')),
                    ButtonSegment(
                        value: TtsEngine.xfyTts, label: Text('讯飞')),
                    ButtonSegment(
                        value: TtsEngine.localTts, label: Text('本地')),
                  ],
                  selected: {config.engine},
                  onSelectionChanged: (s) {
                    final updated = config.copyWith(engine: s.first);
                    ref.read(ttsConfigProvider.notifier).saveConfig(updated);
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 语速
            Row(
              children: [
                Text('语速', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(width: 12),
                Text('${config.rate.toStringAsFixed(1)}x',
                    style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
            Slider(
              value: config.rate,
              min: 0.5,
              max: 2.0,
              divisions: 15,
              label: '${config.rate.toStringAsFixed(1)}x',
              onChanged: (v) {
                final updated = config.copyWith(rate: v);
                ref.read(ttsConfigProvider.notifier).saveConfig(updated);
              },
            ),

            const Divider(height: 24),

            // 睡眠定时器
            Text('定时关闭', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 10),
            _SleepTimerRow(),
          ],
        ),
      ),
    );
  }

  void _togglePlay(TtsConfig config, TtsPlayState state) {
    final svc = ref.read(ttsServiceProvider);
    if (state == TtsPlayState.playing) {
      svc.pause();
    } else if (state == TtsPlayState.paused) {
      svc.resume();
    } else {
      // 若 DB 中没有存储句子（旧书），从章节内容临时解析
      List<SentenceSegment> sentences = widget.chapter.sentences;
      if (sentences.isEmpty && widget.chapter.content.isNotEmpty) {
        sentences = ChineseSentenceSplitter.split(widget.chapter.content);
      }

      svc.speakFrom(
        chapterId: widget.chapter.id,
        sentences: sentences,
        startIndex: widget.startSentenceIndex,
        config: config,
      );
    }
  }
}

class _VoiceSelector extends ConsumerWidget {
  final TtsConfig config;
  const _VoiceSelector({required this.config});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (config.engine == TtsEngine.localTts) {
      return SizedBox(
        height: 36,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: kLocalTtsSpeakers.map((entry) {
            final (sid, name) = entry;
            final selected = config.localTtsSpeaker == sid;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: Text(name),
                selected: selected,
                onSelected: (_) {
                  ref.read(ttsConfigProvider.notifier).saveConfig(
                        config.copyWith(localTtsSpeaker: sid),
                      );
                },
              ),
            );
          }).toList(),
        ),
      );
    }

    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: kXfyTtsVoices.map((voice) {
          final (id, name) = voice;
          final selected = config.xfyTtsVoice == id;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              label: Text(name),
              selected: selected,
              onSelected: (_) {
                ref.read(ttsConfigProvider.notifier).saveConfig(
                      config.copyWith(xfyTtsVoice: id),
                    );
              },
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _SleepTimerRow extends ConsumerWidget {
  const _SleepTimerRow();

  static const _options = [
    (label: '关', minutes: 0),
    (label: '15分', minutes: 15),
    (label: '30分', minutes: 30),
    (label: '60分', minutes: 60),
    (label: '本章', minutes: -1),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(sleepTimerProvider); // rebuild when remaining changes
    final notifier = ref.read(sleepTimerProvider.notifier);
    final activeMinutes = notifier.activeMinutes;

    return Wrap(
      spacing: 8,
      children: _options.map((opt) {
        final isSelected = opt.minutes == 0
            ? activeMinutes == null
            : activeMinutes == opt.minutes;
        return FilterChip(
          label: Text(opt.label),
          selected: isSelected,
          onSelected: (_) {
            if (opt.minutes == 0) {
              notifier.cancel();
            } else if (opt.minutes > 0) {
              notifier.start(Duration(minutes: opt.minutes), opt.minutes);
            } else {
              notifier.start(const Duration(minutes: 120), opt.minutes);
            }
          },
        );
      }).toList(),
    );
  }
}

class _LocalModelPanel extends ConsumerWidget {
  const _LocalModelPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ready = ref.watch(localModelReadyProvider);
    return ready.when(
      loading: () => const LinearProgressIndicator(),
      error: (_, __) => const SizedBox.shrink(),
      data: (isReady) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isReady
              ? Theme.of(context).colorScheme.primaryContainer.withOpacity(0.4)
              : Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              isReady ? Icons.offline_bolt_outlined : Icons.hourglass_top_rounded,
              size: 16,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isReady ? '本地模型已就绪，完全离线可用' : '首次使用时会自动从安装包解压模型（约40MB），请稍候…',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TtsInstallGuide extends StatelessWidget {
  const _TtsInstallGuide();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface.withOpacity(0.55);
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: color);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('若测试无声，说明系统 TTS 缺少中文语音包。', style: style),
            const SizedBox(height: 6),
            Text('安装步骤（以三星/小米为例）：', style: style?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('① 打开手机【设置】→【无障碍】→【文字转语音】', style: style),
            Text('② 选择"首选引擎"（推荐 Google 文字转语音）', style: style),
            Text('③ 点击引擎旁边的齿轮图标 → 【安装语音数据】', style: style),
            Text('④ 找到【中文（普通话）】并下载', style: style),
            Text('⑤ 安装完成后重启本 App，再点击"测试发音"', style: style),
            const SizedBox(height: 4),
            Text('若找不到 Google TTS，可在应用商店搜索"Google 文字转语音"安装。',
                style: style?.copyWith(fontStyle: FontStyle.italic)),
          ],
        ),
      ),
    );
  }
}
