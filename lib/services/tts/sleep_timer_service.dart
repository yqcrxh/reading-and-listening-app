import 'dart:async';

class SleepTimerService {
  Timer? _timer;
  Timer? _tickTimer;
  Duration? _remaining;
  VoidCallbackFn? _onExpire;

  final _remainingController = StreamController<Duration?>.broadcast();
  Stream<Duration?> get remainingStream => _remainingController.stream;
  Duration? get remaining => _remaining;

  void start(Duration duration, VoidCallbackFn onExpire) {
    cancel();
    _remaining = duration;
    _onExpire = onExpire;
    _remainingController.add(_remaining);

    // 倒计时每秒更新
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_remaining == null) return;
      _remaining = _remaining! - const Duration(seconds: 1);
      _remainingController.add(_remaining);
      if (_remaining!.inSeconds <= 0) {
        cancel();
        _onExpire?.call();
      }
    });
  }

  void cancel() {
    _timer?.cancel();
    _tickTimer?.cancel();
    _timer = null;
    _tickTimer = null;
    _remaining = null;
    _remainingController.add(null);
  }

  bool get isActive => _remaining != null;

  void dispose() {
    cancel();
    _remainingController.close();
  }
}

typedef VoidCallbackFn = void Function();
