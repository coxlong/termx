import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n/termx_l10n.dart';
import 'theme/terminal_palettes.dart';
import 'theme/termx_tokens.dart';

@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.colorway = TermxColorway.neutral,
    this.language = TermxLanguage.system,
    this.terminalPalette = TerminalPaletteId.adaptive,
    this.fontSize = 13.5,
    this.hapticFeedback = true,
    this.showExtraKeys = true,
    this.allowRemoteClipboard = false,
    this.keepScreenOn = false,
    this.backgroundKeepAlive = true,
    this.gestureTipDismissed = false,
  });

  static const double minFontSize = 9.0;
  static const double maxFontSize = 24.0;
  static const double fontSizeStep = 0.5;

  final ThemeMode themeMode;
  final TermxColorway colorway;
  final TermxLanguage language;
  final TerminalPaletteId terminalPalette;
  final double fontSize;
  final bool hapticFeedback;
  final bool showExtraKeys;
  final bool allowRemoteClipboard;
  final bool keepScreenOn;
  final bool backgroundKeepAlive;
  final bool gestureTipDismissed;

  AppSettings copyWith({
    ThemeMode? themeMode,
    TermxColorway? colorway,
    TermxLanguage? language,
    TerminalPaletteId? terminalPalette,
    double? fontSize,
    bool? hapticFeedback,
    bool? showExtraKeys,
    bool? allowRemoteClipboard,
    bool? keepScreenOn,
    bool? backgroundKeepAlive,
    bool? gestureTipDismissed,
  }) {
    final rawFont = fontSize ?? this.fontSize;
    final safeFont = rawFont.isFinite ? rawFont : this.fontSize;
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      colorway: colorway ?? this.colorway,
      language: language ?? this.language,
      terminalPalette: terminalPalette ?? this.terminalPalette,
      fontSize: safeFont.clamp(minFontSize, maxFontSize),
      hapticFeedback: hapticFeedback ?? this.hapticFeedback,
      showExtraKeys: showExtraKeys ?? this.showExtraKeys,
      allowRemoteClipboard: allowRemoteClipboard ?? this.allowRemoteClipboard,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      backgroundKeepAlive: backgroundKeepAlive ?? this.backgroundKeepAlive,
      gestureTipDismissed: gestureTipDismissed ?? this.gestureTipDismissed,
    );
  }
}

class SettingsController extends ChangeNotifier {
  SettingsController({
    AppSettings initial = const AppSettings(),
    this.persist = true,
    this.loader,
    this.saver,
  }) : _settings = initial;

  static const _themeModeKey = 'termx.settings.themeMode';
  static const _colorwayKey = 'termx.settings.themeFamily';
  static const _languageKey = 'termx.settings.language';
  static const _paletteKey = 'termx.settings.ansiPalette';
  static const _fontSizeKey = 'termx.settings.fontSize';
  static const _hapticKey = 'termx.settings.hapticFeedback';
  static const _extraKeysKey = 'termx.settings.showExtraKeys';
  static const _remoteClipboardKey = 'termx.settings.allowRemoteClipboard';
  static const _keepScreenOnKey = 'termx.settings.keepScreenOn';
  static const _backgroundKeepAliveKey = 'termx.settings.backgroundKeepAlive';
  static const _gestureTipDismissedKey = 'termx.settings.gestureTipDismissed';

  late final _preferences = SharedPreferencesAsync();
  final bool persist;
  final Future<AppSettings?> Function()? loader;
  final Future<void> Function(AppSettings value)? saver;

  AppSettings _settings;
  Future<void>? _loadFuture;
  bool _loading = false;
  final _pendingEdits = <AppSettings Function(AppSettings)>[];
  bool saveFailed = false;
  bool _savingInFlight = false;
  bool _saveDirty = false;
  bool _disposed = false;
  Completer<void>? _flushCompleter;

  AppSettings get settings => _settings;

  Future<void> load() => _loadFuture ??= _load().catchError((Object _) {
    _loadFuture = null;
  });

  Future<void> _load() async {
    if (!persist && loader == null) return;
    _loading = true;
    try {
      final loaded = loader != null
          ? await loader!()
          : await _loadFromPreferences();
      if (_disposed || loaded == null) return;
      _settings = _pendingEdits.fold(loaded, (value, edit) => edit(value));
      notifyListeners();
    } catch (_) {
      // Keep the current settings if preferences cannot be read.
    } finally {
      _pendingEdits.clear();
      _loading = false;
      if (_saveDirty) _scheduleSave();
    }
  }

  Future<T?> _readSafe<T>(Future<T?> Function() read) async {
    try {
      return await read();
    } catch (_) {
      return null;
    }
  }

  Future<AppSettings> _loadFromPreferences() async {
    final results = await Future.wait<Object?>([
      _readSafe(() => _preferences.getString(_themeModeKey)),
      _readSafe(() => _preferences.getString(_colorwayKey)),
      _readSafe(() => _preferences.getString(_languageKey)),
      _readSafe(() => _preferences.getString(_paletteKey)),
      _readSafe(() => _preferences.getDouble(_fontSizeKey)),
      _readSafe(() => _preferences.getBool(_hapticKey)),
      _readSafe(() => _preferences.getBool(_extraKeysKey)),
      _readSafe(() => _preferences.getBool(_remoteClipboardKey)),
      _readSafe(() => _preferences.getBool(_keepScreenOnKey)),
      _readSafe(() => _preferences.getBool(_backgroundKeepAliveKey)),
      _readSafe(() => _preferences.getBool(_gestureTipDismissedKey)),
    ]);
    return _settings.copyWith(
      themeMode: _parseEnum(ThemeMode.values, results[0] as String?),
      colorway: _parseEnum(TermxColorway.values, results[1] as String?),
      language: _parseEnum(TermxLanguage.values, results[2] as String?),
      terminalPalette: _parseEnum(
        TerminalPaletteId.values,
        results[3] as String?,
      ),
      fontSize: results[4] as double?,
      hapticFeedback: results[5] as bool?,
      showExtraKeys: results[6] as bool?,
      allowRemoteClipboard: results[7] as bool?,
      keepScreenOn: results[8] as bool?,
      backgroundKeepAlive: results[9] as bool?,
      gestureTipDismissed: results[10] as bool?,
    );
  }

  void update(AppSettings Function(AppSettings current) transform) {
    if (_disposed) return;
    final next = transform(_settings);
    if (next.themeMode == _settings.themeMode &&
        next.colorway == _settings.colorway &&
        next.language == _settings.language &&
        next.terminalPalette == _settings.terminalPalette &&
        next.fontSize == _settings.fontSize &&
        next.hapticFeedback == _settings.hapticFeedback &&
        next.showExtraKeys == _settings.showExtraKeys &&
        next.allowRemoteClipboard == _settings.allowRemoteClipboard &&
        next.keepScreenOn == _settings.keepScreenOn &&
        next.backgroundKeepAlive == _settings.backgroundKeepAlive &&
        next.gestureTipDismissed == _settings.gestureTipDismissed) {
      return;
    }
    if (_loading) {
      final previous = _settings;
      _pendingEdits.add(
        (loaded) => loaded.copyWith(
          themeMode: previous.themeMode != next.themeMode
              ? next.themeMode
              : null,
          colorway: previous.colorway != next.colorway ? next.colorway : null,
          language: previous.language != next.language ? next.language : null,
          terminalPalette: previous.terminalPalette != next.terminalPalette
              ? next.terminalPalette
              : null,
          fontSize: previous.fontSize != next.fontSize ? next.fontSize : null,
          hapticFeedback: previous.hapticFeedback != next.hapticFeedback
              ? next.hapticFeedback
              : null,
          showExtraKeys: previous.showExtraKeys != next.showExtraKeys
              ? next.showExtraKeys
              : null,
          allowRemoteClipboard:
              previous.allowRemoteClipboard != next.allowRemoteClipboard
              ? next.allowRemoteClipboard
              : null,
          keepScreenOn: previous.keepScreenOn != next.keepScreenOn
              ? next.keepScreenOn
              : null,
          backgroundKeepAlive:
              previous.backgroundKeepAlive != next.backgroundKeepAlive
              ? next.backgroundKeepAlive
              : null,
          gestureTipDismissed:
              previous.gestureTipDismissed != next.gestureTipDismissed
              ? next.gestureTipDismissed
              : null,
        ),
      );
    }
    _settings = next;
    notifyListeners();
    if (persist || saver != null) {
      _scheduleSave();
    }
  }

  void setThemeMode(ThemeMode mode) =>
      update((s) => s.copyWith(themeMode: mode));

  void setColorway(TermxColorway colorway) =>
      update((s) => s.copyWith(colorway: colorway));

  void setLanguage(TermxLanguage language) =>
      update((s) => s.copyWith(language: language));

  void setTerminalPalette(TerminalPaletteId palette) =>
      update((s) => s.copyWith(terminalPalette: palette));

  void setFontSize(double size) =>
      update((s) => s.copyWith(fontSize: (size * 2).round() / 2));

  void setHapticFeedback(bool enabled) =>
      update((s) => s.copyWith(hapticFeedback: enabled));

  void setShowExtraKeys(bool enabled) =>
      update((s) => s.copyWith(showExtraKeys: enabled));

  void setAllowRemoteClipboard(bool allowed) =>
      update((s) => s.copyWith(allowRemoteClipboard: allowed));

  void setKeepScreenOn(bool enabled) =>
      update((s) => s.copyWith(keepScreenOn: enabled));

  void setBackgroundKeepAlive(bool enabled) =>
      update((s) => s.copyWith(backgroundKeepAlive: enabled));

  void setGestureTipDismissed(bool dismissed) =>
      update((s) => s.copyWith(gestureTipDismissed: dismissed));

  Future<void> flush() => _flushCompleter?.future ?? Future.value();

  void retrySave() {
    if (!persist && saver == null) return;
    _scheduleSave();
  }

  void _scheduleSave() {
    _saveDirty = true;
    _flushCompleter ??= Completer<void>();
    if (_loading || _savingInFlight) return;
    _savingInFlight = true;
    unawaited(_drainSaves());
  }

  Future<void> _drainSaves() async {
    try {
      while (_saveDirty) {
        _saveDirty = false;
        final snapshot = _settings;
        var failed = false;
        try {
          await _save(snapshot);
        } catch (_) {
          failed = true;
        }
        if (saveFailed != failed) {
          saveFailed = failed;
          if (!_disposed) notifyListeners();
        }
      }
    } finally {
      _savingInFlight = false;
      final completer = _flushCompleter;
      _flushCompleter = null;
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
    }
  }

  Future<void> _save(AppSettings value) async {
    if (saver != null) {
      await saver!(value);
      return;
    }
    await Future.wait([
      _preferences.setString(_themeModeKey, value.themeMode.name),
      _preferences.setString(_colorwayKey, value.colorway.name),
      _preferences.setString(_languageKey, value.language.name),
      _preferences.setString(_paletteKey, value.terminalPalette.name),
      _preferences.setDouble(_fontSizeKey, value.fontSize),
      _preferences.setBool(_hapticKey, value.hapticFeedback),
      _preferences.setBool(_extraKeysKey, value.showExtraKeys),
      _preferences.setBool(_remoteClipboardKey, value.allowRemoteClipboard),
      _preferences.setBool(_keepScreenOnKey, value.keepScreenOn),
      _preferences.setBool(_backgroundKeepAliveKey, value.backgroundKeepAlive),
      _preferences.setBool(_gestureTipDismissedKey, value.gestureTipDismissed),
    ]);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  T? _parseEnum<T extends Enum>(List<T> values, String? name) {
    if (name == null) return null;
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }
}
