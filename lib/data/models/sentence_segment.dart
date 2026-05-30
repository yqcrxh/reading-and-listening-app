import 'dart:convert';

class SentenceSegment {
  final int index;
  final int startOffset;
  final int endOffset;
  final String text;
  final bool isParaStart; // 是否为段落首句（渲染时加额外上间距 + 首行缩进）

  const SentenceSegment({
    required this.index,
    required this.startOffset,
    required this.endOffset,
    required this.text,
    this.isParaStart = false,
  });

  Map<String, dynamic> toJson() => {
        'index': index,
        'startOffset': startOffset,
        'endOffset': endOffset,
        'text': text,
        'isParaStart': isParaStart,
      };

  factory SentenceSegment.fromJson(Map<String, dynamic> json) =>
      SentenceSegment(
        index: json['index'] as int,
        startOffset: json['startOffset'] as int,
        endOffset: json['endOffset'] as int,
        text: json['text'] as String,
        isParaStart: json['isParaStart'] as bool? ?? false,
      );

  static String encodeList(List<SentenceSegment> segments) =>
      jsonEncode(segments.map((s) => s.toJson()).toList());

  static List<SentenceSegment> decodeList(String json) {
    final list = jsonDecode(json) as List<dynamic>;
    return list
        .map((e) => SentenceSegment.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
