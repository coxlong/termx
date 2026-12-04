import 'package:material_ui/material_ui.dart';
import 'package:xterm3/xterm.dart';

enum TerminalPaletteId {
  adaptive('跟随外观', isAdaptive: true),
  termxDark('TermX 曜石'),
  tokyoNight('Tokyo Night'),
  catppuccinMocha('Catppuccin Mocha'),
  gruvboxDark('Gruvbox Dark'),
  termxLight('TermX 雾白', isLight: true),
  catppuccinLatte('Catppuccin Latte', isLight: true),
  solarizedLight('Solarized Light', isLight: true);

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

  TerminalTheme resolve(Brightness appBrightness) {
    final effective = isAdaptive
        ? (appBrightness == Brightness.light ? termxLight : termxDark)
        : this;
    return switch (effective) {
      TerminalPaletteId.adaptive || TerminalPaletteId.termxDark => _termxDark,
      TerminalPaletteId.tokyoNight => _tokyoNight,
      TerminalPaletteId.catppuccinMocha => _catppuccinMocha,
      TerminalPaletteId.gruvboxDark => _gruvboxDark,
      TerminalPaletteId.termxLight => _termxLight,
      TerminalPaletteId.catppuccinLatte => _catppuccinLatte,
      TerminalPaletteId.solarizedLight => _solarizedLight,
    };
  }
}

const _termxDark = TerminalTheme(
  cursor: Color(0xFFD8ED78),
  selection: Color(0x55B4A3E9),
  foreground: Color(0xFFF3F2F8),
  background: Color(0xFF18171D),
  black: Color(0xFF262430),
  red: Color(0xFFF27D8D),
  green: Color(0xFFA6D5C2),
  yellow: Color(0xFFD8ED78),
  blue: Color(0xFF94B4F5),
  magenta: Color(0xFFB4A3E9),
  cyan: Color(0xFF8ED5D5),
  white: Color(0xFFD6D3E3),
  brightBlack: Color(0xFF706C82),
  brightRed: Color(0xFFF7A1AD),
  brightGreen: Color(0xFFC1E8D8),
  brightYellow: Color(0xFFE7F69D),
  brightBlue: Color(0xFFB4CCFA),
  brightMagenta: Color(0xFFCFC2F5),
  brightCyan: Color(0xFFB0E6E6),
  brightWhite: Color(0xFFF6F5F9),
  searchHitBackground: Color(0x66D8ED78),
  searchHitBackgroundCurrent: Color(0xCCB4A3E9),
  searchHitForeground: Color(0xFF18171D),
);

const _tokyoNight = TerminalTheme(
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
  brightBlack: Color(0xFF565F89),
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

const _catppuccinMocha = TerminalTheme(
  cursor: Color(0xFFF5E0DC),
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
  brightBlack: Color(0xFF6C7086),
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

const _gruvboxDark = TerminalTheme(
  cursor: Color(0xFFEBDBB2),
  selection: Color(0x55665C54),
  foreground: Color(0xFFEBDBB2),
  background: Color(0xFF1D2021),
  black: Color(0xFF282828),
  red: Color(0xFFCC241D),
  green: Color(0xFF98971A),
  yellow: Color(0xFFD79921),
  blue: Color(0xFF458588),
  magenta: Color(0xFFB16286),
  cyan: Color(0xFF689D6A),
  white: Color(0xFFA89984),
  brightBlack: Color(0xFF928374),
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

const _termxLight = TerminalTheme(
  cursor: Color(0xFF5A48A0),
  selection: Color(0x44B4A3E9),
  foreground: Color(0xFF18171D),
  background: Color(0xFFF6F5F9),
  black: Color(0xFF272432),
  red: Color(0xFFC8374F),
  green: Color(0xFF1E7E5C),
  yellow: Color(0xFF9C6700),
  blue: Color(0xFF2D5EC7),
  magenta: Color(0xFF6A48B5),
  cyan: Color(0xFF157685),
  white: Color(0xFF6B677A),
  brightBlack: Color(0xFF555166),
  brightRed: Color(0xFFDD4B63),
  brightGreen: Color(0xFF28966E),
  brightYellow: Color(0xFFB57A08),
  brightBlue: Color(0xFF4273DC),
  brightMagenta: Color(0xFF7F5CC9),
  brightCyan: Color(0xFF1D8C9E),
  brightWhite: Color(0xFF18171D),
  searchHitBackground: Color(0x55D8ED78),
  searchHitBackgroundCurrent: Color(0xAAB4A3E9),
  searchHitForeground: Color(0xFF18171D),
);

const _catppuccinLatte = TerminalTheme(
  cursor: Color(0xFFDC8A78),
  selection: Color(0x55ACB0BE),
  foreground: Color(0xFF4C4F69),
  background: Color(0xFFEFF1F5),
  black: Color(0xFF5C5F77),
  red: Color(0xFFD20F39),
  green: Color(0xFF40A02B),
  yellow: Color(0xFFDF8E1D),
  blue: Color(0xFF1E66F5),
  magenta: Color(0xFFEA76CB),
  cyan: Color(0xFF179299),
  white: Color(0xFF6C6F85),
  brightBlack: Color(0xFF7C7F93),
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

const _solarizedLight = TerminalTheme(
  cursor: Color(0xFF2AA198),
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
  brightBlack: Color(0xFF839496),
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
