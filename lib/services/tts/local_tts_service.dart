import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;
import '../../data/models/sentence_segment.dart';
import '../../data/models/tts_config.dart';
import 'tts_service.dart';

const _kAssetFiles = [
  'model.onnx',
  'lexicon.txt',
  'tokens.txt',
  'date.fst',
  'number.fst',
  'phone.fst',
  'new_heteronym.fst',
];

const _lookahead = 2;

// ── Isolate entry point (must be top-level) ─────────────────────────────────

Future<void> _synthIsolateEntry(List<dynamic> args) async {
  sherpa.initBindings();
  final modelDir = args[0] as String;
  final sendPortBack = args[1] as SendPort;

  final fsts = ['phone.fst', 'date.fst', 'number.fst', 'new_heteronym.fst']
      .map((f) => p.join(modelDir, f))
      .join(',');

  final tts = sherpa.OfflineTts(
    sherpa.OfflineTtsConfig(
      model: sherpa.OfflineTtsModelConfig(
        vits: sherpa.OfflineTtsVitsModelConfig(
          model: p.join(modelDir, 'model.onnx'),
          lexicon: p.join(modelDir, 'lexicon.txt'),
          tokens: p.join(modelDir, 'tokens.txt'),
        ),
        numThreads: 2,
        debug: false,
        provider: 'cpu',
      ),
      ruleFsts: fsts,
    ),
  );

  final receivePort = ReceivePort();
  sendPortBack.send(receivePort.sendPort);

  await for (final msg in receivePort) {
    if (msg == null) {
      tts.free();
      break;
    }
    final req = msg as Map<String, dynamic>;
    final replyTo = req['replyTo'] as SendPort;
    try {
      final audio = tts.generate(
        text: req['text'] as String,
        sid: req['sid'] as int,
        speed: req['speed'] as double,
      );
      replyTo.send(_samplesToWav(audio.samples, audio.sampleRate));
    } catch (_) {
      replyTo.send(null);
    }
  }
}

Uint8List _samplesToWav(Float32List samples, int sampleRate) {
  final pcm = Int16List(samples.length);
  for (var i = 0; i < samples.length; i++) {
    pcm[i] = (samples[i] * 32767).round().clamp(-32768, 32767);
  }
  final dataSize = pcm.length * 2;
  final buf = ByteData(44 + dataSize);
  var o = 0;
  for (final b in [0x52, 0x49, 0x46, 0x46]) { buf.setUint8(o++, b); }
  buf.setUint32(o, 36 + dataSize, Endian.little); o += 4;
  for (final b in [0x57, 0x41, 0x56, 0x45]) { buf.setUint8(o++, b); }
  for (final b in [0x66, 0x6D, 0x74, 0x20]) { buf.setUint8(o++, b); }
  buf.setUint32(o, 16, Endian.little); o += 4;
  buf.setUint16(o, 1, Endian.little); o += 2;
  buf.setUint16(o, 1, Endian.little); o += 2;
  buf.setUint32(o, sampleRate, Endian.little); o += 4;
  buf.setUint32(o, sampleRate * 2, Endian.little); o += 4;
  buf.setUint16(o, 2, Endian.little); o += 2;
  buf.setUint16(o, 16, Endian.little); o += 2;
  for (final b in [0x64, 0x61, 0x74, 0x61]) { buf.setUint8(o++, b); }
  buf.setUint32(o, dataSize, Endian.little); o += 4;
  for (var i = 0; i < pcm.length; i++) {
    buf.setInt16(o + i * 2, pcm[i], Endian.little);
  }
  return buf.buffer.asUint8List();
}

// ── Service ──────────────────────────────────────────────────────────────────

class LocalTtsService implements TtsService {
  final AudioPlayer _player = AudioPlayer();
  final _playStateController = StreamController<TtsPlayState>.broadcast();
  final _sentenceIndexController =
      StreamController<(String, int, int)>.broadcast();
  final _chapterCompletedController = StreamController<String>.broadcast();

  // Synthesis isolate state
  Isolate? _isolate;
  SendPort? _isolateSendPort;
  final _isolateReady = Completer<SendPort>();
  bool _isolateStarted = false;

  // index → future of temp WAV file path
  final Map<int, Future<String>> _synthCache = {};

  List<SentenceSegment> _sentences = [];
  int _currentIndex = 0;
  String _currentChapterId = '';
  TtsConfig _config = const TtsConfig();
  bool _disposed = false;
  bool _stopRequested = false;

  @override
  TtsPlayState currentState = TtsPlayState.idle;

  @override
  int get currentSentenceIndex => _currentIndex;

  @override
  Stream<TtsPlayState> get playStateStream => _playStateController.stream;

  @override
  Stream<(String, int, int)> get currentSentenceIndexStream =>
      _sentenceIndexController.stream;

  @override
  Stream<String> get chapterCompletedStream =>
      _chapterCompletedController.stream;

  // ── Static helpers ─────────────────────────────────────────────────────────

  static Future<String> _modelDir() async {
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, 'tts_model_local');
  }

  static Future<bool> isModelReady() async {
    final dir = await _modelDir();
    return _kAssetFiles.every((f) => File(p.join(dir, f)).existsSync());
  }

  static Future<void> copyAssets() async {
    final dir = await _modelDir();
    await Directory(dir).create(recursive: true);
    for (final name in _kAssetFiles) {
      final dest = File(p.join(dir, name));
      if (!dest.existsSync()) {
        final data = await rootBundle.load('assets/tts_model/$name');
        await dest.writeAsBytes(data.buffer.asUint8List());
      }
    }
  }

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  Future<void> initialize() async {
    await _player.setAudioContext(AudioContext(
      android: AudioContextAndroid(
        stayAwake: true,
        contentType: AndroidContentType.speech,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.gain,
      ),
    ));
    _player.onPlayerComplete.listen((_) {
      if (_disposed || _stopRequested) return;
      _advanceToNext();
    });
  }

  Future<SendPort> _ensureIsolate() async {
    if (_isolateSendPort != null) return _isolateSendPort!;
    if (_isolateStarted) return _isolateReady.future;
    _isolateStarted = true;

    await copyAssets();
    final dir = await _modelDir();

    final readyPort = ReceivePort();
    _isolate = await Isolate.spawn(
      _synthIsolateEntry,
      [dir, readyPort.sendPort],
    );
    _isolateSendPort = await readyPort.first as SendPort;
    readyPort.close();
    _isolateReady.complete(_isolateSendPort!);
    return _isolateSendPort!;
  }

  // ── Pre-synthesis ──────────────────────────────────────────────────────────

  void _preSynthesize(int fromIndex) {
    for (var i = fromIndex;
        i <= fromIndex + _lookahead && i < _sentences.length;
        i++) {
      _synthCache.putIfAbsent(i, () => _doSynthesize(i));
    }
  }

  Future<String> _doSynthesize(int idx) async {
    final sendPort = await _ensureIsolate();
    final replyPort = ReceivePort();
    sendPort.send({
      'text': _sentences[idx].text,
      'sid': _config.localTtsSpeaker,
      'speed': _config.rate,
      'replyTo': replyPort.sendPort,
    });
    final result = await replyPort.first;
    replyPort.close();
    if (result == null) throw Exception('本地TTS合成失败');
    return _writeTempWav(result as Uint8List);
  }

  Future<String> _writeTempWav(Uint8List bytes) async {
    final tmp = await getTemporaryDirectory();
    final path = p.join(
        tmp.path, 'tts_local_${DateTime.now().millisecondsSinceEpoch}.wav');
    await File(path).writeAsBytes(bytes);
    return path;
  }

  // ── Playback ───────────────────────────────────────────────────────────────

  // 原始句子列表（用于外部 index 映射）
  List<SentenceSegment> _originalSentences = [];

  // 按逗号/顿号拆分成更小的朗读片段，index 保留原始句子 index（用于高亮）
  static List<SentenceSegment> _expandByComma(List<SentenceSegment> original) {
    final result = <SentenceSegment>[];
    for (final s in original) {
      final parts = s.text.split(RegExp(r'(?<=[，。！？；：、…]+)'));
      final spoken = parts.where((p) => p.trim().isNotEmpty).toList();
      if (spoken.length <= 1) {
        result.add(s);
      } else {
        for (final part in spoken) {
          result.add(SentenceSegment(
            index: s.index,
            startOffset: s.startOffset,
            endOffset: s.endOffset,
            text: part,
            isParaStart: s.isParaStart,
          ));
        }
      }
    }
    return result;
  }

  void _advanceToNext() {
    _synthCache.remove(_currentIndex);
    if (_currentIndex < _sentences.length - 1) {
      _currentIndex++;
      _speakCurrent();
    } else {
      _setState(TtsPlayState.idle);
      if (!_disposed) _chapterCompletedController.add(_currentChapterId);
    }
  }

  // 含有中文、字母或数字才算有效朗读内容
  static bool _isSpokenText(String text) =>
      text.contains(RegExp(r'[一-鿿㐀-䶿\w]'));

  Future<void> _speakCurrent() async {
    if (_disposed || _stopRequested || _currentIndex >= _sentences.length) return;
    // Skip blank or symbol-only lines (e.g. "------")
    if (!_isSpokenText(_sentences[_currentIndex].text)) {
      _advanceToNext();
      return;
    }
    final origIdx = _sentences[_currentIndex].index;
    _sentenceIndexController.add((_currentChapterId, origIdx, origIdx + 1));
    _setState(TtsPlayState.loading);

    _preSynthesize(_currentIndex);

    try {
      final path = await _synthCache[_currentIndex]!;
      if (_stopRequested || _disposed) return;
      await _player.play(DeviceFileSource(path));
      _setState(TtsPlayState.playing);
    } catch (_) {
      if (!_disposed) _setState(TtsPlayState.error);
    }
  }

  void _setState(TtsPlayState state) {
    currentState = state;
    if (!_disposed) _playStateController.add(state);
  }

  // ── TtsService interface ───────────────────────────────────────────────────

  @override
  void updateConfig(TtsConfig config) {
    if (_config.localTtsSpeaker != config.localTtsSpeaker ||
        _config.rate != config.rate) {
      _synthCache.clear();
    }
    _config = config;
  }

  @override
  Future<void> speakFrom({
    required String chapterId,
    required List<SentenceSegment> sentences,
    required int startIndex,
    required TtsConfig config,
  }) async {
    _stopRequested = false;
    _synthCache.clear();
    _currentChapterId = chapterId;
    _originalSentences = sentences;
    _sentences = _expandByComma(sentences);
    // 找到 startIndex 对应的第一个展开片段
    final startExpanded = _sentences.indexWhere((s) => s.index >= startIndex);
    _currentIndex = startExpanded < 0 ? 0 : startExpanded;
    _config = config;
    await _player.stop();
    await _speakCurrent();
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    _setState(TtsPlayState.paused);
  }

  @override
  Future<void> resume() async {
    await _player.resume();
    _setState(TtsPlayState.playing);
  }

  @override
  Future<void> stop() async {
    _stopRequested = true;
    _synthCache.clear();
    _setState(TtsPlayState.idle); // 先同步发出 idle，确保前台服务立即收到停止信号
    await _player.stop();
  }

  @override
  Future<void> skipToNext() async {
    _stopRequested = false;
    _synthCache.clear();
    await _player.stop();
    if (_currentIndex < _sentences.length - 1) {
      _currentIndex++;
      await _speakCurrent();
    }
  }

  @override
  Future<void> skipToPrevious() async {
    _stopRequested = false;
    _synthCache.clear();
    await _player.stop();
    if (_currentIndex > 0) {
      _currentIndex--;
      await _speakCurrent();
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _stopRequested = true;
    _synthCache.clear();
    _isolateSendPort?.send(null); // signal isolate to shut down
    _isolate?.kill(priority: Isolate.beforeNextEvent);
    _isolate = null;
    _isolateSendPort = null;
    await _player.dispose();
    if (!_playStateController.isClosed) {
      _playStateController.add(TtsPlayState.idle);
    }
    await _playStateController.close();
    await _sentenceIndexController.close();
    await _chapterCompletedController.close();
  }
}
