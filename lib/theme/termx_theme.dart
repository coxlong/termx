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
  Color get brand => colorway != TermxColorway.neutral
      ? accent
      : isDark
      ? const Color(0xFFFF8046)
      : const Color(0xFFE45B25);
  Color get outline => Color.lerp(ink3, bg, .23)!;
  Color get placeholder => ink3;
  Color get cardIdle => Color.lerp(card, ink, isDark ? .05 : .045)!;
  Color get sheetBg => bg;
  Color get sheetGroup => card;
  Color get sheetInput => card;
  Color get chipBg => Color.lerp(card, ink, isDark ? .075 : .055)!;
  Color get btnBg => card;
  Color get btnPrimaryBg => ink;
  Color get btnPrimaryInk => bg;
  Color get segBg => cardIdle;
  Color get segThumb => isDark ? Color.lerp(card, ink, .14)! : card;
  Color get toggleOff => Color.lerp(card, ink3, isDark ? .38 : .32)!;
  Color get okInk => live;
  Color get onDanger => bg;
  Color get toastAct => bg;
  Color get cardRingColor => hairline.withValues(alpha: .72);
  Color get scrim => Colors.black.withValues(alpha: isDark ? .48 : .19);
  Color get floatShadowColor =>
      Colors.black.withValues(alpha: isDark ? .4 : .12);
  Color get accentSoft => Color.lerp(card, accent, isDark ? .14 : .085)!;
  Color get liveSoft => Color.lerp(card, live, isDark ? .12 : .08)!;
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

  Border get cardBorder => Border.all(color: cardRingColor, width: .7);
  Border get hairlineBorder => Border.all(color: hairline, width: .75);

  static TermxPalette resolve(Brightness brightness, TermxColorway colorway) =>
      switch ((brightness, colorway)) {
        (Brightness.dark, TermxColorway.neutral) => const TermxPalette._(
          brightness: Brightness.dark,
          colorway: TermxColorway.neutral,
          bg: Color(0xFF151515),
          card: Color(0xFF222220),
          hairline: Color(0xFF292927),
          ink: Color(0xFFF4F2ED),
          ink3: Color(0xFFA29F9A),
          accent: Color(0xFFFF8959),
          path: Color(0xFFA6BCCE),
          live: Color(0xFF9CC8AC),
          warn: Color(0xFFF0C384),
          danger: Color(0xFFFF8F84),
        ),
        (Brightness.dark, TermxColorway.marine) => const TermxPalette._(
          brightness: Brightness.dark,
          colorway: TermxColorway.marine,
          bg: Color(0xFF081820),
          card: Color(0xFF112731),
          hairline: Color(0xFF203D49),
          ink: Color(0xFFE6F6FD),
          ink3: Color(0xFF98B5C3),
          accent: Color(0xFF63D2F8),
          path: Color(0xFF98BDFF),
          live: Color(0xFF69DABA),
          warn: Color(0xFFF6C570),
          danger: Color(0xFFFF9199),
        ),
        (Brightness.dark, TermxColorway.earth) => const TermxPalette._(
          brightness: Brightness.dark,
          colorway: TermxColorway.earth,
          bg: Color(0xFF191614),
          card: Color(0xFF26211E),
          hairline: Color(0xFF3B342F),
          ink: Color(0xFFF8EEE2),
          ink3: Color(0xFFBDAFA3),
          accent: Color(0xFFFFBB86),
          path: Color(0xFFD0BFFC),
          live: Color(0xFFA4DBAE),
          warn: Color(0xFFFCD377),
          danger: Color(0xFFFF9990),
        ),
        (Brightness.light, TermxColorway.neutral) => const TermxPalette._(
          brightness: Brightness.light,
          colorway: TermxColorway.neutral,
          bg: Color(0xFFFBFAF7),
          card: Color(0xFFFFFEFA),
          hairline: Color(0xFFE7E5E1),
          ink: Color(0xFF1D1D1B),
          ink3: Color(0xFF6A6963),
          accent: Color(0xFFBD4817),
          path: Color(0xFF3E6681),
          live: Color(0xFF317558),
          warn: Color(0xFF895216),
          danger: Color(0xFFB52F28),
        ),
        (Brightness.light, TermxColorway.earth) => const TermxPalette._(
          brightness: Brightness.light,
          colorway: TermxColorway.earth,
          bg: Color(0xFFF8F4ED),
          card: Color(0xFFFFFDF9),
          hairline: Color(0xFFEAE2D9),
          ink: Color(0xFF2C241F),
          ink3: Color(0xFF726357),
          accent: Color(0xFF93411C),
          path: Color(0xFF634D83),
          live: Color(0xFF266B50),
          warn: Color(0xFF8B4F04),
          danger: Color(0xFFB2223E),
        ),
        (Brightness.light, TermxColorway.marine) => const TermxPalette._(
          brightness: Brightness.light,
          colorway: TermxColorway.marine,
          bg: Color(0xFFF0F6F9),
          card: Color(0xFFFCFEFF),
          hairline: Color(0xFFDBE9EF),
          ink: Color(0xFF112B39),
          ink3: Color(0xFF506B7A),
          accent: Color(0xFF006588),
          path: Color(0xFF1E588E),
          live: Color(0xFF116B53),
          warn: Color(0xFF8C4F08),
          danger: Color(0xFFB22745),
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
      borderSide: BorderSide(color: palette.hairline),
    );
    final errorBorder = OutlineInputBorder(
      borderRadius: TermxRadius.brMd,
      borderSide: BorderSide(color: palette.danger, width: 1.5),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Geist',
      fontFamilyFallback: TermxTypography.sansFallback,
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
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: palette.ink2,
          iconSize: 21,
          hoverColor: palette.accentSoft,
          highlightColor: palette.focusTint,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: palette.card,
        surfaceTintColor: Colors.transparent,
        shadowColor: palette.floatShadowColor,
        elevation: 2,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: palette.hairline),
          borderRadius: TermxRadius.brMd,
        ),
        textStyle: TermxTypography.body(palette.ink),
        position: PopupMenuPosition.under,
      ),
      dividerTheme: DividerThemeData(
        color: palette.hairline,
        thickness: .75,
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
