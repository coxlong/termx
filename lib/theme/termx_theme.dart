import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'termx_tokens.dart';

export 'termx_tokens.dart';

/// Semantic colors shared across app surfaces, controls, and adaptive terminals.
@immutable
class TermxPalette extends ThemeExtension<TermxPalette> {
  const TermxPalette._({
    required this.brightness,
    required this.colorway,
    required this.bg,
    required this.card,
    required this.hairline,
    required this.ink,
    required this.ink3,
    required this.accent,
    required this.path,
    required this.live,
    required this.warn,
    required this.danger,
  });

  final Brightness brightness;
  final TermxColorway colorway;
  final Color bg;
  final Color card;
  final Color hairline;
  final Color ink;
  final Color ink3;
  final Color accent;
  final Color path;
  final Color live;
  final Color warn;
  final Color danger;

  bool get isDark => brightness == Brightness.dark;
  Color get ink2 => Color.lerp(ink3, ink, .46)!;
  Color get outline => Color.lerp(ink3, bg, .23)!;
  Color get placeholder => ink3;
  Color get cardIdle => card;
  Color get sheetBg => bg;
  Color get sheetGroup => card;
  Color get sheetInput => bg;
  Color get chipBg => Color.lerp(card, ink, .06)!;
  Color get btnBg => card;
  Color get btnPrimaryBg => accent;
  Color get btnPrimaryInk => bg;
  Color get segBg => bg;
  Color get segThumb => card;
  Color get toggleOff => outline;
  Color get okInk => live;
  Color get onDanger => bg;
  Color get toastAct => bg;
  Color get cardRingColor => hairline;
  Color get scrim => Colors.black.withValues(alpha: isDark ? .62 : .36);
  Color get floatShadowColor =>
      Colors.black.withValues(alpha: isDark ? .4 : .12);
  Color get accentSoft => Color.lerp(card, accent, isDark ? .12 : .04)!;
  Color get liveSoft => Color.lerp(card, live, .08)!;
  Color get dangerSoft => Color.lerp(card, danger, .08)!;
  Color get warnSoft => Color.lerp(card, warn, .08)!;

  Color get switchThumb => const Color(0xFFFFFFFF);
  Color get palSplitDivider => hairline;
  Color get focusTint => accent.withValues(alpha: TermxOpacity.focusTint);

  List<BoxShadow> get floatShadow => [
    BoxShadow(
      color: floatShadowColor,
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];

  List<BoxShadow> get switchThumbShadow => const [
    BoxShadow(color: Color(0x2E000000), blurRadius: 5, offset: Offset(0, 2)),
  ];

  List<BoxShadow> get sftpDragShadow => const [
    BoxShadow(color: Color(0x38000000), blurRadius: 48, offset: Offset(-20, 0)),
  ];

  Border get cardBorder => Border.all(color: cardRingColor, width: 1);
  Border get hairlineBorder => Border.all(color: hairline, width: 1);

  static TermxPalette resolve(Brightness brightness, TermxColorway colorway) =>
      switch ((brightness, colorway)) {
        (Brightness.dark, TermxColorway.neutral) => const TermxPalette._(
          brightness: Brightness.dark,
          colorway: TermxColorway.neutral,
          bg: Color(0xFF101011),
          card: Color(0xFF1D1D1F),
          hairline: Color(0xFF323235),
          ink: Color(0xFFE0E0E1),
          ink3: Color(0xFFA0A0A6),
          accent: Color(0xFFF5F5F6),
          path: Color(0xFFA9BDD4),
          live: Color(0xFF97CCBE),
          warn: Color(0xFFF2BE6B),
          danger: Color(0xFFFF8C89),
        ),
        (Brightness.dark, TermxColorway.marine) => const TermxPalette._(
          brightness: Brightness.dark,
          colorway: TermxColorway.marine,
          bg: Color(0xFF081D2B),
          card: Color(0xFF102D40),
          hairline: Color(0xFF244458),
          ink: Color(0xFFDDECF4),
          ink3: Color(0xFF98B3C4),
          accent: Color(0xFF67D7F8),
          path: Color(0xFFA3C8FF),
          live: Color(0xFFA0DBBA),
          warn: Color(0xFFFFD37D),
          danger: Color(0xFFFF9497),
        ),
        (Brightness.dark, TermxColorway.earth) => const TermxPalette._(
          brightness: Brightness.dark,
          colorway: TermxColorway.earth,
          bg: Color(0xFF211B19),
          card: Color(0xFF302824),
          hairline: Color(0xFF493B34),
          ink: Color(0xFFEEE1D6),
          ink3: Color(0xFFBCA99E),
          accent: Color(0xFFF2AE79),
          path: Color(0xFFC6BADD),
          live: Color(0xFFB9D2A2),
          warn: Color(0xFFF7D46D),
          danger: Color(0xFFFF9690),
        ),
        (Brightness.light, TermxColorway.neutral) => const TermxPalette._(
          brightness: Brightness.light,
          colorway: TermxColorway.neutral,
          bg: Color(0xFFFDFDFE),
          card: Color(0xFFEEF1F5),
          hairline: Color(0xFFDDE1E8),
          ink: Color(0xFF1D222A),
          ink3: Color(0xFF586374),
          accent: Color(0xFF234ECB),
          path: Color(0xFF455C88),
          live: Color(0xFF12674F),
          warn: Color(0xFF8C5200),
          danger: Color(0xFFB42742),
        ),
        (Brightness.light, TermxColorway.earth) => const TermxPalette._(
          brightness: Brightness.light,
          colorway: TermxColorway.earth,
          bg: Color(0xFFF8F1E3),
          card: Color(0xFFEFE4CF),
          hairline: Color(0xFFDCD0BA),
          ink: Color(0xFF332C26),
          ink3: Color(0xFF685E51),
          accent: Color(0xFF604029),
          path: Color(0xFF62537C),
          live: Color(0xFF32684D),
          warn: Color(0xFF835000),
          danger: Color(0xFFA21338),
        ),
        (Brightness.light, TermxColorway.marine) => const TermxPalette._(
          brightness: Brightness.light,
          colorway: TermxColorway.marine,
          bg: Color(0xFFEFF5F7),
          card: Color(0xFFE0EBF0),
          hairline: Color(0xFFC9D8E0),
          ink: Color(0xFF172E3A),
          ink3: Color(0xFF465E6C),
          accent: Color(0xFF006483),
          path: Color(0xFF375789),
          live: Color(0xFF25624E),
          warn: Color(0xFF884903),
          danger: Color(0xFFA82136),
        ),
      };

  static TermxPalette of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<TermxPalette>() ??
        resolve(theme.brightness, TermxColorway.neutral);
  }

  @override
  TermxPalette copyWith() => this;

  @override
  TermxPalette lerp(covariant ThemeExtension<TermxPalette>? other, double t) {
    if (other is! TermxPalette || identical(this, other)) return this;
    if (brightness != other.brightness) return t < .5 ? this : other;
    return TermxPalette._(
      brightness: brightness,
      colorway: t < .5 ? colorway : other.colorway,
      bg: Color.lerp(bg, other.bg, t)!,
      card: Color.lerp(card, other.card, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      ink3: Color.lerp(ink3, other.ink3, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      path: Color.lerp(path, other.path, t)!,
      live: Color.lerp(live, other.live, t)!,
      warn: Color.lerp(warn, other.warn, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

class TermxTheme {
  static ThemeData light([TermxColorway colorway = TermxColorway.neutral]) =>
      _build(TermxPalette.resolve(Brightness.light, colorway));

  static ThemeData dark([TermxColorway colorway = TermxColorway.neutral]) =>
      _build(TermxPalette.resolve(Brightness.dark, colorway));

  static SystemUiOverlayStyle overlayStyleFor(
    Brightness brightness, [
    TermxColorway colorway = TermxColorway.neutral,
  ]) {
    final palette = TermxPalette.resolve(brightness, colorway);
    final isDark = brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: palette.bg,
      systemNavigationBarIconBrightness: isDark
          ? Brightness.light
          : Brightness.dark,
    );
  }

  static ThemeData _build(TermxPalette palette) {
    final brightness = palette.brightness;
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: palette.accent,
          brightness: brightness,
        ).copyWith(
          primary: palette.btnPrimaryBg,
          onPrimary: palette.btnPrimaryInk,
          primaryContainer: palette.accentSoft,
          onPrimaryContainer: palette.accent,
          secondary: palette.isDark ? palette.live : palette.okInk,
          onSecondary: palette.onDanger,
          secondaryContainer: palette.liveSoft,
          onSecondaryContainer: palette.okInk,
          surface: palette.card,
          onSurface: palette.ink,
          onSurfaceVariant: palette.ink2,
          surfaceContainerLowest: palette.bg,
          surfaceContainerLow: palette.cardIdle,
          surfaceContainer: palette.card,
          surfaceContainerHigh: palette.sheetGroup,
          surfaceContainerHighest: palette.chipBg,
          outline: palette.outline,
          outlineVariant: palette.hairline,
          inverseSurface: palette.ink,
          onInverseSurface: palette.bg,
          inversePrimary: palette.toastAct,
          errorContainer: palette.dangerSoft,
          onErrorContainer: palette.danger,
          error: palette.danger,
          onError: palette.onDanger,
        );

    final inputBorder = OutlineInputBorder(
      borderRadius: TermxRadius.brMd,
      borderSide: BorderSide(color: palette.outline),
    );
    final errorBorder = OutlineInputBorder(
      borderRadius: TermxRadius.brMd,
      borderSide: BorderSide(color: palette.danger, width: 1.5),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.bg,
      extensions: [palette],
      focusColor: palette.accent.withValues(alpha: 0.22),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: palette.accent,
        selectionColor: palette.accent.withValues(alpha: 0.28),
        selectionHandleColor: palette.accent,
      ),
      dividerTheme: DividerThemeData(
        color: palette.hairline,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.sheetInput,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: TermxSpacing.s4,
          vertical: TermxSpacing.s3,
        ),
        labelStyle: TermxTypography.sub(palette.ink2),
        hintStyle: TermxTypography.sub(palette.placeholder),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: TermxRadius.brMd,
          borderSide: BorderSide(color: palette.accent, width: 1.5),
        ),
        errorBorder: errorBorder,
        focusedErrorBorder: errorBorder,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.ink,
          shape: const RoundedRectangleBorder(borderRadius: TermxRadius.brPill),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.sheetBg,
        modalBarrierColor: palette.scrim,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        shape: const RoundedRectangleBorder(
          borderRadius: TermxRadius.brSheetTop,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.ink,
        contentTextStyle: TermxTypography.sub(
          palette.bg,
          weight: FontWeight.w500,
        ),
        actionTextColor: palette.toastAct,
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(borderRadius: TermxRadius.brPill),
      ),
    );
  }
}
