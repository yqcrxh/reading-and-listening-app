import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/database/dao/app_settings_dao.dart';
import '../data/models/app_settings.dart';

final appSettingsDaoProvider =
    Provider<AppSettingsDao>((ref) => AppSettingsDao());

final appSettingsProvider =
    AsyncNotifierProvider<AppSettingsNotifier, AppSettings>(
        AppSettingsNotifier.new);

class AppSettingsNotifier extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() async {
    final dao = ref.watch(appSettingsDaoProvider);
    return dao.get();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final current = state.valueOrNull ?? const AppSettings();
    final updated = current.copyWith(themeMode: mode);
    state = AsyncData(updated);
    await ref.read(appSettingsDaoProvider).save(updated);
  }

  Future<void> setReaderBgColor(int color) async {
    final current = state.valueOrNull ?? const AppSettings();
    final updated = current.copyWith(readerBgColor: color);
    state = AsyncData(updated);
    await ref.read(appSettingsDaoProvider).save(updated);
  }
}
