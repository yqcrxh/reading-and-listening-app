import '../../data/models/sentence_segment.dart';

class ChineseSentenceSplitter {
  static List<SentenceSegment> split(String content) {
    if (content.isEmpty) return const [];

    final lines = content.split('\n');
    final segments = <SentenceSegment>[];
    int cursor = 0;
    int sentenceIndex = 0;

    for (final line in lines) {
      final text = line.trim();
      segments.add(SentenceSegment(
        index: sentenceIndex++,
        startOffset: cursor,
        endOffset: cursor + line.length,
        text: text, // empty string = blank line (spacing only)
        isParaStart: true,
      ));
      cursor += line.length + 1; // +1 for the \n
    }

    return segments;
  }
}
