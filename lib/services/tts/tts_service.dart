import 'dart:async';
import '../../data/models/sentence_segment.dart';
import '../../data/models/tts_config.dart';

enum TtsPlayState { idle, loading, playing, paused, error }

abstract class TtsService {
  Stream<TtsPlayState> get playStateStream;
  // Emits (chapterId, startIndex, endExclusive) — chapter-scoped highlight range
  Stream<(String chapterId, int start, int end)> get currentSentenceIndexStream;
  // Emits the chapterId that just finished playing naturally (not stopped by user)
  Stream<String> get chapterCompletedStream;

  TtsPlayState get currentState;
  int get currentSentenceIndex;

  Future<void> initialize();
  void updateConfig(TtsConfig config);
  Future<void> speakFrom({
    required String chapterId,
    required List<SentenceSegment> sentences,
    required int startIndex,
    required TtsConfig config,
  });
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> skipToNext();
  Future<void> skipToPrevious();
  Future<void> dispose();
}
