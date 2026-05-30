import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;
import 'app.dart';
import 'services/tts/tts_foreground_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  sherpa.initBindings();
  TtsForegroundService.init();
  runApp(
    const ProviderScope(
      child: ReadingApp(),
    ),
  );
}
