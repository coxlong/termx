import 'package:flutter/services.dart';

class TerminalPlatform {
  static const channel = MethodChannel('io.github.coxlong.termx/terminal');

  static Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<void> requestNotificationPermission() =>
      _invoke<void>('requestNotificationPermission');

  static Future<String?> takeNotificationTab() =>
      _invoke<String>('takeNotificationTab');

  static Future<bool> openLink(Uri uri) async =>
      await _invoke<bool>('openLink', uri.toString()) ?? false;

  static Future<void> showProgress({
    required String tabId,
    required String title,
    required String text,
    required String publicText,
    required DateTime startedAt,
    required int? progress,
    required bool running,
  }) => _invoke<void>('showProgress', {
    'tabId': tabId,
    'title': title,
    'text': text,
    'publicText': publicText,
    'startedAt': startedAt.millisecondsSinceEpoch,
    'progress': progress,
    'running': running,
  });

  static Future<void> clearProgress() => _invoke<void>('clearProgress');

  static Future<void> showAlert({
    required String tabId,
    required String title,
    required String text,
    required String publicText,
  }) => _invoke<void>('showAlert', {
    'tabId': tabId,
    'title': title,
    'text': text,
    'publicText': publicText,
  });
}
