import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../data/models/app_settings.dart';
import '../../../providers/app_settings_provider.dart';

// 预设阅读底色
const _bgColors = [
  (label: '默认', color: 0),
  (label: '米黄', color: 0xFFF5F0E8),
  (label: '浅绿', color: 0xFFE8F5E9),
  (label: '护眼', color: 0xFFCCE8CC),
  (label: '深灰', color: 0xFF2C2C2C),
  (label: '纯黑', color: 0xFF000000),
];

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(appSettingsProvider);
    final settings = settingsAsync.valueOrNull ?? const AppSettings();

    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        children: [
          // ── 显示设置 ──
          const _SectionHeader('显示设置'),
          // 主题模式
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('主题模式',
                    style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 8),
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(Icons.brightness_auto),
                        label: Text('跟随系统')),
                    ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(Icons.light_mode),
                        label: Text('浅色')),
                    ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(Icons.dark_mode),
                        label: Text('深色')),
                  ],
                  selected: {settings.themeMode},
                  onSelectionChanged: (s) =>
                      ref.read(appSettingsProvider.notifier).setThemeMode(s.first),
                ),
              ],
            ),
          ),
          // 阅读底色
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('阅读底色',
                    style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 8),
                Row(
                  children: _bgColors.map((opt) {
                    final isSelected = settings.readerBgColor == opt.color;
                    return Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: GestureDetector(
                        onTap: () => ref
                            .read(appSettingsProvider.notifier)
                            .setReaderBgColor(opt.color),
                        child: Column(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: opt.color == 0
                                    ? Theme.of(context).colorScheme.surface
                                    : Color(opt.color),
                                border: Border.all(
                                  color: isSelected
                                      ? Theme.of(context).colorScheme.primary
                                      : Theme.of(context).dividerColor,
                                  width: isSelected ? 2.5 : 1,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: isSelected
                                  ? Icon(Icons.check,
                                      size: 18,
                                      color: opt.color == 0 ||
                                              opt.color == 0xFFF5F0E8 ||
                                              opt.color == 0xFFE8F5E9 ||
                                              opt.color == 0xFFCCE8CC
                                          ? Colors.black87
                                          : Colors.white)
                                  : null,
                            ),
                            const SizedBox(height: 4),
                            Text(opt.label,
                                style: const TextStyle(fontSize: 11)),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          const Divider(),

          // ── 朗读设置 ──
          const _SectionHeader('朗读设置'),
          const ListTile(
            title: Text('语音引擎 / 音色 / 语速'),
            subtitle: Text('在阅读页点击耳机图标进行设置'),
            leading: Icon(Icons.headphones_outlined),
          ),

          const Divider(),
          const _SectionHeader('关于'),
          const ListTile(
            title: Text('梅贾的窃魂卷'),
            subtitle: Text('版本 1.0.0'),
          ),
        ],
      ),
    );
  }

}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title,
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
    );
  }
}
