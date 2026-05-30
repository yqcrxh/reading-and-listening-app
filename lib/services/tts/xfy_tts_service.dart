import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../data/models/sentence_segment.dart';
import '../../data/models/tts_config.dart';
import 'tts_service.dart';

class XfyTtsService implements TtsService {
  static const _appId = 'YOUR_XUNFEI_APP_ID';
  static const _apiKey = 'YOUR_XUNFEI_API_KEY';
  static const _apiSecret = 'YOUR_XUNFEI_API_SECRET';
  static const _host = 'tts-api.xfyun.cn';
  static const _path = '/v2/tts';
  static const _batchSize = 5;  // sentences per API request
  static const _lookahead = 2;  // pre-synthesize N batches ahead

  final AudioPlayer _player = AudioPlayer();
  final _playStateController = StreamController<TtsPlayState>.broadcast();
  final _sentenceIndexController =
      StreamController<(String, int, int)>.broadcast();
  final _chapterCompletedController = StreamController<String>.broadcast();

  // index → future of temp file path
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

  @override
  void updateConfig(TtsConfig config) {
    // Voice or rate change invalidates cached audio
    if (_config.xfyTtsVoice != config.xfyTtsVoice ||
        _config.rate != config.rate) {
      _synthCache.clear();
    }
    _config = config;
  }

  // ── Pre-synthesis ───────────────────────────────────────────────────────────

  void _preSynthesize(int fromIndex) {
    for (var i = fromIndex;
        i <= fromIndex + _lookahead * _batchSize && i < _sentences.length;
        i += _batchSize) {
      _synthCache.putIfAbsent(i, () => _doSynthesize(i));
    }
  }

  Future<String> _doSynthesize(int idx) async {
    final end = (idx + _batchSize).clamp(0, _sentences.length);
    final text = _sentences
        .sublist(idx, end)
        .where((s) => _isSpokenText(s.text))
        .map((s) => s.text)
        .join('\n');
    final bytes = await _synthesize(text);
    return _writeTempFile(bytes);
  }

  // 含有中文、字母或数字才算有效朗读内容
  static bool _isSpokenText(String text) =>
      text.contains(RegExp(r'[一-鿿㐀-䶿\w]'));

  bool _batchHasText(int idx) {
    final end = (idx + _batchSize).clamp(0, _sentences.length);
    return _sentences.sublist(idx, end).any((s) => _isSpokenText(s.text));
  }

  // ── Playback ────────────────────────────────────────────────────────────────

  void _advanceToNext() {
    _synthCache.remove(_currentIndex);
    final next = _currentIndex + _batchSize;
    if (next < _sentences.length) {
      _currentIndex = next;
      _speakCurrent();
    } else {
      _setState(TtsPlayState.idle);
      if (!_disposed) _chapterCompletedController.add(_currentChapterId);
    }
  }

  Future<void> _speakCurrent() async {
    if (_disposed || _stopRequested || _currentIndex >= _sentences.length) return;
    // Skip batches that are entirely blank lines
    if (!_batchHasText(_currentIndex)) {
      _advanceToNext();
      return;
    }
    final batchEnd = (_currentIndex + _batchSize).clamp(0, _sentences.length);
    _sentenceIndexController.add((_currentChapterId, _currentIndex, batchEnd));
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

  // ── Synthesis ───────────────────────────────────────────────────────────────

  String _buildWsUrl() {
    final now = DateTime.now().toUtc();
    final date = _formatRfc1123(now);
    final signatureOrigin =
        'host: $_host\ndate: $date\nGET $_path HTTP/1.1';
    final hmac = Hmac(sha256, utf8.encode(_apiSecret));
    final signature =
        base64.encode(hmac.convert(utf8.encode(signatureOrigin)).bytes);
    final authOrigin =
        'api_key="$_apiKey", algorithm="hmac-sha256", '
        'headers="host date request-line", signature="$signature"';
    final authorization = base64.encode(utf8.encode(authOrigin));
    final encodedDate = Uri.encodeComponent(date);
    return 'wss://$_host$_path?authorization=$authorization&date=$encodedDate&host=$_host';
  }

  String _formatRfc1123(DateTime dt) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final day = days[dt.weekday - 1];
    final month = months[dt.month - 1];
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$day, $d $month ${dt.year} $h:$m:$s GMT';
  }

  Future<List<int>> _synthesize(String text) async {
    final url = _buildWsUrl();
    late final WebSocketChannel channel;
    try {
      channel = WebSocketChannel.connect(Uri.parse(url));
      await channel.ready.timeout(const Duration(seconds: 8));
    } on Exception {
      throw Exception('无法连接讯飞语音服务');
    }

    final speed =
        ((_config.rate - 0.5) / 1.5 * 60 + 20).round().clamp(0, 100);
    channel.sink.add(jsonEncode({
      'common': {'app_id': _appId},
      'business': {
        'aue': 'lame',
        'sfl': 1,
        'vcn': _config.xfyTtsVoice,
        'speed': speed,
        'volume': 50,
        'pitch': 50,
        'bgs': 0,
        'tte': 'UTF8',
      },
      'data': {
        'status': 2,
        'text': base64.encode(utf8.encode(text)),
      },
    }));

    final buffer = <int>[];
    await for (final msg
        in channel.stream.timeout(const Duration(seconds: 20))) {
      if (msg is String) {
        final json = jsonDecode(msg) as Map<String, dynamic>;
        if ((json['code'] as int? ?? 0) != 0) {
          await channel.sink.close();
          throw Exception('讯飞TTS错误: ${json['message']}');
        }
        final data = json['data'] as Map<String, dynamic>?;
        if (data != null) {
          final audio = data['audio'] as String?;
          if (audio != null && audio.isNotEmpty) {
            buffer.addAll(base64.decode(audio));
          }
          if ((data['status'] as int? ?? 0) == 2) break;
        }
      }
    }
    await channel.sink.close();
    return buffer;
  }

  Future<String> _writeTempFile(List<int> bytes) async {
    final tmpDir = await getTemporaryDirectory();
    final path = p.join(
        tmpDir.path, 'tts_xfy_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(9999)}.mp3');
    await File(path).writeAsBytes(bytes);
    return path;
  }

  void _setState(TtsPlayState state) {
    currentState = state;
    if (!_disposed) _playStateController.add(state);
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
    _sentences = sentences;
    _currentIndex = startIndex.clamp(0, sentences.length - 1);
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
    final next = _currentIndex + _batchSize;
    if (next < _sentences.length) {
      _currentIndex = next;
      await _speakCurrent();
    }
  }

  @override
  Future<void> skipToPrevious() async {
    _stopRequested = false;
    _synthCache.clear();
    await _player.stop();
    if (_currentIndex > 0) {
      _currentIndex = (_currentIndex - _batchSize).clamp(0, _sentences.length - 1);
      await _speakCurrent();
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _stopRequested = true;
    _synthCache.clear();
    await _player.dispose();
    if (!_playStateController.isClosed) {
      _playStateController.add(TtsPlayState.idle);
    }
    await _playStateController.close();
    await _sentenceIndexController.close();
    await _chapterCompletedController.close();
  }
}
