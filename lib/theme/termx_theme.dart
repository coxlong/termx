import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const termxMonoFallback = <String>[
  'Menlo',
  'Monaco',
  'SF Mono',
  'JetBrains Mono',
  'Consolas',
  'Liberation Mono',
  'Noto Sans Mono CJK SC',
  'monospace',
];

TextStyle termxMonoStyle({
  double fontSize = 13,
  FontWeight fontWeight = FontWeight.w400,
  Color? color,
  double? height,
  double? letterSpacing,
}) => TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: termxMonoFallback,
  fontSize: fontSize,
  fontWeight: fontWeight,
  color: color,
  height: height,
  letterSpacing: letterSpacing,
);

@immutable
class TermxPalette extends ThemeExtension<TermxPalette> {
  const TermxPalette({
    required this.canvas,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceSubtle,
    required this.border,
    required this.borderStrong,
    required this.accent,
    required this.accentSoft,
    required this.tmuxAccent,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.connected,
    required this.connecting,
    required this.disconnected,
    required this.keycap,
    required this.obsidian,
    required this.lavender,
    required this.lavenderSoft,
    required this.mint,
    required this.lime,
    required this.inkOnPastel,
    required this.cardShadow,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceSubtle;
  final Color border;
  final Color borderStrong;
  final Color accent;
  final Color accentSoft;
  final Color tmuxAccent;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color connected;
  final Color connecting;
  final Color disconnected;
  final Color keycap;
  final Color obsidian;
  final Color lavender;
  final Color lavenderSoft;
  final Color mint;
  final Color lime;
  final Color inkOnPastel;
  final Color cardShadow;

  List<BoxShadow> get softShadow => [
    BoxShadow(
      color: cardShadow,
      blurRadius: 18,
      offset: const Offset(0, 6),
    ),
  ];

  static const dark = TermxPalette(
    canvas: Color(0xFF18171D),
    surface: Color(0xFF22202A),
    surfaceElevated: Color(0xFF272431),
    surfaceSubtle: Color(0xFF1E1C25),
    border: Color(0xFF2F2C3B),
    borderStrong: Color(0xFF413D52),
    accent: Color(0xFFB4A3E9),
    accentSoft: Color(0xFF2D293D),
    tmuxAccent: Color(0xFFB4A3E9),
    textPrimary: Color(0xFFF6F5F9),
    textSecondary: Color(0xFF9C98AD),
    textMuted: Color(0xFF706C82),
    connected: Color(0xFFA6D5C2),
    connecting: Color(0xFFD8ED78),
    disconnected: Color(0xFFF27D8D),
    keycap: Color(0xFF2C2937),
    obsidian: Color(0xFF18171D),
    lavender: Color(0xFFB4A3E9),
    lavenderSoft: Color(0xFF2D293D),
    mint: Color(0xFFA6D5C2),
    lime: Color(0xFFD8ED78),
    inkOnPastel: Color(0xFF18171D),
    cardShadow: Color(0x28000000),
  );

  static const light = TermxPalette(
    canvas: Color(0xFFF6F5F9),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFEFEBF7),
    border: Color(0xFFE7E3F0),
    borderStrong: Color(0xFFD5CFE3),
    accent: Color(0xFF18171D),
    accentSoft: Color(0xFFE8E3F4),
    tmuxAccent: Color(0xFF5A48A0),
    textPrimary: Color(0xFF18171D),
    textSecondary: Color(0xFF6B677A),
    textMuted: Color(0xFF9691A6),
    connected: Color(0xFF238562),
    connecting: Color(0xFFC2820A),
    disconnected: Color(0xFFD6455D),
    keycap: Color(0xFFFFFFFF),
    obsidian: Color(0xFF18171D),
    lavender: Color(0xFFB4A3E9),
    lavenderSoft: Color(0xFFE8E3F4),
    mint: Color(0xFFA6D5C2),
    lime: Color(0xFFD8ED78),
    inkOnPastel: Color(0xFF18171D),
    cardShadow: Color(0x0D18171D),
  );

  static TermxPalette of(BuildContext context) {
    final extension = Theme.of(context).extension<TermxPalette>();
    if (extension != null) return extension;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  TermxPalette copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceElevated,
    Color? surfaceSubtle,
    Color? border,
    Color? borderStrong,
    Color? accent,
    Color? accentSoft,
    Color? tmuxAccent,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? connected,
    Color? connecting,
    Color? disconnected,
    Color? keycap,
    Color? obsidian,
    Color? lavender,
    Color? lavenderSoft,
    Color? mint,
    Color? lime,
    Color? inkOnPastel,
    Color? cardShadow,
  }) => TermxPalette(
    canvas: canvas ?? this.canvas,
    surface: surface ?? this.surface,
    surfaceElevated: surfaceElevated ?? this.surfaceElevated,
    surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
    border: border ?? this.border,
    borderStrong: borderStrong ?? this.borderStrong,
    accent: accent ?? this.accent,
    accentSoft: accentSoft ?? this.accentSoft,
    tmuxAccent: tmuxAccent ?? this.tmuxAccent,
    textPrimary: textPrimary ?? this.textPrimary,
    textSecondary: textSecondary ?? this.textSecondary,
    textMuted: textMuted ?? this.textMuted,
    connected: connected ?? this.connected,
    connecting: connecting ?? this.connecting,
    disconnected: disconnected ?? this.disconnected,
    keycap: keycap ?? this.keycap,
    obsidian: obsidian ?? this.obsidian,
    lavender: lavender ?? this.lavender,
    lavenderSoft: lavenderSoft ?? this.lavenderSoft,
    mint: mint ?? this.mint,
    lime: lime ?? this.lime,
    inkOnPastel: inkOnPastel ?? this.inkOnPastel,
    cardShadow: cardShadow ?? this.cardShadow,
  );

  @override
  TermxPalette lerp(ThemeExtension<TermxPalette>? other, double t) {
    if (other is! TermxPalette) return this;
    return TermxPalette(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      tmuxAccent: Color.lerp(tmuxAccent, other.tmuxAccent, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      connected: Color.lerp(connected, other.connected, t)!,
      connecting: Color.lerp(connecting, other.connecting, t)!,
      disconnected: Color.lerp(disconnected, other.disconnected, t)!,
      keycap: Color.lerp(keycap, other.keycap, t)!,
      obsidian: Color.lerp(obsidian, other.obsidian, t)!,
      lavender: Color.lerp(lavender, other.lavender, t)!,
      lavenderSoft: Color.lerp(lavenderSoft, other.lavenderSoft, t)!,
      mint: Color.lerp(mint, other.mint, t)!,
      lime: Color.lerp(lime, other.lime, t)!,
      inkOnPastel: Color.lerp(inkOnPastel, other.inkOnPastel, t)!,
      cardShadow: Color.lerp(cardShadow, other.cardShadow, t)!,
    );
  }
}

class TermxTheme {
  static ThemeData dark() => _build(Brightness.dark, TermxPalette.dark);

  static ThemeData light() => _build(Brightness.light, TermxPalette.light);

  static SystemUiOverlayStyle overlayStyleFor(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: isDark
          ? TermxPalette.dark.canvas
          : TermxPalette.light.canvas,
      systemNavigationBarIconBrightness: isDark
          ? Brightness.light
          : Brightness.dark,
    );
  }

  static ThemeData _build(Brightness brightness, TermxPalette palette) {
    final isDark = brightness == Brightness.dark;
    final onPrimary = isDark ? palette.obsidian : const Color(0xFFF6F5F9);
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: palette.lavender,
          brightness: brightness,
        ).copyWith(
          primary: palette.accent,
          onPrimary: onPrimary,
          primaryContainer: palette.accentSoft,
          onPrimaryContainer: palette.textPrimary,
          secondary: palette.lavender,
          onSecondary: palette.obsidian,
          secondaryContainer: palette.lavenderSoft,
          onSecondaryContainer: isDark ? palette.lavender : palette.obsidian,
          surface: palette.surface,
          onSurface: palette.textPrimary,
          onSurfaceVariant: palette.textSecondary,
          surfaceContainerLowest: palette.canvas,
          surfaceContainerLow: palette.surfaceSubtle,
          surfaceContainer: palette.surface,
          surfaceContainerHigh: palette.surfaceElevated,
          surfaceContainerHighest: palette.keycap,
          outline: palette.borderStrong,
          outlineVariant: palette.border,
          error: palette.disconnected,
          onError: Colors.white,
        );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.canvas,
      extensions: [palette],
    );

    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: palette.canvas,
        foregroundColor: palette.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        systemOverlayStyle: overlayStyleFor(brightness),
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
          color: palette.textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: palette.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: palette.border.withValues(alpha: isDark ? 0.6 : 0.75),
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surfaceSubtle,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        labelStyle: TextStyle(color: palette.textSecondary, fontSize: 14),
        hintStyle: TextStyle(color: palette.textMuted, fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.disconnected, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.disconnected, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: onPrimary,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          textStyle: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: palette.surfaceSubtle,
          foregroundColor: palette.textPrimary,
          side: BorderSide.none,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          textStyle: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: isDark ? palette.lavender : palette.obsidian,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: palette.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        elevation: isDark ? 6 : 10,
        shadowColor: palette.obsidian.withValues(alpha: isDark ? 0.45 : 0.14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: isDark
              ? BorderSide(color: palette.border)
              : BorderSide.none,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? palette.surfaceElevated : palette.obsidian,
        contentTextStyle: const TextStyle(
          color: Color(0xFFF6F5F9),
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return palette.accent;
            }
            return palette.surfaceSubtle;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return onPrimary;
            }
            return palette.textSecondary;
          }),
          side: const WidgetStatePropertyAll(BorderSide.none),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return isDark ? palette.obsidian : palette.mint;
          }
          return isDark ? palette.textSecondary : Colors.white;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return isDark ? palette.mint : palette.obsidian;
          }
          return isDark ? const Color(0xFF332F42) : const Color(0xFFE4E0EE);
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: palette.accent,
        inactiveTrackColor: isDark
            ? const Color(0xFF332F42)
            : const Color(0xFFE5E0F0),
        thumbColor: palette.accent,
        overlayColor: palette.lavender.withValues(alpha: 0.2),
        trackHeight: 4,
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.accent;
          }
          return Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll(onPrimary),
        side: BorderSide(color: palette.borderStrong, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
    );
  }
}
