import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/tts_providers.dart';
import '../../services/tts/tts_service.dart';

class TtsMiniBar extends ConsumerWidget {
  const TtsMiniBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playStateAsync = ref.watch(ttsPlayStateProvider);
    final timerRemaining = ref.watch(sleepTimerProvider);
    final configAsync = ref.watch(ttsConfigProvider);

    final playState = playStateAsync.valueOrNull ?? TtsPlayState.idle;
    final isVisible =
        playState == TtsPlayState.playing || playState == TtsPlayState.paused ||
        playState == TtsPlayState.loading;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      height: isVisible ? 56 : 0,
      child: isVisible
          ? Container(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Row(
                children: [
                  // 上一句
                  IconButton(
                    icon: const Icon(Icons.skip_previous, size: 22),
                    onPressed: () =>
                        ref.read(ttsServiceProvider).skipToPrevious(),
                  ),
                  // 播放/暂停
                  playState == TtsPlayState.loading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : IconButton(
                          icon: Icon(
                            playState == TtsPlayState.playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 28,
                          ),
                          onPressed: () {
                            final svc = ref.read(ttsServiceProvider);
                            if (playState == TtsPlayState.playing) {
                              svc.pause();
                            } else {
                              svc.resume();
                            }
                          },
                        ),
                  // 下一句
                  IconButton(
                    icon: const Icon(Icons.skip_next, size: 22),
                    onPressed: () =>
                        ref.read(ttsServiceProvider).skipToNext(),
                  ),
                  const Spacer(),
                  // 音色名
                  if (configAsync.hasValue)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        _voiceName(configAsync.value!),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  // 倒计时
                  if (timerRemaining != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.bedtime_outlined, size: 14),
                          const SizedBox(width: 2),
                          Text(
                            _formatDuration(timerRemaining),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  // 关闭 TTS
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      ref.read(ttsServiceProvider).stop();
                      ref.read(sleepTimerProvider.notifier).cancel();
                    },
                  ),
                ],
              ),
            )
          : const SizedBox.shrink(),
    );
  }

  String _voiceName(ttsConfig) {
    // 显示速度
    return '${ttsConfig.rate.toStringAsFixed(1)}x';
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
