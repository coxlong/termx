import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme/terminal_palettes.dart';
import 'theme/termx_tokens.dart';

@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.colorway = TermxColorway.iris,
    this.terminalPalette = TerminalPaletteId.adaptive,
    this.fontSize = 13.5,
    this.hapticFeedback = true,
    this.showExtraKeys = true,
    this.allowRemoteClipboard = false,
    this.defaultTmux = true,
    this.showSafeZones = false,
  });

  static const double minFontSize = 9.0;
  static const double maxFontSize = 24.0;
  static const double fontSizeStep = 0.5;

  final ThemeMode themeMode;
  final TermxColorway colorway;
  final TerminalPaletteId terminalPalette;
  final double fontSize;
  final bool hapticFeedback;
  final bool showExtraKeys;
  final bool allowRemoteClipboard;
  final bool defaultTmux;
  final bool showSafeZones;

  AppSettings copyWith({
    ThemeMode? themeMode,
    TermxColorway? colorway,
    TerminalPaletteId? terminalPalette,
    double? fontSize,
    bool? hapticFeedback,
    bool? showExtraKeys,
    bool? allowRemoteClipboard,
    bool? defaultTmux,
    bool? showSafeZones,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    colorway: colorway ?? this.colorway,
    terminalPalette: terminalPalette ?? this.terminalPalette,
    fontSize: (fontSize ?? this.fontSize).clamp(minFontSize, maxFontSize),
    hapticFeedback: hapticFeedback ?? this.hapticFeedback,
    showExtraKeys: showExtraKeys ?? this.showExtraKeys,
    allowRemoteClipboard: allowRemoteClipboard ?? this.allowRemoteClipboard,
    defaultTmux: defaultTmux ?? this.defaultTmux,
    showSafeZones: showSafeZones ?? this.showSafeZones,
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
  static const _paletteKey = 'termx.settings.terminalPalette';
  static const _fontSizeKey = 'termx.settings.fontSize';
  static const _hapticKey = 'termx.settings.hapticFeedback';
  static const _extraKeysKey = 'termx.settings.showExtraKeys';
  static const _remoteClipboardKey = 'termx.settings.allowRemoteClipboard';
  static const _defaultTmuxKey = 'termx.settings.defaultTmux';
  static const _safeZonesKey = 'termx.settings.showSafeZones';

  late final _preferences = SharedPreferencesAsync();
  final bool persist;
  final Future<AppSettings?> Function()? loader;
  final Future<void> Function(AppSettings value)? saver;

  AppSettings _settings;
  bool _hasLocalMutation = false;
  bool _savingInFlight = false;
  bool _saveDirty = false;
  bool _disposed = false;
  Completer<void>? _flushCompleter;

  AppSettings get settings => _settings;

  Future<void> load() async {
    if (!persist && loader == null) return;
    try {
      final loaded = loader != null
          ? await loader!()
          : await _loadFromPreferences();
      if (_disposed || _hasLocalMutation || loaded == null) return;
      _settings = loaded;
      notifyListeners();
    } catch (_) {
      // Keep defaults if preferences cannot be read.
    }
  }

  Future<AppSettings> _loadFromPreferences() async {
    final themeModeName = await _preferences.getString(_themeModeKey);
    final colorwayName = await _preferences.getString(_colorwayKey);
    final paletteName = await _preferences.getString(_paletteKey);
    final fontSize = await _preferences.getDouble(_fontSizeKey);
    final haptic = await _preferences.getBool(_hapticKey);
    final showExtraKeys = await _preferences.getBool(_extraKeysKey);
    final allowRemoteClipboard = await _preferences.getBool(
      _remoteClipboardKey,
    );
    final defaultTmux = await _preferences.getBool(_defaultTmuxKey);
    final showSafeZones = await _preferences.getBool(_safeZonesKey);
    return _settings.copyWith(
      themeMode: _parseEnum(ThemeMode.values, themeModeName),
      colorway: _parseEnum(TermxColorway.values, colorwayName),
      terminalPalette: _parseEnum(TerminalPaletteId.values, paletteName),
      fontSize: fontSize,
      hapticFeedback: haptic,
      showExtraKeys: showExtraKeys,
      allowRemoteClipboard: allowRemoteClipboard,
      defaultTmux: defaultTmux,
      showSafeZones: showSafeZones,
    );
  }

  void update(AppSettings Function(AppSettings current) transform) {
    final next = transform(_settings);
    if (next.themeMode == _settings.themeMode &&
        next.colorway == _settings.colorway &&
        next.terminalPalette == _settings.terminalPalette &&
        next.fontSize == _settings.fontSize &&
        next.hapticFeedback == _settings.hapticFeedback &&
        next.showExtraKeys == _settings.showExtraKeys &&
        next.allowRemoteClipboard == _settings.allowRemoteClipboard &&
        next.defaultTmux == _settings.defaultTmux &&
        next.showSafeZones == _settings.showSafeZones) {
      return;
    }
    _hasLocalMutation = true;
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

  void setShowSafeZones(bool enabled) =>
      update((s) => s.copyWith(showSafeZones: enabled));

  /// Waits for any queued serialized persistence writes to finish.
  Future<void> flush() => _flushCompleter?.future ?? Future.value();

  void _scheduleSave() {
    _saveDirty = true;
    _flushCompleter ??= Completer<void>();
    if (_savingInFlight) return;
    _savingInFlight = true;
    unawaited(_drainSaves());
  }

  Future<void> _drainSaves() async {
    try {
      while (_saveDirty) {
        _saveDirty = false;
        final snapshot = _settings;
        await _save(snapshot);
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
    try {
      if (saver != null) {
        await saver!(value);
        return;
      }
      await Future.wait([
        _preferences.setString(_themeModeKey, value.themeMode.name),
        _preferences.setString(_colorwayKey, value.colorway.name),
        _preferences.setString(_paletteKey, value.terminalPalette.name),
        _preferences.setDouble(_fontSizeKey, value.fontSize),
        _preferences.setBool(_hapticKey, value.hapticFeedback),
        _preferences.setBool(_extraKeysKey, value.showExtraKeys),
        _preferences.setBool(_remoteClipboardKey, value.allowRemoteClipboard),
        _preferences.setBool(_defaultTmuxKey, value.defaultTmux),
        _preferences.setBool(_safeZonesKey, value.showSafeZones),
      ]);
    } catch (_) {
      // Non-fatal persistence failure.
    }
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
