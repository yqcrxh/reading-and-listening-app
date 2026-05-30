import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'providers/app_settings_provider.dart';
import 'providers/tts_providers.dart';
import 'ui/screens/shelf/shelf_screen.dart';
import 'ui/screens/reader/reader_screen.dart';
import 'ui/screens/settings/settings_screen.dart';

class ReadingApp extends ConsumerStatefulWidget {
  const ReadingApp({super.key});

  @override
  ConsumerState<ReadingApp> createState() => _ReadingAppState();
}

class _ReadingAppState extends ConsumerState<ReadingApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _router = GoRouter(
      observers: [_TtsRouteObserver(ref)],
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const ShelfScreen(),
        ),
        GoRoute(
          path: '/reader/:bookId',
          builder: (context, state) =>
              ReaderScreen(bookId: state.pathParameters['bookId']!),
        ),
        GoRoute(
          path: '/settings',
          builder: (context, state) => const SettingsScreen(),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(appSettingsProvider).valueOrNull?.themeMode
        ?? ThemeMode.system;

    return MaterialApp.router(
      title: '梅贾的窃魂卷',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF5B7FA6),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(centerTitle: false, elevation: 0),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF5B7FA6),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(centerTitle: false, elevation: 0),
      ),
      themeMode: themeMode,
      routerConfig: _router,
    );
  }
}

// 路由观察者：任意路由被 pop 时停止 TTS
class _TtsRouteObserver extends NavigatorObserver {
  final WidgetRef ref;
  _TtsRouteObserver(this.ref);

  @override
  void didPop(Route route, Route? previousRoute) {
    // 只有阅读器页面本身被 pop（返回书架）时才停止 TTS
    // 底部弹窗关闭时 route.settings.name 为 null，不触发
    final name = route.settings.name ?? '';
    if (name.startsWith('/reader/')) {
      ref.read(ttsServiceProvider).stop();
    }
  }
}
