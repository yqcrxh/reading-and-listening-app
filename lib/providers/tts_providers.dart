import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/database/dao/tts_config_dao.dart';
import '../data/models/tts_config.dart';
import '../services/tts/tts_service.dart';
import '../services/tts/system_tts_service.dart';
import '../services/tts/xfy_tts_service.dart';
import '../services/tts/local_tts_service.dart';
import '../services/tts/sleep_timer_service.dart';
import '../services/tts/tts_foreground_service.dart';

final ttsConfigDaoProvider = Provider<TtsConfigDao>((ref) => TtsConfigDao());

// TTS 配置状态
final ttsConfigProvider =
    AsyncNotifierProvider<TtsConfigNotifier, TtsConfig>(TtsConfigNotifier.new);

class TtsConfigNotifier extends AsyncNotifier<TtsConfig> {
  @override
  Future<TtsConfig> build() async {
    final dao = ref.watch(ttsConfigDaoProvider);
    return dao.get();
  }

  Future<void> saveConfig(TtsConfig config) async {
    state = AsyncData(config);
    final dao = ref.read(ttsConfigDaoProvider);
    await dao.save(config);
    // ttsServiceProvider 通过 select 监听 engine，引擎切换时自动重建
  }
}

// TTS 服务实例：只在引擎类型变化时重建，调速/音调等变化不会打断播放
final ttsServiceProvider = Provider<TtsService>((ref) {
  final engine = ref.watch(
    ttsConfigProvider.select(
      (async) => async.valueOrNull?.engine ?? TtsEngine.systemTts,
    ),
  );

  TtsService service;
  if (engine == TtsEngine.xfyTts) {
    service = XfyTtsService();
  } else if (engine == TtsEngine.localTts) {
    service = LocalTtsService();
  } else {
    service = SystemTtsService();
  }

  service.initialize();

  // Push config changes to service so voice/rate take effect mid-playback
  ref.listen(ttsConfigProvider, (_, next) {
    final config = next.valueOrNull;
    if (config != null) service.updateConfig(config);
  });

  ref.onDispose(service.dispose);
  return service;
});

// TTS 播放状态流 — 同时驱动前台服务的启停
final ttsPlayStateProvider = StreamProvider<TtsPlayState>((ref) {
  final stream = ref.watch(ttsServiceProvider).playStateStream;
  stream.listen((state) {
    if (state == TtsPlayState.playing || state == TtsPlayState.loading) {
      TtsForegroundService.start();
    } else {
      TtsForegroundService.stop();
    }
  });
  return stream;
});

// 当前高亮范围流：(chapterId, startIndex, endExclusive)
final currentSentenceIndexProvider =
    StreamProvider<(String, int, int)>((ref) {
  return ref.watch(ttsServiceProvider).currentSentenceIndexStream;
});

// 睡眠定时器
final sleepTimerProvider =
    NotifierProvider<SleepTimerNotifier, Duration?>(SleepTimerNotifier.new);

class SleepTimerNotifier extends Notifier<Duration?> {
  final _service = SleepTimerService();
  int? activeMinutes; // which chip is selected (-1 = 本章)

  @override
  Duration? build() {
    ref.onDispose(_service.dispose);
    _service.remainingStream.listen((d) => state = d);
    return null;
  }

  void start(Duration duration, int minutes) {
    activeMinutes = minutes;
    _service.start(duration, () {
      activeMinutes = null;
      ref.read(ttsServiceProvider).stop();
    });
  }

  void cancel() {
    activeMinutes = null;
    _service.cancel();
  }

  bool get isActive => _service.isActive;
}

// 本地模型是否已从 assets 复制到磁盘
final localModelReadyProvider = FutureProvider<bool>((ref) async {
  return LocalTtsService.isModelReady();
});

// 章节自然朗读完成（非用户手动停止），emits chapterId
final chapterCompletedProvider = StreamProvider<String>((ref) {
  return ref.watch(ttsServiceProvider).chapterCompletedStream;
});

// 每次自增触发 HighlightedText 滚动到当前朗读句子
final jumpToCurrentSentenceProvider = StateProvider<int>((ref) => 0);
