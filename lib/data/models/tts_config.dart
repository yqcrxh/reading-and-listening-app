enum TtsEngine { systemTts, xfyTts, localTts }

class TtsConfig {
  final TtsEngine engine;
  final String systemTtsLocale;
  final String xfyTtsVoice;
  final int localTtsSpeaker;
  final double rate;
  final double pitch;
  final double volume;
  final bool highlightCurrentSentence;
  final bool autoScrollOnTts;

  const TtsConfig({
    this.engine = TtsEngine.systemTts,
    this.systemTtsLocale = 'zh-CN',
    this.xfyTtsVoice = 'x4_xiaoyan',
    this.localTtsSpeaker = 0,
    this.rate = 1.0,
    this.pitch = 1.0,
    this.volume = 1.0,
    this.highlightCurrentSentence = true,
    this.autoScrollOnTts = true,
  });

  TtsConfig copyWith({
    TtsEngine? engine,
    String? systemTtsLocale,
    String? xfyTtsVoice,
    int? localTtsSpeaker,
    double? rate,
    double? pitch,
    double? volume,
    bool? highlightCurrentSentence,
    bool? autoScrollOnTts,
  }) =>
      TtsConfig(
        engine: engine ?? this.engine,
        systemTtsLocale: systemTtsLocale ?? this.systemTtsLocale,
        xfyTtsVoice: xfyTtsVoice ?? this.xfyTtsVoice,
        localTtsSpeaker: localTtsSpeaker ?? this.localTtsSpeaker,
        rate: rate ?? this.rate,
        pitch: pitch ?? this.pitch,
        volume: volume ?? this.volume,
        highlightCurrentSentence:
            highlightCurrentSentence ?? this.highlightCurrentSentence,
        autoScrollOnTts: autoScrollOnTts ?? this.autoScrollOnTts,
      );

  Map<String, dynamic> toMap() => {
        'id': 1,
        'engine': engine.name,
        'system_tts_locale': systemTtsLocale,
        'xfy_tts_voice': xfyTtsVoice,
        'local_tts_speaker': localTtsSpeaker,
        'rate': rate,
        'pitch': pitch,
        'volume': volume,
        'highlight_current_sentence': highlightCurrentSentence ? 1 : 0,
        'auto_scroll_on_tts': autoScrollOnTts ? 1 : 0,
      };

  factory TtsConfig.fromMap(Map<String, dynamic> map) => TtsConfig(
        engine: TtsEngine.values.firstWhere(
          (e) => e.name == (map['engine'] as String? ?? 'systemTts'),
          orElse: () => TtsEngine.systemTts,
        ),
        systemTtsLocale: map['system_tts_locale'] as String? ?? 'zh-CN',
        xfyTtsVoice: map['xfy_tts_voice'] as String? ?? 'x4_xiaoyan',
        localTtsSpeaker: map['local_tts_speaker'] as int? ?? 0,
        rate: (map['rate'] as num?)?.toDouble() ?? 1.0,
        pitch: (map['pitch'] as num?)?.toDouble() ?? 1.0,
        volume: (map['volume'] as num?)?.toDouble() ?? 1.0,
        highlightCurrentSentence:
            (map['highlight_current_sentence'] as int? ?? 1) == 1,
        autoScrollOnTts: (map['auto_scroll_on_tts'] as int? ?? 1) == 1,
      );
}

// 本地 VITS 音色列表（aishell3 模型，174个说话人，这里列出8个常用音色）
const kLocalTtsSpeakers = [
  (21, '音色A'),
  (41, '音色B'),
  (45, '音色C'),
  (66, '音色D'),
  (0, '音色1'),
  (10, '音色2'),
  (30, '音色3'),
  (50, '音色4'),
  (100, '音色5'),
  (130, '音色6'),
];

// 讯飞 TTS 音色列表（需在讯飞开放平台开通对应音色）
// 免费：xiaoyan、aisjiuxu；其余需在讯飞平台开通
const kXfyTtsVoices = [
  ('x4_putongnvqingnian_talk', '静怡（试用）'),
  ('x4_yezi', '小露'),
  ('x4_xiaoyan', '小燕'),
  ('aisjiuxu', '许久'),
  ('aisxping', '萍萍'),
  ('aisjinger', '小婧'),
  ('aisbabyxu', '许小宝'),
  ('xiaofeng', '晓峰'),
  ('vixy', '小研'),
  ('vixq', '小琪'),
  ('xiaoyu', '小宇'),
];

