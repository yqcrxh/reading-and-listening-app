import 'dart:async';
import 'package:flutter_tts/flutter_tts.dart';
import '../../data/models/sentence_segment.dart';
import '../../data/models/tts_config.dart';
import 'tts_service.dart';

class SystemTtsService implements TtsService {
  final FlutterTts _tts = FlutterTts();

  final _playStateController = StreamController<TtsPlayState>.broadcast();
  final _sentenceIndexController =
      StreamController<(String, int, int)>.broadcast();
  final _chapterCompletedController = StreamController<String>.broadcast();
  final _initCompleter = Completer<void>();

  List<SentenceSegment> _sentences = [];
  int _currentIndex = 0;
  String _currentChapterId = '';
  bool _disposed = false;
  bool _active = false;
  Timer? _safetyTimer; // fallback for devices where onDone never fires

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

  @override
  Future<void> initialize() async {
    _tts.setCompletionHandler(() {
      _safetyTimer?.cancel();
      _safetyTimer = null;
      if (!_disposed && _active) _advance();
    });

    _tts.setErrorHandler((_) {
      _safetyTimer?.cancel();
      _safetyTimer = null;
      // Skip sentences that fail to speak
      if (!_disposed && _active) _advance();
    });

    // Try zh-CN; fall back to zh; fall back to device default
    try {
      final r = await _tts.setLanguage('zh-CN');
      if (r != 1 && r != true) {
        await _tts.setLanguage('zh');
      }
    } catch (_) {}

    await _tts.setSpeechRate(0.5);
    await _tts.setPitch(1.0);
    await _tts.setVolume(1.0);

    if (!_initCompleter.isCompleted) _initCompleter.complete();
  }

  void _setState(TtsPlayState s) {
    currentState = s;
    if (!_disposed) _playStateController.add(s);
  }

  // Estimate how long a sentence might take, used for the safety timer.
  // Chinese at rate 0.5 ≈ 3 chars/sec; add 2s buffer; clamp to [3s, 60s].
  Duration _estimateDuration(String text) {
    final secs = ((text.length / 3.0) + 2.0).clamp(3.0, 60.0).ceil();
    return Duration(seconds: secs);
  }

  void _advance() {
    if (_currentIndex < _sentences.length - 1) {
      _currentIndex++;
      _speakCurrent();
    } else {
      _active = false;
      _setState(TtsPlayState.idle);
      if (!_disposed) _chapterCompletedController.add(_currentChapterId);
    }
  }

  // 含有中文、字母或数字才算有效朗读内容
  static bool _isSpokenText(String text) =>
      text.contains(RegExp(r'[一-鿿㐀-䶿\w]'));

  void _speakCurrent() {
    if (_disposed || !_active || _sentences.isEmpty) return;
    if (_currentIndex >= _sentences.length) {
      _active = false;
      _setState(TtsPlayState.idle);
      return;
    }
    // Skip blank or symbol-only lines (e.g. "------")
    final text = _sentences[_currentIndex].text;
    if (text.isEmpty || !_isSpokenText(text)) {
      _advance();
      return;
    }
    _sentenceIndexController.add((_currentChapterId, _currentIndex, _currentIndex + 1));
    _setState(TtsPlayState.playing);
    _tts.speak(text).catchError((_) {
      // speak() failed immediately (e.g. TTS engine not ready); advance via timer
    });

    // Safety timer: advance even if onDone never fires (common on OEM engines)
    _safetyTimer?.cancel();
    _safetyTimer = Timer(_estimateDuration(text), () {
      if (!_disposed && _active) _advance();
    });
  }

  @override
  void updateConfig(TtsConfig config) {
    // Apply rate immediately so next sentence uses new speed
    _tts.setSpeechRate(config.rate * 0.5).catchError((_) {});
    _tts.setPitch(config.pitch).catchError((_) {});
  }

  @override
  Future<void> speakFrom({
    required String chapterId,
    required List<SentenceSegment> sentences,
    required int startIndex,
    required TtsConfig config,
  }) async {
    if (sentences.isEmpty) return;

    await _initCompleter.future;

    // Deactivate before stop() so completion handler doesn't fire mid-setup
    _active = false;
    _safetyTimer?.cancel();
    _currentChapterId = chapterId;
    _sentences = sentences;
    _currentIndex = startIndex.clamp(0, sentences.length - 1);

    await _tts.stop();

    // Apply config; ignore failures so a bad language string can't break TTS
    try {
      await _tts.setLanguage(config.systemTtsLocale);
    } catch (_) {}
    try {
      await _tts.setSpeechRate(config.rate * 0.5);
      await _tts.setPitch(config.pitch);
      await _tts.setVolume(config.volume);
    } catch (_) {}

    _active = true;
    _speakCurrent();
  }

  @override
  Future<void> pause() async {
    _active = false;
    _safetyTimer?.cancel();
    await _tts.stop();
    _setState(TtsPlayState.paused);
  }

  @override
  Future<void> resume() async {
    _active = true;
    _speakCurrent();
  }

  @override
  Future<void> stop() async {
    _active = false;
    _safetyTimer?.cancel();
    _setState(TtsPlayState.idle); // 先同步发出 idle，确保前台服务立即收到停止信号
    await _tts.stop();
  }

  @override
  Future<void> skipToNext() async {
    _active = false;
    _safetyTimer?.cancel();
    await _tts.stop();
    if (_currentIndex < _sentences.length - 1) _currentIndex++;
    _active = true;
    _speakCurrent();
  }

  @override
  Future<void> skipToPrevious() async {
    _active = false;
    _safetyTimer?.cancel();
    await _tts.stop();
    if (_currentIndex > 0) _currentIndex--;
    _active = true;
    _speakCurrent();
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _active = false;
    _safetyTimer?.cancel();
    if (!_initCompleter.isCompleted) _initCompleter.complete();
    await _tts.stop();
    // Emit idle before closing so ttsPlayStateProvider resets cleanly on engine switch
    if (!_playStateController.isClosed) _playStateController.add(TtsPlayState.idle);
    await _playStateController.close();
    await _sentenceIndexController.close();
    await _chapterCompletedController.close();
  }
}
