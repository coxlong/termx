import 'package:material_ui/material_ui.dart';
import 'package:xterm3/xterm.dart';

import 'termx_tokens.dart';

/// Complete terminal surface & floating chrome token bundle matching v0.4.0.
@immutable
class TermxTerminalChrome {
  const TermxTerminalChrome({
    required this.brightness,
    required this.bg,
    required this.ink,
    required this.muted,
    required this.user,
    required this.path,
    required this.ok,
    required this.warn,
    required this.err,
    required this.accent,
    required this.dock,
    required this.key,
    required this.tabActive,
    required this.dockActive,
    required this.line,
    required this.pillBg,
    required this.pillKey,
    required this.chrome,
    required this.chromeMuted,
  });

  final Brightness brightness;
  final Color bg;
  final Color ink;
  final Color muted;
  final Color user;
  final Color path;
  final Color ok;
  final Color warn;
  final Color err;
  final Color accent;
  final Color dock;
  final Color key;
  final Color tabActive;
  final Color dockActive;
  final Color line;
  final Color pillBg;
  final Color pillKey;
  final Color chrome;
  final Color chromeMuted;

  bool get isDark => brightness == Brightness.dark;

  List<BoxShadow> get pillShadow => isDark
      ? const [
          BoxShadow(
            color: Color(0xB8000000),
            blurRadius: 32,
            spreadRadius: -6,
            offset: Offset(0, 14),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x29191826),
            blurRadius: 28,
            spreadRadius: -6,
            offset: Offset(0, 10),
          ),
        ];

  Color get pillRing =>
      isDark ? const Color(0x18E6E0FF) : const Color(0x11191826);
}

/// All 10 curated WCAG-verified terminal palettes (1 Adaptive + 5 Dark + 4 Light).
/// Existing enum identifiers are preserved for seamless SharedPreferences migration.
enum TerminalPaletteId {
  adaptive('自动', isAdaptive: true),
  termxDark('曜石'),
  tokyoNight('Tokyo'),
  catppuccinMocha('Mocha'),
  gruvboxDark('Gruvbox'),
  nord('Nord'),
  termxLight('瓷白', isLight: true),
  snow('纯白', isLight: true),
  catppuccinLatte('Latte', isLight: true),
  solarizedLight('Solar', isLight: true);

  const TerminalPaletteId(
    this.label, {
    this.isLight = false,
    this.isAdaptive = false,
  });

  final String label;
  final bool isLight;
  final bool isAdaptive;

  Brightness resolvedBrightness(Brightness appBrightness) {
    if (isAdaptive) return appBrightness;
    return isLight ? Brightness.light : Brightness.dark;
  }

  TermxTerminalChrome resolveChrome(
    Brightness appBrightness, [
    TermxColorway colorway = TermxColorway.iris,
  ]) {
    if (isAdaptive) {
      return _adaptiveChrome(appBrightness, colorway);
    }
    return switch (this) {
      TerminalPaletteId.adaptive || TerminalPaletteId.termxDark => _obsidianChrome,
      TerminalPaletteId.tokyoNight => _tokyoChrome,
      TerminalPaletteId.catppuccinMocha => _mochaChrome,
      TerminalPaletteId.gruvboxDark => _gruvboxChrome,
      TerminalPaletteId.nord => _nordChrome,
      TerminalPaletteId.termxLight => _studioChrome,
      TerminalPaletteId.snow => _snowChrome,
      TerminalPaletteId.catppuccinLatte => _latteChrome,
      TerminalPaletteId.solarizedLight => _solarizedChrome,
    };
  }

  TerminalTheme resolve(
    Brightness appBrightness, [
    TermxColorway colorway = TermxColorway.iris,
  ]) {
    if (isAdaptive) {
      final chrome = _adaptiveChrome(appBrightness, colorway);
      final base = appBrightness == Brightness.light ? _studioTheme : _obsidianTheme;
      return TerminalTheme(
        cursor: chrome.accent,
        selection: chrome.accent.withValues(alpha: appBrightness == Brightness.light ? 0.28 : 0.34),
        foreground: chrome.ink,
        background: chrome.bg,
        black: base.black,
        red: chrome.err,
        green: chrome.user,
        yellow: chrome.warn,
        blue: base.blue,
        magenta: chrome.path,
        cyan: base.cyan,
        white: base.white,
        brightBlack: chrome.muted,
        brightRed: base.brightRed,
        brightGreen: base.brightGreen,
        brightYellow: base.brightYellow,
        brightBlue: base.brightBlue,
        brightMagenta: base.brightMagenta,
        brightCyan: base.brightCyan,
        brightWhite: base.brightWhite,
        searchHitBackground: base.searchHitBackground,
        searchHitBackgroundCurrent: base.searchHitBackgroundCurrent,
        searchHitForeground: chrome.bg,
      );
    }
    return switch (this) {
      TerminalPaletteId.adaptive || TerminalPaletteId.termxDark => _obsidianTheme,
      TerminalPaletteId.tokyoNight => _tokyoTheme,
      TerminalPaletteId.catppuccinMocha => _mochaTheme,
      TerminalPaletteId.gruvboxDark => _gruvboxTheme,
      TerminalPaletteId.nord => _nordTheme,
      TerminalPaletteId.termxLight => _studioTheme,
      TerminalPaletteId.snow => _snowTheme,
      TerminalPaletteId.catppuccinLatte => _latteTheme,
      TerminalPaletteId.solarizedLight => _solarizedTheme,
    };
  }
}

TermxTerminalChrome _adaptiveChrome(
  Brightness brightness,
  TermxColorway colorway,
) {
  final isDark = brightness == Brightness.dark;
  return switch ((isDark, colorway)) {
    (false, TermxColorway.iris) => _studioChrome,
    (true, TermxColorway.iris) => _obsidianChrome,
    (false, TermxColorway.sky) => const TermxTerminalChrome(
      brightness: Brightness.light,
      bg: Color(0xFFF9FCFF),
      ink: Color(0xFF1B1A28),
      muted: Color(0xFF64617A),
      user: Color(0xFF0F7B55),
      path: Color(0xFF1B6EC6),
      ok: Color(0xFF0F7B55),
      warn: Color(0xFFB45309),
      err: Color(0xFFC82341),
      accent: Color(0xFF1B6EC6),
      dock: Color(0xFFEDF3FA),
      key: Color(0xFFFFFFFF),
      tabActive: Color(0xFFFFFFFF),
      dockActive: Color(0x241B6EC6),
      line: Color(0x13221C48),
      pillBg: Color(0xF5FFFFFF),
      pillKey: Color(0xFFEDF3FA),
      chrome: Color(0xFF191826),
      chromeMuted: Color(0xFF525068),
    ),
    (true, TermxColorway.sky) => const TermxTerminalChrome(
      brightness: Brightness.dark,
      bg: Color(0xFF0B1018),
      ink: Color(0xFFF1EFF9),
      muted: Color(0xFF938EAC),
      user: Color(0xFF7CE0B5),
      path: Color(0xFF7CC2FF),
      ok: Color(0xFF7CE0B5),
      warn: Color(0xFFF6C85C),
      err: Color(0xFFF77D94),
      accent: Color(0xFF7CC2FF),
      dock: Color(0xFF141C28),
      key: Color(0xFF1E2A3C),
      tabActive: Color(0xFF26354B),
      dockActive: Color(0x387CC2FF),
      line: Color(0x16E6E0FF),
      pillBg: Color(0xF5141C28),
      pillKey: Color(0xFF233146),
      chrome: Color(0xFFF5F4FB),
      chromeMuted: Color(0xFFB0ABC6),
    ),
    (false, TermxColorway.mint) => const TermxTerminalChrome(
      brightness: Brightness.light,
      bg: Color(0xFFF9FCFA),
      ink: Color(0xFF1B1A28),
      muted: Color(0xFF64617A),
      user: Color(0xFF0D7D55),
      path: Color(0xFF0D7D55),
      ok: Color(0xFF0F7B55),
      warn: Color(0xFFB45309),
      err: Color(0xFFC82341),
      accent: Color(0xFF0D7D55),
      dock: Color(0xFFECF4EF),
      key: Color(0xFFFFFFFF),
      tabActive: Color(0xFFFFFFFF),
      dockActive: Color(0x240D7D55),
      line: Color(0x13221C48),
      pillBg: Color(0xF5FFFFFF),
      pillKey: Color(0xFFECF4EF),
      chrome: Color(0xFF191826),
      chromeMuted: Color(0xFF525068),
    ),
    (true, TermxColorway.mint) => const TermxTerminalChrome(
      brightness: Brightness.dark,
      bg: Color(0xFF0B120F),
      ink: Color(0xFFF1EFF9),
      muted: Color(0xFF938EAC),
      user: Color(0xFF7CE4B6),
      path: Color(0xFFD6F07A),
      ok: Color(0xFF7CE4B6),
      warn: Color(0xFFF6C85C),
      err: Color(0xFFF77D94),
      accent: Color(0xFF7CE4B6),
      dock: Color(0xFF141E19),
      key: Color(0xFF1D2B24),
      tabActive: Color(0xFF26382F),
      dockActive: Color(0x387CE4B6),
      line: Color(0x16E6E0FF),
      pillBg: Color(0xF5141E19),
      pillKey: Color(0xFF22342B),
      chrome: Color(0xFFF5F4FB),
      chromeMuted: Color(0xFFB0ABC6),
    ),
  };
}

const _obsidianChrome = TermxTerminalChrome(
  brightness: Brightness.dark,
  bg: Color(0xFF100F17),
  ink: Color(0xFFF1EFF9),
  muted: Color(0xFF938EAC),
  user: Color(0xFF7CE0B5),
  path: Color(0xFFBEB0FF),
  ok: Color(0xFF7CE0B5),
  warn: Color(0xFFF6C85C),
  err: Color(0xFFF77D94),
  accent: Color(0xFFBEB0FF),
  dock: Color(0xFF1A1824),
  key: Color(0xFF252233),
  tabActive: Color(0xFF2E2B40),
  dockActive: Color(0x38B8A8FF),
  line: Color(0x16E6E0FF),
  pillBg: Color(0xF51C1A28),
  pillKey: Color(0xFF2B283D),
  chrome: Color(0xFFF5F4FB),
  chromeMuted: Color(0xFFB0ABC6),
);

const _tokyoChrome = TermxTerminalChrome(
  brightness: Brightness.dark,
  bg: Color(0xFF1A1B26),
  ink: Color(0xFFC0CAF5),
  muted: Color(0xFF7F8AB5),
  user: Color(0xFF9ECE6A),
  path: Color(0xFF7AA2F7),
  ok: Color(0xFF9ECE6A),
  warn: Color(0xFFE0AF68),
  err: Color(0xFFF7768E),
  accent: Color(0xFF7AA2F7),
  dock: Color(0xFF212332),
  key: Color(0xFF2A2D40),
  tabActive: Color(0xFF2F344A),
  dockActive: Color(0x427AA2F7),
  line: Color(0x16E6E0FF),
  pillBg: Color(0xF51F212F),
  pillKey: Color(0xFF2C3046),
  chrome: Color(0xFFE8EDF4),
  chromeMuted: Color(0xFF9FAAC0),
);

const _mochaChrome = TermxTerminalChrome(
  brightness: Brightness.dark,
  bg: Color(0xFF1E1E2E),
  ink: Color(0xFFCDD6F4),
  muted: Color(0xFF8C92AE),
  user: Color(0xFFA6E3A1),
  path: Color(0xFF89B4FA),
  ok: Color(0xFFA6E3A1),
  warn: Color(0xFFF9E2AF),
  err: Color(0xFFF38BA8),
  accent: Color(0xFF89B4FA),
  dock: Color(0xFF252538),
  key: Color(0xFF303048),
  tabActive: Color(0xFF35354F),
  dockActive: Color(0x3D89B4FA),
  line: Color(0x16E6E0FF),
  pillBg: Color(0xF5242436),
  pillKey: Color(0xFF33334B),
  chrome: Color(0xFFE8EDF4),
  chromeMuted: Color(0xFFA4B0C4),
);

const _gruvboxChrome = TermxTerminalChrome(
  brightness: Brightness.dark,
  bg: Color(0xFF1D2021),
  ink: Color(0xFFEBDBB2),
  muted: Color(0xFFA39586),
  user: Color(0xFFB8BB26),
  path: Color(0xFF83A598),
  ok: Color(0xFFB8BB26),
  warn: Color(0xFFFABD2F),
  err: Color(0xFFFB4934),
  accent: Color(0xFF83A598),
  dock: Color(0xFF26292A),
  key: Color(0xFF323536),
  tabActive: Color(0xFF383B3D),
  dockActive: Color(0x4283A598),
  line: Color(0x18EBDBB2),
  pillBg: Color(0xF5282C2D),
  pillKey: Color(0xFF36393B),
  chrome: Color(0xFFEFE6CE),
  chromeMuted: Color(0xFFB2A696),
);

const _nordChrome = TermxTerminalChrome(
  brightness: Brightness.dark,
  bg: Color(0xFF1E242E),
  ink: Color(0xFFE5E9F0),
  muted: Color(0xFF8996AD),
  user: Color(0xFFA3BE8C),
  path: Color(0xFF88C0D0),
  ok: Color(0xFFA3BE8C),
  warn: Color(0xFFEBCB8B),
  err: Color(0xFFD08770),
  accent: Color(0xFF88C0D0),
  dock: Color(0xFF252C38),
  key: Color(0xFF2F3847),
  tabActive: Color(0xFF364052),
  dockActive: Color(0x3D88C0D0),
  line: Color(0x18E5E9F0),
  pillBg: Color(0xF5262E3B),
  pillKey: Color(0xFF343E4F),
  chrome: Color(0xFFECEFF4),
  chromeMuted: Color(0xFFA8B4C7),
);

const _studioChrome = TermxTerminalChrome(
  brightness: Brightness.light,
  bg: Color(0xFFFBFAFE),
  ink: Color(0xFF1B1A28),
  muted: Color(0xFF64617A),
  user: Color(0xFF0F7B55),
  path: Color(0xFF5C49D6),
  ok: Color(0xFF0F7B55),
  warn: Color(0xFFB45309),
  err: Color(0xFFC82341),
  accent: Color(0xFF5C49D6),
  dock: Color(0xFFF0EFF8),
  key: Color(0xFFFFFFFF),
  tabActive: Color(0xFFFFFFFF),
  dockActive: Color(0x245C49D6),
  line: Color(0x13221C48),
  pillBg: Color(0xF5FFFFFF),
  pillKey: Color(0xFFF0EFF8),
  chrome: Color(0xFF191826),
  chromeMuted: Color(0xFF525068),
);

const _snowChrome = TermxTerminalChrome(
  brightness: Brightness.light,
  bg: Color(0xFFFFFFFF),
  ink: Color(0xFF111827),
  muted: Color(0xFF626B7C),
  user: Color(0xFF047857),
  path: Color(0xFF1D4ED8),
  ok: Color(0xFF047857),
  warn: Color(0xFFB45309),
  err: Color(0xFFDC2626),
  accent: Color(0xFF1D4ED8),
  dock: Color(0xFFF3F4F6),
  key: Color(0xFFFFFFFF),
  tabActive: Color(0xFFFFFFFF),
  dockActive: Color(0x211D4ED8),
  line: Color(0x12111827),
  pillBg: Color(0xF5F9FAFB),
  pillKey: Color(0xFFECEEF2),
  chrome: Color(0xFF111827),
  chromeMuted: Color(0xFF4B5563),
);

const _latteChrome = TermxTerminalChrome(
  brightness: Brightness.light,
  bg: Color(0xFFEFF1F5),
  ink: Color(0xFF4C4F69),
  muted: Color(0xFF5E6278),
  user: Color(0xFF40A02B),
  path: Color(0xFF1E66F5),
  ok: Color(0xFF40A02B),
  warn: Color(0xFFDF8E1D),
  err: Color(0xFFD20F39),
  accent: Color(0xFF1E66F5),
  dock: Color(0xFFE4E7EE),
  key: Color(0xFFF7F8FB),
  tabActive: Color(0xFFF9FAFC),
  dockActive: Color(0x241E66F5),
  line: Color(0x142C2F44),
  pillBg: Color(0xF5FFFFFF),
  pillKey: Color(0xFFE4E7EE),
  chrome: Color(0xFF2C2F44),
  chromeMuted: Color(0xFF555972),
);

const _solarizedChrome = TermxTerminalChrome(
  brightness: Brightness.light,
  bg: Color(0xFFFDF6E3),
  ink: Color(0xFF586E75),
  muted: Color(0xFF5C6F75),
  user: Color(0xFF859900),
  path: Color(0xFF268BD2),
  ok: Color(0xFF859900),
  warn: Color(0xFFB58900),
  err: Color(0xFFDC322F),
  accent: Color(0xFF268BD2),
  dock: Color(0xFFF4ECD4),
  key: Color(0xFFFFFBF0),
  tabActive: Color(0xFFFFFDF7),
  dockActive: Color(0x29268BD2),
  line: Color(0x182F4046),
  pillBg: Color(0xF5FFFAEB),
  pillKey: Color(0xFFF0E6CA),
  chrome: Color(0xFF2F4046),
  chromeMuted: Color(0xFF586E75),
);

const _obsidianTheme = TerminalTheme(
  cursor: Color(0xFFBEB0FF),
  selection: Color(0x55B8A8FF),
  foreground: Color(0xFFF1EFF9),
  background: Color(0xFF100F17),
  black: Color(0xFF252233),
  red: Color(0xFFF77D94),
  green: Color(0xFF7CE0B5),
  yellow: Color(0xFFF6C85C),
  blue: Color(0xFF94B4F5),
  magenta: Color(0xFFBEB0FF),
  cyan: Color(0xFF8ED5D5),
  white: Color(0xFFD6D3E3),
  brightBlack: Color(0xFF938EAC),
  brightRed: Color(0xFFF9A1B2),
  brightGreen: Color(0xFFA7EBD0),
  brightYellow: Color(0xFFF9DC8D),
  brightBlue: Color(0xFFB4CCFA),
  brightMagenta: Color(0xFFD6CCFF),
  brightCyan: Color(0xFFB0E6E6),
  brightWhite: Color(0xFFF5F4FB),
  searchHitBackground: Color(0x66F6C85C),
  searchHitBackgroundCurrent: Color(0xCCBEB0FF),
  searchHitForeground: Color(0xFF100F17),
);

const _tokyoTheme = TerminalTheme(
  cursor: Color(0xFF7AA2F7),
  selection: Color(0x5533467C),
  foreground: Color(0xFFC0CAF5),
  background: Color(0xFF1A1B26),
  black: Color(0xFF15161E),
  red: Color(0xFFF7768E),
  green: Color(0xFF9ECE6A),
  yellow: Color(0xFFE0AF68),
  blue: Color(0xFF7AA2F7),
  magenta: Color(0xFFBB9AF7),
  cyan: Color(0xFF7DCFFF),
  white: Color(0xFFA9B1D6),
  brightBlack: Color(0xFF7F8AB5),
  brightRed: Color(0xFFFF899D),
  brightGreen: Color(0xFFB9F27C),
  brightYellow: Color(0xFFFFC777),
  brightBlue: Color(0xFF8DB0FF),
  brightMagenta: Color(0xFFC099FF),
  brightCyan: Color(0xFFB4F9F8),
  brightWhite: Color(0xFFC0CAF5),
  searchHitBackground: Color(0x66E0AF68),
  searchHitBackgroundCurrent: Color(0xCC7AA2F7),
  searchHitForeground: Color(0xFF1A1B26),
);

const _mochaTheme = TerminalTheme(
  cursor: Color(0xFF89B4FA),
  selection: Color(0x55585B70),
  foreground: Color(0xFFCDD6F4),
  background: Color(0xFF1E1E2E),
  black: Color(0xFF45475A),
  red: Color(0xFFF38BA8),
  green: Color(0xFFA6E3A1),
  yellow: Color(0xFFF9E2AF),
  blue: Color(0xFF89B4FA),
  magenta: Color(0xFFF5C2E7),
  cyan: Color(0xFF94E2D5),
  white: Color(0xFFBAC2DE),
  brightBlack: Color(0xFF8C92AE),
  brightRed: Color(0xFFF38BA8),
  brightGreen: Color(0xFFA6E3A1),
  brightYellow: Color(0xFFF9E2AF),
  brightBlue: Color(0xFF89B4FA),
  brightMagenta: Color(0xFFF5C2E7),
  brightCyan: Color(0xFF94E2D5),
  brightWhite: Color(0xFFA6ADC8),
  searchHitBackground: Color(0x66F9E2AF),
  searchHitBackgroundCurrent: Color(0xCC94E2D5),
  searchHitForeground: Color(0xFF1E1E2E),
);

const _gruvboxTheme = TerminalTheme(
  cursor: Color(0xFF83A598),
  selection: Color(0x55665C54),
  foreground: Color(0xFFEBDBB2),
  background: Color(0xFF1D2021),
  black: Color(0xFF282828),
  red: Color(0xFFFB4934),
  green: Color(0xFFB8BB26),
  yellow: Color(0xFFFABD2F),
  blue: Color(0xFF83A598),
  magenta: Color(0xFFD3869B),
  cyan: Color(0xFF8EC07C),
  white: Color(0xFFA89984),
  brightBlack: Color(0xFFA39586),
  brightRed: Color(0xFFFB4934),
  brightGreen: Color(0xFFB8BB26),
  brightYellow: Color(0xFFFABD2F),
  brightBlue: Color(0xFF83A598),
  brightMagenta: Color(0xFFD3869B),
  brightCyan: Color(0xFF8EC07C),
  brightWhite: Color(0xFFEBDBB2),
  searchHitBackground: Color(0x66FABD2F),
  searchHitBackgroundCurrent: Color(0xCC8EC07C),
  searchHitForeground: Color(0xFF1D2021),
);

const _nordTheme = TerminalTheme(
  cursor: Color(0xFF88C0D0),
  selection: Color(0x55434C5E),
  foreground: Color(0xFFE5E9F0),
  background: Color(0xFF1E242E),
  black: Color(0xFF3B4252),
  red: Color(0xFFBF616A),
  green: Color(0xFFA3BE8C),
  yellow: Color(0xFFEBCB8B),
  blue: Color(0xFF81A1C1),
  magenta: Color(0xFFB48EAD),
  cyan: Color(0xFF88C0D0),
  white: Color(0xFFE5E9F0),
  brightBlack: Color(0xFF8996AD),
  brightRed: Color(0xFFD08770),
  brightGreen: Color(0xFFA3BE8C),
  brightYellow: Color(0xFFEBCB8B),
  brightBlue: Color(0xFF88C0D0),
  brightMagenta: Color(0xFFB48EAD),
  brightCyan: Color(0xFF8FBCBB),
  brightWhite: Color(0xFFECEFF4),
  searchHitBackground: Color(0x66EBCB8B),
  searchHitBackgroundCurrent: Color(0xCC88C0D0),
  searchHitForeground: Color(0xFF1E242E),
);

const _studioTheme = TerminalTheme(
  cursor: Color(0xFF5C49D6),
  selection: Color(0x405C49D6),
  foreground: Color(0xFF1B1A28),
  background: Color(0xFFFBFAFE),
  black: Color(0xFF272432),
  red: Color(0xFFC82341),
  green: Color(0xFF0F7B55),
  yellow: Color(0xFFB45309),
  blue: Color(0xFF2D5EC7),
  magenta: Color(0xFF5C49D6),
  cyan: Color(0xFF157685),
  white: Color(0xFF64617A),
  brightBlack: Color(0xFF64617A),
  brightRed: Color(0xFFDD4B63),
  brightGreen: Color(0xFF16A672),
  brightYellow: Color(0xFFC26A0A),
  brightBlue: Color(0xFF4273DC),
  brightMagenta: Color(0xFF7A67F2),
  brightCyan: Color(0xFF1D8C9E),
  brightWhite: Color(0xFF191826),
  searchHitBackground: Color(0x55F6C85C),
  searchHitBackgroundCurrent: Color(0xAA7A67F2),
  searchHitForeground: Color(0xFFFBFAFE),
);

const _snowTheme = TerminalTheme(
  cursor: Color(0xFF1D4ED8),
  selection: Color(0x381D4ED8),
  foreground: Color(0xFF111827),
  background: Color(0xFFFFFFFF),
  black: Color(0xFF111827),
  red: Color(0xFFDC2626),
  green: Color(0xFF047857),
  yellow: Color(0xFFB45309),
  blue: Color(0xFF1D4ED8),
  magenta: Color(0xFF7C3AED),
  cyan: Color(0xFF0E7490),
  white: Color(0xFF626B7C),
  brightBlack: Color(0xFF626B7C),
  brightRed: Color(0xFFEF4444),
  brightGreen: Color(0xFF059669),
  brightYellow: Color(0xFFD97706),
  brightBlue: Color(0xFF2563EB),
  brightMagenta: Color(0xFF8B5CF6),
  brightCyan: Color(0xFF0891B2),
  brightWhite: Color(0xFF111827),
  searchHitBackground: Color(0x55FBBF24),
  searchHitBackgroundCurrent: Color(0xAA2563EB),
  searchHitForeground: Color(0xFFFFFFFF),
);

const _latteTheme = TerminalTheme(
  cursor: Color(0xFF1E66F5),
  selection: Color(0x55ACB0BE),
  foreground: Color(0xFF4C4F69),
  background: Color(0xFFEFF1F5),
  black: Color(0xFF5C5F77),
  red: Color(0xFFD20F39),
  green: Color(0xFF40A02B),
  yellow: Color(0xFFDF8E1D),
  blue: Color(0xFF1E66F5),
  magenta: Color(0xFF8839EF),
  cyan: Color(0xFF179299),
  white: Color(0xFF6C6F85),
  brightBlack: Color(0xFF5E6278),
  brightRed: Color(0xFFD20F39),
  brightGreen: Color(0xFF40A02B),
  brightYellow: Color(0xFFDF8E1D),
  brightBlue: Color(0xFF1E66F5),
  brightMagenta: Color(0xFF8839EF),
  brightCyan: Color(0xFF04A5E5),
  brightWhite: Color(0xFF4C4F69),
  searchHitBackground: Color(0x55DF8E1D),
  searchHitBackgroundCurrent: Color(0xAA179299),
  searchHitForeground: Color(0xFFEFF1F5),
);

const _solarizedTheme = TerminalTheme(
  cursor: Color(0xFF268BD2),
  selection: Color(0x5593A1A1),
  foreground: Color(0xFF586E75),
  background: Color(0xFFFDF6E3),
  black: Color(0xFF073642),
  red: Color(0xFFDC322F),
  green: Color(0xFF859900),
  yellow: Color(0xFFB58900),
  blue: Color(0xFF268BD2),
  magenta: Color(0xFFD33682),
  cyan: Color(0xFF2AA198),
  white: Color(0xFF657B83),
  brightBlack: Color(0xFF5C6F75),
  brightRed: Color(0xFFCB4B16),
  brightGreen: Color(0xFF586E75),
  brightYellow: Color(0xFF657B83),
  brightBlue: Color(0xFF268BD2),
  brightMagenta: Color(0xFF6C71C4),
  brightCyan: Color(0xFF2AA198),
  brightWhite: Color(0xFF002B36),
  searchHitBackground: Color(0x55B58900),
  searchHitBackgroundCurrent: Color(0xAA2AA198),
  searchHitForeground: Color(0xFFFDF6E3),
);
