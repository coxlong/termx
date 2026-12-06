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
    this.colorway = TermxColorway.iris,
    this.language = TermxLanguage.system,
    this.terminalPalette = TerminalPaletteId.adaptive,
    this.fontSize = 13.5,
    this.hapticFeedback = true,
    this.showExtraKeys = true,
    this.allowRemoteClipboard = false,
    this.defaultTmux = true,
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
  final bool defaultTmux;

  AppSettings copyWith({
    ThemeMode? themeMode,
    TermxColorway? colorway,
    TermxLanguage? language,
    TerminalPaletteId? terminalPalette,
    double? fontSize,
    bool? hapticFeedback,
    bool? showExtraKeys,
    bool? allowRemoteClipboard,
    bool? defaultTmux,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    colorway: colorway ?? this.colorway,
    language: language ?? this.language,
    terminalPalette: terminalPalette ?? this.terminalPalette,
    fontSize: (fontSize ?? this.fontSize).clamp(minFontSize, maxFontSize),
    hapticFeedback: hapticFeedback ?? this.hapticFeedback,
    showExtraKeys: showExtraKeys ?? this.showExtraKeys,
    allowRemoteClipboard: allowRemoteClipboard ?? this.allowRemoteClipboard,
    defaultTmux: defaultTmux ?? this.defaultTmux,
  );
}

class SettingsController extends ChangeNotifier {
  SettingsController({
    AppSettings initial = const AppSettings(),
    this.persist = true,
    this.loader,
    this.saver,
  }) : _settings = initial;

  static const _themeModeKey = 'termx.settings.themeMode';
  static const _colorwayKey = 'termx.settings.colorway';
  static const _languageKey = 'termx.settings.language';
  static const _paletteKey = 'termx.settings.terminalPalette';
  static const _fontSizeKey = 'termx.settings.fontSize';
  static const _hapticKey = 'termx.settings.hapticFeedback';
  static const _extraKeysKey = 'termx.settings.showExtraKeys';
  static const _remoteClipboardKey = 'termx.settings.allowRemoteClipboard';
  static const _defaultTmuxKey = 'termx.settings.defaultTmux';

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

  Future<void> load() => _loadFuture ??= _load();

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

  Future<AppSettings> _loadFromPreferences() async {
    final themeModeName = await _preferences.getString(_themeModeKey);
    final colorwayName = await _preferences.getString(_colorwayKey);
    final languageName = await _preferences.getString(_languageKey);
    final paletteName = await _preferences.getString(_paletteKey);
    final fontSize = await _preferences.getDouble(_fontSizeKey);
    final haptic = await _preferences.getBool(_hapticKey);
    final showExtraKeys = await _preferences.getBool(_extraKeysKey);
    final allowRemoteClipboard = await _preferences.getBool(
      _remoteClipboardKey,
    );
    final defaultTmux = await _preferences.getBool(_defaultTmuxKey);
    return _settings.copyWith(
      themeMode: _parseEnum(ThemeMode.values, themeModeName),
      colorway: _parseEnum(TermxColorway.values, colorwayName),
      language: _parseEnum(TermxLanguage.values, languageName),
      terminalPalette: _parseEnum(TerminalPaletteId.values, paletteName),
      fontSize: fontSize,
      hapticFeedback: haptic,
      showExtraKeys: showExtraKeys,
      allowRemoteClipboard: allowRemoteClipboard,
      defaultTmux: defaultTmux,
    );
  }

  void update(AppSettings Function(AppSettings current) transform) {
    final next = transform(_settings);
    if (next.themeMode == _settings.themeMode &&
        next.colorway == _settings.colorway &&
        next.language == _settings.language &&
        next.terminalPalette == _settings.terminalPalette &&
        next.fontSize == _settings.fontSize &&
        next.hapticFeedback == _settings.hapticFeedback &&
        next.showExtraKeys == _settings.showExtraKeys &&
        next.allowRemoteClipboard == _settings.allowRemoteClipboard &&
        next.defaultTmux == _settings.defaultTmux) {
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
          defaultTmux: previous.defaultTmux != next.defaultTmux
              ? next.defaultTmux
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

  void setDefaultTmux(bool enabled) =>
      update((s) => s.copyWith(defaultTmux: enabled));

  Future<void> flush() => _flushCompleter?.future ?? Future.value();

  void retrySave() => _scheduleSave();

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
      _preferences.setBool(_defaultTmuxKey, value.defaultTmux),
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
