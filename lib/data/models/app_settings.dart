import 'package:flutter/material.dart';

class AppSettings {
  final ThemeMode themeMode;
  final int readerBgColor; // ARGB int，0 = 跟随主题默认色

  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.readerBgColor = 0,
  });

  AppSettings copyWith({ThemeMode? themeMode, int? readerBgColor}) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        readerBgColor: readerBgColor ?? this.readerBgColor,
      );

  Map<String, dynamic> toMap() => {
        'id': 1,
        'theme_mode': _themeModeToString(themeMode),
        'reader_bg_color': readerBgColor,
      };

  factory AppSettings.fromMap(Map<String, dynamic> map) => AppSettings(
        themeMode: _stringToThemeMode(map['theme_mode'] as String? ?? 'system'),
        readerBgColor: map['reader_bg_color'] as int? ?? 0,
      );

  static String _themeModeToString(ThemeMode m) => switch (m) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        _ => 'system',
      };

  static ThemeMode _stringToThemeMode(String s) => switch (s) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
}
