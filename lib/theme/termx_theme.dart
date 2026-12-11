import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'termx_tokens.dart';

export 'termx_tokens.dart';

/// Semantic colors shared across app surfaces, controls, and adaptive terminals.
@immutable
class TermxPalette extends ThemeExtension<TermxPalette> {
  const TermxPalette({
    required this.brightness,
    required this.colorway,
    required this.bg,
    required this.card,
    required this.cardIdle,
    required this.sheetBg,
    required this.sheetGroup,
    required this.sheetInput,
    required this.chipBg,
    required this.hairline,
    required this.outline,
    required this.scrim,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.placeholder,
    required this.accent,
    required this.accentSoft,
    required this.toastAct,
    required this.palLtBg,
    required this.palLtUser,
    required this.palLtAccent,
    required this.palDkBg,
    required this.palDkUser,
    required this.palDkAccent,
    required this.btnPrimaryBg,
    required this.btnPrimaryInk,
    required this.btnBg,
    required this.segBg,
    required this.segThumb,
    required this.toggleOff,
    required this.live,
    required this.liveSoft,
    required this.okInk,
    required this.warn,
    required this.warnSoft,
    required this.danger,
    required this.onDanger,
    required this.dangerSoft,
    required this.heroBg,
    required this.heroInk,
    required this.heroMuted,
    required this.heroPath,
    required this.heroOk,
    required this.heroCur,
    required this.heroLine,
    required this.heroRing,
    required this.cardRingColor,
    required this.floatShadowColor,
  });

  final Brightness brightness;
  final TermxColorway colorway;

  final Color bg;
  final Color card;
  final Color cardIdle;
  final Color sheetBg;
  final Color sheetGroup;
  final Color sheetInput;
  final Color chipBg;
  final Color hairline;
  final Color outline;
  final Color scrim;
  final Color ink;
  final Color ink2;
  final Color ink3;
  final Color placeholder;

  final Color accent;
  final Color accentSoft;
  final Color toastAct;

  final Color palLtBg;
  final Color palLtUser;
  final Color palLtAccent;
  final Color palDkBg;
  final Color palDkUser;
  final Color palDkAccent;

  final Color btnPrimaryBg;
  final Color btnPrimaryInk;
  final Color btnBg;

  final Color segBg;
  final Color segThumb;
  final Color toggleOff;

  final Color live;
  final Color liveSoft;
  final Color okInk;
  final Color warn;
  final Color warnSoft;
  final Color danger;
  final Color onDanger;
  final Color dangerSoft;

  final Color heroBg;
  final Color heroInk;
  final Color heroMuted;
  final Color heroPath;
  final Color heroOk;
  final Color heroCur;
  final Color heroLine;
  final Color heroRing;

  final Color cardRingColor;
  final Color floatShadowColor;

  bool get isDark => brightness == Brightness.dark;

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

  static TermxPalette _create(Brightness brightness, TermxColorway colorway) {
    final dark = brightness == Brightness.dark;
    final (lightAccent, darkAccent) = switch (colorway) {
      TermxColorway.mint => (const Color(0xFF13743E), const Color(0xFF22C55E)),
      TermxColorway.sky => (const Color(0xFF285EB0), const Color(0xFF9EBFFF)),
      TermxColorway.iris => (const Color(0xFF6350A6), const Color(0xFFCCBFFF)),
    };
    final accent = dark ? darkAccent : lightAccent;
    final bg = dark ? const Color(0xFF17191B) : const Color(0xFFFAFAFA);
    final card = dark ? const Color(0xFF202326) : const Color(0xFFFFFFFF);
    final mutedSurface = dark
        ? const Color(0xFF292B2F)
        : const Color(0xFFF0F1F2);
    final ink = dark ? const Color(0xFFF1F2F3) : const Color(0xFF202225);
    final ink2 = dark ? const Color(0xFFC3C7C9) : const Color(0xFF4D5154);
    final ink3 = dark ? const Color(0xFFA8ADB0) : const Color(0xFF5E6264);
    final line = dark ? const Color(0xFF35393D) : const Color(0xFFDDDFE1);
    final outline = dark ? const Color(0xFF777C80) : const Color(0xFF82858A);
    final accentSoft = Color.alphaBlend(
      accent.withValues(alpha: dark ? .15 : .09),
      card,
    );
    final live = dark ? const Color(0xFF8CCC9D) : const Color(0xFF397750);
    final warn = dark ? const Color(0xFFF2BC77) : const Color(0xFF8C4C13);
    final danger = dark ? const Color(0xFFFFA2A5) : const Color(0xFFAC293D);
    final onSolid = dark ? const Color(0xFF151719) : Colors.white;
    const terminalLight = Color(0xFFFFFFFF);
    const terminalDark = Color(0xFF101214);

    return TermxPalette(
      brightness: brightness,
      colorway: colorway,
      bg: bg,
      card: card,
      cardIdle: mutedSurface,
      sheetBg: bg,
      sheetGroup: card,
      sheetInput: mutedSurface,
      chipBg: mutedSurface,
      hairline: line,
      outline: outline,
      scrim: dark ? const Color(0xA0000000) : const Color(0x6617191B),
      ink: ink,
      ink2: ink2,
      ink3: ink3,
      placeholder: ink3,
      accent: accent,
      accentSoft: accentSoft,
      toastAct: dark ? lightAccent : darkAccent,
      palLtBg: terminalLight,
      palLtUser: const Color(0xFF397750),
      palLtAccent: lightAccent,
      palDkBg: terminalDark,
      palDkUser: const Color(0xFF8CCC9D),
      palDkAccent: darkAccent,
      btnPrimaryBg: ink,
      btnPrimaryInk: bg,
      btnBg: mutedSurface,
      segBg: mutedSurface,
      segThumb: card,
      toggleOff: dark ? const Color(0xFF72777C) : const Color(0xFF717572),
      live: live,
      liveSoft: Color.alphaBlend(live.withValues(alpha: .13), card),
      okInk: live,
      warn: warn,
      warnSoft: Color.alphaBlend(warn.withValues(alpha: .13), card),
      danger: danger,
      onDanger: onSolid,
      dangerSoft: Color.alphaBlend(danger.withValues(alpha: .10), card),
      heroBg: const Color(0xFF202326),
      heroInk: const Color(0xFFF1F2F3),
      heroMuted: const Color(0xFFBEC2C4),
      heroPath: darkAccent,
      heroCur: darkAccent,
      heroOk: const Color(0xFF8CCC9D),
      heroLine: const Color(0xFF3D4246),
      heroRing: const Color(0xFF363A3D),
      cardRingColor: line,
      floatShadowColor: dark
          ? const Color(0x66000000)
          : const Color(0x2417191B),
    );
  }

  static final lightIris = _create(Brightness.light, TermxColorway.iris);
  static final darkIris = _create(Brightness.dark, TermxColorway.iris);
  static final lightSky = _create(Brightness.light, TermxColorway.sky);
  static final darkSky = _create(Brightness.dark, TermxColorway.sky);
  static final lightMint = _create(Brightness.light, TermxColorway.mint);
  static final darkMint = _create(Brightness.dark, TermxColorway.mint);

  static TermxPalette resolve(Brightness brightness, TermxColorway colorway) =>
      switch ((brightness == Brightness.dark, colorway)) {
        (false, TermxColorway.iris) => lightIris,
        (true, TermxColorway.iris) => darkIris,
        (false, TermxColorway.sky) => lightSky,
        (true, TermxColorway.sky) => darkSky,
        (false, TermxColorway.mint) => lightMint,
        (true, TermxColorway.mint) => darkMint,
      };

  static TermxPalette of(BuildContext context) {
    final extension = Theme.of(context).extension<TermxPalette>();
    if (extension != null) return extension;
    return Theme.of(context).brightness == Brightness.dark
        ? darkMint
        : lightMint;
  }

  @override
  TermxPalette copyWith() => this;

  @override
  TermxPalette lerp(covariant ThemeExtension<TermxPalette>? other, double t) {
    if (other is! TermxPalette) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t) ?? (t < 0.5 ? a : b);
    return TermxPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      colorway: t < 0.5 ? colorway : other.colorway,
      bg: c(bg, other.bg),
      card: c(card, other.card),
      cardIdle: c(cardIdle, other.cardIdle),
      sheetBg: c(sheetBg, other.sheetBg),
      sheetGroup: c(sheetGroup, other.sheetGroup),
      sheetInput: c(sheetInput, other.sheetInput),
      chipBg: c(chipBg, other.chipBg),
      hairline: c(hairline, other.hairline),
      outline: c(outline, other.outline),
      scrim: c(scrim, other.scrim),
      ink: c(ink, other.ink),
      ink2: c(ink2, other.ink2),
      ink3: c(ink3, other.ink3),
      placeholder: c(placeholder, other.placeholder),
      accent: c(accent, other.accent),
      accentSoft: c(accentSoft, other.accentSoft),
      toastAct: c(toastAct, other.toastAct),
      palLtBg: c(palLtBg, other.palLtBg),
      palLtUser: c(palLtUser, other.palLtUser),
      palLtAccent: c(palLtAccent, other.palLtAccent),
      palDkBg: c(palDkBg, other.palDkBg),
      palDkUser: c(palDkUser, other.palDkUser),
      palDkAccent: c(palDkAccent, other.palDkAccent),
      btnPrimaryBg: c(btnPrimaryBg, other.btnPrimaryBg),
      btnPrimaryInk: c(btnPrimaryInk, other.btnPrimaryInk),
      btnBg: c(btnBg, other.btnBg),
      segBg: c(segBg, other.segBg),
      segThumb: c(segThumb, other.segThumb),
      toggleOff: c(toggleOff, other.toggleOff),
      live: c(live, other.live),
      liveSoft: c(liveSoft, other.liveSoft),
      okInk: c(okInk, other.okInk),
      warn: c(warn, other.warn),
      warnSoft: c(warnSoft, other.warnSoft),
      danger: c(danger, other.danger),
      onDanger: c(onDanger, other.onDanger),
      dangerSoft: c(dangerSoft, other.dangerSoft),
      heroBg: c(heroBg, other.heroBg),
      heroInk: c(heroInk, other.heroInk),
      heroMuted: c(heroMuted, other.heroMuted),
      heroPath: c(heroPath, other.heroPath),
      heroOk: c(heroOk, other.heroOk),
      heroCur: c(heroCur, other.heroCur),
      heroLine: c(heroLine, other.heroLine),
      heroRing: c(heroRing, other.heroRing),
      cardRingColor: c(cardRingColor, other.cardRingColor),
      floatShadowColor: c(floatShadowColor, other.floatShadowColor),
    );
  }
}

class TermxTheme {
  static ThemeData light([TermxColorway colorway = TermxColorway.mint]) =>
      _build(TermxPalette.resolve(Brightness.light, colorway));

  static ThemeData dark([TermxColorway colorway = TermxColorway.mint]) =>
      _build(TermxPalette.resolve(Brightness.dark, colorway));

  static SystemUiOverlayStyle overlayStyleFor(
    Brightness brightness, [
    TermxColorway colorway = TermxColorway.mint,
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
