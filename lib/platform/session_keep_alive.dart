import 'package:flutter/services.dart';

/// Native platform bridge for terminal wake-lock (`keepScreenOn`) and
/// Android foreground-service keep-alive notification during active SSH sessions.
class SessionKeepAliveBridge {
  SessionKeepAliveBridge({MethodChannel? channel})
    : _channel = channel ?? _defaultChannel;

  static const _defaultChannel = MethodChannel(
    'io.github.coxlong.termx/keepalive',
  );

  final MethodChannel _channel;
  bool? _lastScreenOn;
  bool? _lastKeepAliveActive;
  int? _lastCount;
  String? _lastTitle;

  Future<void> setKeepScreenOn(bool enabled) async {
    if (_lastScreenOn == enabled) return;
    _lastScreenOn = enabled;
    try {
      await _channel.invokeMethod<void>('setKeepScreenOn', {
        'enabled': enabled,
      });
    } on MissingPluginException {
      // Unsupported platform or unit test environment.
    } catch (_) {}
  }

  Future<void> updateKeepAlive({
    required bool active,
    required int sessionCount,
    required String title,
    required String body,
  }) async {
    final effectiveActive = active && sessionCount > 0;
    if (_lastKeepAliveActive == effectiveActive &&
        (!effectiveActive ||
            (_lastCount == sessionCount && _lastTitle == title))) {
      return;
    }
    _lastKeepAliveActive = effectiveActive;
    _lastCount = sessionCount;
    _lastTitle = title;
    try {
      await _channel.invokeMethod<void>('updateKeepAlive', {
        'active': effectiveActive,
        'count': sessionCount,
        'title': title,
        'body': body,
      });
    } on MissingPluginException {
      // Unsupported platform or unit test environment.
    } catch (_) {}
  }

  Future<void> dispose() async {
    await Future.wait([
      setKeepScreenOn(false),
      updateKeepAlive(active: false, sessionCount: 0, title: '', body: ''),
    ]);
  }
}
