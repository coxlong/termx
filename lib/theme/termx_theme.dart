import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'termx_tokens.dart';

export 'termx_tokens.dart';

const termxMonoFallback = TermxTypography.monoFallback;

TextStyle termxMonoStyle({
  double fontSize = TermxTypography.subSize,
  FontWeight fontWeight = FontWeight.w400,
  Color? color,
  double? height,
  double? letterSpacing,
  bool tabular = false,
}) => TermxTypography.mono(
  fontSize: fontSize,
  fontWeight: fontWeight,
  color: color,
  height: height,
  letterSpacing: letterSpacing,
  tabular: tabular,
);

/// Global color, surface, semantic, hero, and shadow token table.
/// Single source of truth for all 6 Brightness × Colorway combinations.
@immutable
class TermxPalette extends ThemeExtension<TermxPalette> {
  const TermxPalette({
    required this.brightness,
    required this.colorway,
    required this.bg,
    required this.bgGlow,
    required this.card,
    required this.cardIdle,
    required this.sheetBg,
    required this.sheetGroup,
    required this.sheetInput,
    required this.chipBg,
    required this.chipHover,
    required this.hairline,
    required this.outline,
    required this.scrim,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.accent,
    required this.accentSoft,
    required this.accentGradStart,
    required this.accentGradEnd,
    required this.accentShadowColor,
    required this.accentGlowSmColor,
    required this.safeStripe,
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
    required this.btnHover,
    required this.btnInk,
    required this.segBg,
    required this.segThumb,
    required this.segShadowColor,
    required this.toggleOff,
    required this.toggleOn,
    required this.live,
    required this.liveGradStart,
    required this.liveGradEnd,
    required this.liveSoft,
    required this.okInk,
    required this.warn,
    required this.warnSoft,
    required this.danger,
    required this.onDanger,
    required this.dangerSoft,
    required this.heroBgStart,
    required this.heroBgEnd,
    required this.heroInk,
    required this.heroMuted,
    required this.heroUser,
    required this.heroPath,
    required this.heroOk,
    required this.heroCur,
    required this.heroLine,
    required this.heroRing,
    required this.heroShadowColor,
    required this.lgBg1,
    required this.lgBg2,
    required this.lgPlate1,
    required this.lgPlate2,
    required this.lgRim,
    required this.lgW1,
    required this.lgW2,
    required this.lgW3,
    required this.cardShadowColor,
    required this.cardRingColor,
    required this.floatShadowColor,
  });

  final Brightness brightness;
  final TermxColorway colorway;

  final Color bg;
  final Color bgGlow;
  final Color card;
  final Color cardIdle;
  final Color sheetBg;
  final Color sheetGroup;
  final Color sheetInput;
  final Color chipBg;
  final Color chipHover;
  final Color hairline;
  final Color outline;
  final Color scrim;
  final Color ink;
  final Color ink2;
  final Color ink3;

  final Color accent;
  final Color accentSoft;
  final Color accentGradStart;
  final Color accentGradEnd;
  final Color accentShadowColor;
  final Color accentGlowSmColor;
  final Color safeStripe;
  final Color toastAct;

  // Theme-independent auto-palette swatch tokens per colorway.
  final Color palLtBg;
  final Color palLtUser;
  final Color palLtAccent;
  final Color palDkBg;
  final Color palDkUser;
  final Color palDkAccent;

  final Color btnPrimaryBg;
  final Color btnPrimaryInk;
  final Color btnBg;
  final Color btnHover;
  final Color btnInk;

  final Color segBg;
  final Color segThumb;
  final Color segShadowColor;
  final Color toggleOff;
  final Color toggleOn;

  final Color live;
  final Color liveGradStart;
  final Color liveGradEnd;
  final Color liveSoft;
  final Color okInk;
  final Color warn;
  final Color warnSoft;
  final Color danger;
  final Color onDanger;
  final Color dangerSoft;

  // Hero Living Terminal Jewel tokens.
  final Color heroBgStart;
  final Color heroBgEnd;
  final Color heroInk;
  final Color heroMuted;
  final Color heroUser;
  final Color heroPath;
  final Color heroOk;
  final Color heroCur;
  final Color heroLine;
  final Color heroRing;
  final Color heroShadowColor;

  // TermX brand logo mark tokens.
  final Color lgBg1;
  final Color lgBg2;
  final Color lgPlate1;
  final Color lgPlate2;
  final Color lgRim;
  final Color lgW1;
  final Color lgW2;
  final Color lgW3;

  final Color cardShadowColor;
  final Color cardRingColor;
  final Color floatShadowColor;

  bool get isDark => brightness == Brightness.dark;

  // Backwards-compatible semantic aliases so existing call sites stay cohesive.
  Color get canvas => bg;
  Color get surface => card;
  Color get surfaceElevated => sheetGroup;
  Color get surfaceSubtle => chipBg;
  Color get border => hairline;
  Color get borderStrong => outline;
  Color get textPrimary => ink;
  Color get textSecondary => ink2;
  Color get textMuted => ink3;
  Color get connected => live;
  Color get connecting => warn;
  Color get disconnected => danger;
  Color get keycap => isDark ? const Color(0xFF252233) : const Color(0xFFFFFFFF);
  Color get obsidian => const Color(0xFF191826);
  Color get lavender => accent;
  Color get lavenderSoft => accentSoft;
  Color get mint => live;
  Color get lime => warn;
  Color get inkOnPastel => const Color(0xFF14131C);
  Color get tmuxAccent => accent;

  LinearGradient get accentGradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accentGradStart, accentGradEnd],
  );

  LinearGradient get liveGradient => LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [liveGradStart, liveGradEnd],
  );

  LinearGradient get heroGradient => LinearGradient(
    begin: const Alignment(-0.4, -1),
    end: const Alignment(0.5, 1),
    colors: [heroBgStart, heroBgEnd],
  );

  List<BoxShadow> get cardShadow => isDark
      ? [
          BoxShadow(
            color: cardShadowColor,
            blurRadius: 24,
            spreadRadius: -12,
            offset: const Offset(0, 10),
          ),
        ]
      : [
          BoxShadow(
            color: cardShadowColor,
            blurRadius: 10,
            spreadRadius: -2,
            offset: const Offset(0, 2),
          ),
        ];

  List<BoxShadow> get softShadow => cardShadow;

  List<BoxShadow> get floatShadow => [
    BoxShadow(
      color: floatShadowColor,
      blurRadius: isDark ? 40 : 36,
      spreadRadius: -8,
      offset: Offset(0, isDark ? 18 : 14),
    ),
  ];

  List<BoxShadow> get accentShadow => [
    BoxShadow(
      color: accentShadowColor,
      blurRadius: isDark ? 20 : 18,
      spreadRadius: -6,
      offset: const Offset(0, 8),
    ),
  ];

  List<BoxShadow> get accentGlowSm => [
    BoxShadow(
      color: accentGlowSmColor,
      blurRadius: 12,
      spreadRadius: -4,
      offset: const Offset(0, 4),
    ),
  ];

  List<BoxShadow> get heroShadow => [
    BoxShadow(
      color: heroShadowColor,
      blurRadius: 30,
      spreadRadius: -12,
      offset: const Offset(0, 15),
    ),
  ];

  List<BoxShadow> get segShadow => [
    BoxShadow(
      color: segShadowColor,
      blurRadius: 6,
      offset: const Offset(0, 2),
    ),
  ];

  List<BoxShadow> get switchThumbShadow => const [
    BoxShadow(
      color: Color(0x2E000000),
      blurRadius: 5,
      offset: Offset(0, 2),
    ),
  ];

  List<BoxShadow> get sftpDragShadow => const [
    BoxShadow(
      color: Color(0x38000000),
      blurRadius: 48,
      offset: Offset(-20, 0),
    ),
  ];

  Color get palSplitDivider => const Color(0x1A191826);

  Border get cardBorder => Border.all(color: cardRingColor, width: 1);

  Border get hairlineBorder => Border.all(color: hairline, width: 1);

  static TermxPalette resolve(Brightness brightness, TermxColorway colorway) {
    final isDark = brightness == Brightness.dark;
    return switch ((isDark, colorway)) {
      (false, TermxColorway.iris) => lightIris,
      (true, TermxColorway.iris) => darkIris,
      (false, TermxColorway.sky) => lightSky,
      (true, TermxColorway.sky) => darkSky,
      (false, TermxColorway.mint) => lightMint,
      (true, TermxColorway.mint) => darkMint,
    };
  }

  static const TermxPalette light = lightIris;
  static const TermxPalette dark = darkIris;

  static const lightIris = TermxPalette(
    brightness: Brightness.light,
    colorway: TermxColorway.iris,
    bg: Color(0xFFF6F6FB),
    bgGlow: Color(0x1C7C6BF0),
    card: Color(0xFFFFFFFF),
    cardIdle: Color(0xFFEFEFF7),
    sheetBg: Color(0xF7F7F6FC),
    sheetGroup: Color(0xFFFFFFFF),
    sheetInput: Color(0xFFF0EFF8),
    chipBg: Color(0xFFEFEFF8),
    chipHover: Color(0xFFE5E3F4),
    hairline: Color(0x11221C48),
    outline: Color(0x24221C48),
    scrim: Color(0x47191826),
    ink: Color(0xFF191826),
    ink2: Color(0xFF525068),
    ink3: Color(0xFF636079),
    accent: Color(0xFF5C49D6),
    accentSoft: Color(0xFFEFEBFD),
    accentGradStart: Color(0xFF7A67F2),
    accentGradEnd: Color(0xFF5B48D6),
    accentShadowColor: Color(0x6B5C49D6),
    accentGlowSmColor: Color(0x7A5C49D6),
    safeStripe: Color(0x1F5C49D6),
    toastAct: Color(0xFFBEB0FF),
    palLtBg: Color(0xFFFBFAFE),
    palLtUser: Color(0xFF0F7B55),
    palLtAccent: Color(0xFF5C49D6),
    palDkBg: Color(0xFF100F17),
    palDkUser: Color(0xFF7CE0B5),
    palDkAccent: Color(0xFFBEB0FF),
    btnPrimaryBg: Color(0xFF5C49D6),
    btnPrimaryInk: Color(0xFFFFFFFF),
    btnBg: Color(0x0E221C48),
    btnHover: Color(0x18221C48),
    btnInk: Color(0xFF191826),
    segBg: Color(0xFFECEBF6),
    segThumb: Color(0xFFFFFFFF),
    segShadowColor: Color(0x17221C48),
    toggleOff: Color(0xFFDCDCE8),
    toggleOn: Color(0xFF5C49D6),
    live: Color(0xFF16A672),
    liveGradStart: Color(0xFF16A672),
    liveGradEnd: Color(0xFF38D39F),
    liveSoft: Color(0xFFE5F8F0),
    okInk: Color(0xFF0F7B55),
    warn: Color(0xFFB45309),
    warnSoft: Color(0xFFFEF3DC),
    danger: Color(0xFFC82341),
    onDanger: Color(0xFFFFFFFF),
    dangerSoft: Color(0x17C82341),
    heroBgStart: Color(0xFF211F30),
    heroBgEnd: Color(0xFF171622),
    heroInk: Color(0xFFF4F3FA),
    heroMuted: Color(0xFF9894B2),
    heroUser: Color(0xFF7DE0B8),
    heroPath: Color(0xFFBEB0FF),
    heroOk: Color(0xFF7DE0B8),
    heroCur: Color(0xFFBEB0FF),
    heroLine: Color(0x17FFFFFF),
    heroRing: Color(0x1FFFFFFF),
    heroShadowColor: Color(0x571B1836),
    lgBg1: Color(0xFFF3F0FE),
    lgBg2: Color(0xFFE8E3FC),
    lgPlate1: Color(0xFFFFFFFF),
    lgPlate2: Color(0xFFFAF9FE),
    lgRim: Color(0x295C49D6),
    lgW1: Color(0xFF191826),
    lgW2: Color(0xFF6653E0),
    lgW3: Color(0xFF9591B0),
    cardShadowColor: Color(0x0E221C48),
    cardRingColor: Color(0x0B221C48),
    floatShadowColor: Color(0x38191826),
  );

  static const darkIris = TermxPalette(
    brightness: Brightness.dark,
    colorway: TermxColorway.iris,
    bg: Color(0xFF14131C),
    bgGlow: Color(0x29A492FF),
    card: Color(0xFF1F1D2B),
    cardIdle: Color(0xFF191723),
    sheetBg: Color(0xF7191723),
    sheetGroup: Color(0xFF242233),
    sheetInput: Color(0xFF171521),
    chipBg: Color(0xFF2A273B),
    chipHover: Color(0xFF343048),
    hairline: Color(0x15E6E0FF),
    outline: Color(0x29E6E0FF),
    scrim: Color(0x9E06050C),
    ink: Color(0xFFF5F4FB),
    ink2: Color(0xFFB2ADC8),
    ink3: Color(0xFFA19CB8),
    accent: Color(0xFFB8A8FF),
    accentSoft: Color(0x26B8A8FF),
    accentGradStart: Color(0xFF8F7BF8),
    accentGradEnd: Color(0xFF6A56E2),
    accentShadowColor: Color(0x7A7A66F5),
    accentGlowSmColor: Color(0x857A66F5),
    safeStripe: Color(0x24B8A8FF),
    toastAct: Color(0xFF5C49D6),
    palLtBg: Color(0xFFFBFAFE),
    palLtUser: Color(0xFF0F7B55),
    palLtAccent: Color(0xFF5C49D6),
    palDkBg: Color(0xFF100F17),
    palDkUser: Color(0xFF7CE0B5),
    palDkAccent: Color(0xFFBEB0FF),
    btnPrimaryBg: Color(0xFF6552DC),
    btnPrimaryInk: Color(0xFFFFFFFF),
    btnBg: Color(0x13E6E0FF),
    btnHover: Color(0x1FE6E0FF),
    btnInk: Color(0xFFF5F4FB),
    segBg: Color(0xFF1A1826),
    segThumb: Color(0xFF2E2B41),
    segShadowColor: Color(0x61000000),
    toggleOff: Color(0xFF302D42),
    toggleOn: Color(0xFF7A67F0),
    live: Color(0xFF7CE0B5),
    liveGradStart: Color(0xFF42C994),
    liveGradEnd: Color(0xFF7CE0B5),
    liveSoft: Color(0x247CE0B5),
    okInk: Color(0xFF7CE0B5),
    warn: Color(0xFFF6C85C),
    warnSoft: Color(0x24F6C85C),
    danger: Color(0xFFF77D94),
    onDanger: Color(0xFF14131C),
    dangerSoft: Color(0x24F77D94),
    heroBgStart: Color(0xFF100F17),
    heroBgEnd: Color(0xFF0B0A10),
    heroInk: Color(0xFFF4F3FA),
    heroMuted: Color(0xFF9894B2),
    heroUser: Color(0xFF7DE0B8),
    heroPath: Color(0xFFBEB0FF),
    heroOk: Color(0xFF7DE0B8),
    heroCur: Color(0xFFBEB0FF),
    heroLine: Color(0x17FFFFFF),
    heroRing: Color(0x38B8A8FF),
    heroShadowColor: Color(0xB8000000),
    lgBg1: Color(0xFF29263B),
    lgBg2: Color(0xFF1A1826),
    lgPlate1: Color(0xFF232033),
    lgPlate2: Color(0xFF171522),
    lgRim: Color(0x29BEB2FF),
    lgW1: Color(0xFFF5F4FB),
    lgW2: Color(0xFFB8A8FF),
    lgW3: Color(0xFF8A85A4),
    cardShadowColor: Color(0x8F000000),
    cardRingColor: Color(0x14FFFFFF),
    floatShadowColor: Color(0xB8000000),
  );

  static const lightSky = TermxPalette(
    brightness: Brightness.light,
    colorway: TermxColorway.sky,
    bg: Color(0xFFF5F8FC),
    bgGlow: Color(0x1C2A92F8),
    card: Color(0xFFFFFFFF),
    cardIdle: Color(0xFFECF2F9),
    sheetBg: Color(0xF7F5F8FC),
    sheetGroup: Color(0xFFFFFFFF),
    sheetInput: Color(0xFFECF2F9),
    chipBg: Color(0xFFECF2F9),
    chipHover: Color(0xFFE0EAF6),
    hairline: Color(0x11221C48),
    outline: Color(0x24221C48),
    scrim: Color(0x47191826),
    ink: Color(0xFF191826),
    ink2: Color(0xFF525068),
    ink3: Color(0xFF636079),
    accent: Color(0xFF1B6EC6),
    accentSoft: Color(0xFFE6F2FE),
    accentGradStart: Color(0xFF3A9BFF),
    accentGradEnd: Color(0xFF1B6EC6),
    accentShadowColor: Color(0x661B6EC6),
    accentGlowSmColor: Color(0x751B6EC6),
    safeStripe: Color(0x1F1B6EC6),
    toastAct: Color(0xFF7EC4FF),
    palLtBg: Color(0xFFF9FCFF),
    palLtUser: Color(0xFF0F7B55),
    palLtAccent: Color(0xFF1B6EC6),
    palDkBg: Color(0xFF0B1018),
    palDkUser: Color(0xFF7CE0B5),
    palDkAccent: Color(0xFF7CC2FF),
    btnPrimaryBg: Color(0xFF1B6EC6),
    btnPrimaryInk: Color(0xFFFFFFFF),
    btnBg: Color(0x0E221C48),
    btnHover: Color(0x18221C48),
    btnInk: Color(0xFF191826),
    segBg: Color(0xFFE9F0F8),
    segThumb: Color(0xFFFFFFFF),
    segShadowColor: Color(0x17221C48),
    toggleOff: Color(0xFFDCDCE8),
    toggleOn: Color(0xFF1E79D8),
    live: Color(0xFF16A672),
    liveGradStart: Color(0xFF16A672),
    liveGradEnd: Color(0xFF38D39F),
    liveSoft: Color(0xFFE5F8F0),
    okInk: Color(0xFF0F7B55),
    warn: Color(0xFFB45309),
    warnSoft: Color(0xFFFEF3DC),
    danger: Color(0xFFC82341),
    onDanger: Color(0xFFFFFFFF),
    dangerSoft: Color(0x17C82341),
    heroBgStart: Color(0xFF172334),
    heroBgEnd: Color(0xFF101926),
    heroInk: Color(0xFFF4F3FA),
    heroMuted: Color(0xFF9894B2),
    heroUser: Color(0xFF7DE0B8),
    heroPath: Color(0xFF7EC4FF),
    heroOk: Color(0xFF7DE0B8),
    heroCur: Color(0xFF7EC4FF),
    heroLine: Color(0x17FFFFFF),
    heroRing: Color(0x1FFFFFFF),
    heroShadowColor: Color(0x571B1836),
    lgBg1: Color(0xFFEBF4FE),
    lgBg2: Color(0xFFDFEEFD),
    lgPlate1: Color(0xFFFFFFFF),
    lgPlate2: Color(0xFFFAF9FE),
    lgRim: Color(0x291B6EC6),
    lgW1: Color(0xFF191826),
    lgW2: Color(0xFF227EE0),
    lgW3: Color(0xFF9591B0),
    cardShadowColor: Color(0x0E221C48),
    cardRingColor: Color(0x0B221C48),
    floatShadowColor: Color(0x38191826),
  );

  static const darkSky = TermxPalette(
    brightness: Brightness.dark,
    colorway: TermxColorway.sky,
    bg: Color(0xFF0F151F),
    bgGlow: Color(0x265CB4FF),
    card: Color(0xFF182130),
    cardIdle: Color(0xFF141B28),
    sheetBg: Color(0xF7131A26),
    sheetGroup: Color(0xFF1D2739),
    sheetInput: Color(0xFF131A26),
    chipBg: Color(0xFF222E42),
    chipHover: Color(0xFF2A3951),
    hairline: Color(0x15E6E0FF),
    outline: Color(0x29E6E0FF),
    scrim: Color(0x9E06050C),
    ink: Color(0xFFF5F4FB),
    ink2: Color(0xFFB2ADC8),
    ink3: Color(0xFFA19CB8),
    accent: Color(0xFF7CC2FF),
    accentSoft: Color(0x267CC2FF),
    accentGradStart: Color(0xFF4BA4FF),
    accentGradEnd: Color(0xFF2478D6),
    accentShadowColor: Color(0x733492F5),
    accentGlowSmColor: Color(0x7A3492F5),
    safeStripe: Color(0x247CC2FF),
    toastAct: Color(0xFF1B6EC6),
    palLtBg: Color(0xFFF9FCFF),
    palLtUser: Color(0xFF0F7B55),
    palLtAccent: Color(0xFF1B6EC6),
    palDkBg: Color(0xFF0B1018),
    palDkUser: Color(0xFF7CE0B5),
    palDkAccent: Color(0xFF7CC2FF),
    btnPrimaryBg: Color(0xFF1F6EC4),
    btnPrimaryInk: Color(0xFFFFFFFF),
    btnBg: Color(0x13E6E0FF),
    btnHover: Color(0x1FE6E0FF),
    btnInk: Color(0xFFF5F4FB),
    segBg: Color(0xFF151D2B),
    segThumb: Color(0xFF243248),
    segShadowColor: Color(0x61000000),
    toggleOff: Color(0xFF27354A),
    toggleOn: Color(0xFF348CE8),
    live: Color(0xFF7CE0B5),
    liveGradStart: Color(0xFF42C994),
    liveGradEnd: Color(0xFF7CE0B5),
    liveSoft: Color(0x247CE0B5),
    okInk: Color(0xFF7CE0B5),
    warn: Color(0xFFF6C85C),
    warnSoft: Color(0x24F6C85C),
    danger: Color(0xFFF77D94),
    onDanger: Color(0xFF14131C),
    dangerSoft: Color(0x24F77D94),
    heroBgStart: Color(0xFF0C121B),
    heroBgEnd: Color(0xFF080C13),
    heroInk: Color(0xFFF4F3FA),
    heroMuted: Color(0xFF9894B2),
    heroUser: Color(0xFF7DE0B8),
    heroPath: Color(0xFF7EC4FF),
    heroOk: Color(0xFF7DE0B8),
    heroCur: Color(0xFF7EC4FF),
    heroLine: Color(0x17FFFFFF),
    heroRing: Color(0x387CC2FF),
    heroShadowColor: Color(0xB8000000),
    lgBg1: Color(0xFF1E2B3E),
    lgBg2: Color(0xFF121A26),
    lgPlate1: Color(0xFF1A2636),
    lgPlate2: Color(0xFF101824),
    lgRim: Color(0x2E7CC2FF),
    lgW1: Color(0xFFF5F4FB),
    lgW2: Color(0xFF7CC2FF),
    lgW3: Color(0xFF8A85A4),
    cardShadowColor: Color(0x8F000000),
    cardRingColor: Color(0x14FFFFFF),
    floatShadowColor: Color(0xB8000000),
  );

  static const lightMint = TermxPalette(
    brightness: Brightness.light,
    colorway: TermxColorway.mint,
    bg: Color(0xFFF5F9F7),
    bgGlow: Color(0x1C109E6B),
    card: Color(0xFFFFFFFF),
    cardIdle: Color(0xFFEBF3EE),
    sheetBg: Color(0xF7F5F9F7),
    sheetGroup: Color(0xFFFFFFFF),
    sheetInput: Color(0xFFEAF3EE),
    chipBg: Color(0xFFEAF3EE),
    chipHover: Color(0xFFDDECE4),
    hairline: Color(0x11221C48),
    outline: Color(0x24221C48),
    scrim: Color(0x47191826),
    ink: Color(0xFF191826),
    ink2: Color(0xFF525068),
    ink3: Color(0xFF636079),
    accent: Color(0xFF0D7D55),
    accentSoft: Color(0xFFE3F6EC),
    accentGradStart: Color(0xFF1EB87F),
    accentGradEnd: Color(0xFF0D8057),
    accentShadowColor: Color(0x610D7D55),
    accentGlowSmColor: Color(0x700D7D55),
    safeStripe: Color(0x1F0D7D55),
    toastAct: Color(0xFF8CE8B8),
    palLtBg: Color(0xFFF9FCFA),
    palLtUser: Color(0xFF0D7D55),
    palLtAccent: Color(0xFF0D7D55),
    palDkBg: Color(0xFF0B120F),
    palDkUser: Color(0xFF7CE4B6),
    palDkAccent: Color(0xFFD6F07A),
    btnPrimaryBg: Color(0xFF0D7D55),
    btnPrimaryInk: Color(0xFFFFFFFF),
    btnBg: Color(0x0E221C48),
    btnHover: Color(0x18221C48),
    btnInk: Color(0xFF191826),
    segBg: Color(0xFFE8F1EC),
    segThumb: Color(0xFFFFFFFF),
    segShadowColor: Color(0x17221C48),
    toggleOff: Color(0xFFDCDCE8),
    toggleOn: Color(0xFF129868),
    live: Color(0xFF16A672),
    liveGradStart: Color(0xFF16A672),
    liveGradEnd: Color(0xFF38D39F),
    liveSoft: Color(0xFFE5F8F0),
    okInk: Color(0xFF0F7B55),
    warn: Color(0xFFB45309),
    warnSoft: Color(0xFFFEF3DC),
    danger: Color(0xFFC82341),
    onDanger: Color(0xFFFFFFFF),
    dangerSoft: Color(0x17C82341),
    heroBgStart: Color(0xFF16241F),
    heroBgEnd: Color(0xFF0F1A16),
    heroInk: Color(0xFFF4F3FA),
    heroMuted: Color(0xFF9894B2),
    heroUser: Color(0xFF8CE8B8),
    heroPath: Color(0xFFD6F07A),
    heroOk: Color(0xFF7DE0B8),
    heroCur: Color(0xFFD6F07A),
    heroLine: Color(0x17FFFFFF),
    heroRing: Color(0x1FFFFFFF),
    heroShadowColor: Color(0x571B1836),
    lgBg1: Color(0xFFE6F7EE),
    lgBg2: Color(0xFFD8F0E4),
    lgPlate1: Color(0xFFFFFFFF),
    lgPlate2: Color(0xFFFAF9FE),
    lgRim: Color(0x290D7D55),
    lgW1: Color(0xFF191826),
    lgW2: Color(0xFF129868),
    lgW3: Color(0xFF9591B0),
    cardShadowColor: Color(0x0E221C48),
    cardRingColor: Color(0x0B221C48),
    floatShadowColor: Color(0x38191826),
  );

  static const darkMint = TermxPalette(
    brightness: Brightness.dark,
    colorway: TermxColorway.mint,
    bg: Color(0xFF101714),
    bgGlow: Color(0x247CE0B5),
    card: Color(0xFF18231E),
    cardIdle: Color(0xFF141D19),
    sheetBg: Color(0xF7121B17),
    sheetGroup: Color(0xFF1D2A24),
    sheetInput: Color(0xFF121B17),
    chipBg: Color(0xFF22312A),
    chipHover: Color(0xFF2A3D34),
    hairline: Color(0x15E6E0FF),
    outline: Color(0x29E6E0FF),
    scrim: Color(0x9E06050C),
    ink: Color(0xFFF5F4FB),
    ink2: Color(0xFFB2ADC8),
    ink3: Color(0xFFA19CB8),
    accent: Color(0xFF7CE4B6),
    accentSoft: Color(0x267CE4B6),
    accentGradStart: Color(0xFF25B07C),
    accentGradEnd: Color(0xFF128258),
    accentShadowColor: Color(0x6B1EB078),
    accentGlowSmColor: Color(0x751EB078),
    safeStripe: Color(0x247CE4B6),
    toastAct: Color(0xFF0D7D55),
    palLtBg: Color(0xFFF9FCFA),
    palLtUser: Color(0xFF0D7D55),
    palLtAccent: Color(0xFF0D7D55),
    palDkBg: Color(0xFF0B120F),
    palDkUser: Color(0xFF7CE4B6),
    palDkAccent: Color(0xFFD6F07A),
    btnPrimaryBg: Color(0xFF0F7F56),
    btnPrimaryInk: Color(0xFFFFFFFF),
    btnBg: Color(0x13E6E0FF),
    btnHover: Color(0x1FE6E0FF),
    btnInk: Color(0xFFF5F4FB),
    segBg: Color(0xFF151F1A),
    segThumb: Color(0xFF24352D),
    segShadowColor: Color(0x61000000),
    toggleOff: Color(0xFF273830),
    toggleOn: Color(0xFF1FA876),
    live: Color(0xFF7CE0B5),
    liveGradStart: Color(0xFF42C994),
    liveGradEnd: Color(0xFF7CE0B5),
    liveSoft: Color(0x247CE0B5),
    okInk: Color(0xFF7CE0B5),
    warn: Color(0xFFF6C85C),
    warnSoft: Color(0x24F6C85C),
    danger: Color(0xFFF77D94),
    onDanger: Color(0xFF14131C),
    dangerSoft: Color(0x24F77D94),
    heroBgStart: Color(0xFF0D1512),
    heroBgEnd: Color(0xFF080E0B),
    heroInk: Color(0xFFF4F3FA),
    heroMuted: Color(0xFF9894B2),
    heroUser: Color(0xFF8CE8B8),
    heroPath: Color(0xFFD6F07A),
    heroOk: Color(0xFF7DE0B8),
    heroCur: Color(0xFFD6F07A),
    heroLine: Color(0x17FFFFFF),
    heroRing: Color(0x387CE4B6),
    heroShadowColor: Color(0xB8000000),
    lgBg1: Color(0xFF1D2D25),
    lgBg2: Color(0xFF111B16),
    lgPlate1: Color(0xFF18261F),
    lgPlate2: Color(0xFF0F1814),
    lgRim: Color(0x2E7CE4B6),
    lgW1: Color(0xFFF5F4FB),
    lgW2: Color(0xFF7CE4B6),
    lgW3: Color(0xFF8A85A4),
    cardShadowColor: Color(0x8F000000),
    cardRingColor: Color(0x14FFFFFF),
    floatShadowColor: Color(0xB8000000),
  );

  static TermxPalette of(BuildContext context) {
    final extension = Theme.of(context).extension<TermxPalette>();
    if (extension != null) return extension;
    return Theme.of(context).brightness == Brightness.dark ? darkIris : lightIris;
  }

  @override
  TermxPalette copyWith({
    Brightness? brightness,
    TermxColorway? colorway,
    Color? bg,
    Color? bgGlow,
    Color? card,
    Color? cardIdle,
    Color? sheetBg,
    Color? sheetGroup,
    Color? sheetInput,
    Color? chipBg,
    Color? chipHover,
    Color? hairline,
    Color? outline,
    Color? scrim,
    Color? ink,
    Color? ink2,
    Color? ink3,
    Color? accent,
    Color? accentSoft,
    Color? accentGradStart,
    Color? accentGradEnd,
    Color? accentShadowColor,
    Color? accentGlowSmColor,
    Color? safeStripe,
    Color? toastAct,
    Color? palLtBg,
    Color? palLtUser,
    Color? palLtAccent,
    Color? palDkBg,
    Color? palDkUser,
    Color? palDkAccent,
    Color? btnPrimaryBg,
    Color? btnPrimaryInk,
    Color? btnBg,
    Color? btnHover,
    Color? btnInk,
    Color? segBg,
    Color? segThumb,
    Color? segShadowColor,
    Color? toggleOff,
    Color? toggleOn,
    Color? live,
    Color? liveGradStart,
    Color? liveGradEnd,
    Color? liveSoft,
    Color? okInk,
    Color? warn,
    Color? warnSoft,
    Color? danger,
    Color? onDanger,
    Color? dangerSoft,
    Color? heroBgStart,
    Color? heroBgEnd,
    Color? heroInk,
    Color? heroMuted,
    Color? heroUser,
    Color? heroPath,
    Color? heroOk,
    Color? heroCur,
    Color? heroLine,
    Color? heroRing,
    Color? heroShadowColor,
    Color? lgBg1,
    Color? lgBg2,
    Color? lgPlate1,
    Color? lgPlate2,
    Color? lgRim,
    Color? lgW1,
    Color? lgW2,
    Color? lgW3,
    Color? cardShadowColor,
    Color? cardRingColor,
    Color? floatShadowColor,
  }) => TermxPalette(
    brightness: brightness ?? this.brightness,
    colorway: colorway ?? this.colorway,
    bg: bg ?? this.bg,
    bgGlow: bgGlow ?? this.bgGlow,
    card: card ?? this.card,
    cardIdle: cardIdle ?? this.cardIdle,
    sheetBg: sheetBg ?? this.sheetBg,
    sheetGroup: sheetGroup ?? this.sheetGroup,
    sheetInput: sheetInput ?? this.sheetInput,
    chipBg: chipBg ?? this.chipBg,
    chipHover: chipHover ?? this.chipHover,
    hairline: hairline ?? this.hairline,
    outline: outline ?? this.outline,
    scrim: scrim ?? this.scrim,
    ink: ink ?? this.ink,
    ink2: ink2 ?? this.ink2,
    ink3: ink3 ?? this.ink3,
    accent: accent ?? this.accent,
    accentSoft: accentSoft ?? this.accentSoft,
    accentGradStart: accentGradStart ?? this.accentGradStart,
    accentGradEnd: accentGradEnd ?? this.accentGradEnd,
    accentShadowColor: accentShadowColor ?? this.accentShadowColor,
    accentGlowSmColor: accentGlowSmColor ?? this.accentGlowSmColor,
    safeStripe: safeStripe ?? this.safeStripe,
    toastAct: toastAct ?? this.toastAct,
    palLtBg: palLtBg ?? this.palLtBg,
    palLtUser: palLtUser ?? this.palLtUser,
    palLtAccent: palLtAccent ?? this.palLtAccent,
    palDkBg: palDkBg ?? this.palDkBg,
    palDkUser: palDkUser ?? this.palDkUser,
    palDkAccent: palDkAccent ?? this.palDkAccent,
    btnPrimaryBg: btnPrimaryBg ?? this.btnPrimaryBg,
    btnPrimaryInk: btnPrimaryInk ?? this.btnPrimaryInk,
    btnBg: btnBg ?? this.btnBg,
    btnHover: btnHover ?? this.btnHover,
    btnInk: btnInk ?? this.btnInk,
    segBg: segBg ?? this.segBg,
    segThumb: segThumb ?? this.segThumb,
    segShadowColor: segShadowColor ?? this.segShadowColor,
    toggleOff: toggleOff ?? this.toggleOff,
    toggleOn: toggleOn ?? this.toggleOn,
    live: live ?? this.live,
    liveGradStart: liveGradStart ?? this.liveGradStart,
    liveGradEnd: liveGradEnd ?? this.liveGradEnd,
    liveSoft: liveSoft ?? this.liveSoft,
    okInk: okInk ?? this.okInk,
    warn: warn ?? this.warn,
    warnSoft: warnSoft ?? this.warnSoft,
    danger: danger ?? this.danger,
    onDanger: onDanger ?? this.onDanger,
    dangerSoft: dangerSoft ?? this.dangerSoft,
    heroBgStart: heroBgStart ?? this.heroBgStart,
    heroBgEnd: heroBgEnd ?? this.heroBgEnd,
    heroInk: heroInk ?? this.heroInk,
    heroMuted: heroMuted ?? this.heroMuted,
    heroUser: heroUser ?? this.heroUser,
    heroPath: heroPath ?? this.heroPath,
    heroOk: heroOk ?? this.heroOk,
    heroCur: heroCur ?? this.heroCur,
    heroLine: heroLine ?? this.heroLine,
    heroRing: heroRing ?? this.heroRing,
    heroShadowColor: heroShadowColor ?? this.heroShadowColor,
    lgBg1: lgBg1 ?? this.lgBg1,
    lgBg2: lgBg2 ?? this.lgBg2,
    lgPlate1: lgPlate1 ?? this.lgPlate1,
    lgPlate2: lgPlate2 ?? this.lgPlate2,
    lgRim: lgRim ?? this.lgRim,
    lgW1: lgW1 ?? this.lgW1,
    lgW2: lgW2 ?? this.lgW2,
    lgW3: lgW3 ?? this.lgW3,
    cardShadowColor: cardShadowColor ?? this.cardShadowColor,
    cardRingColor: cardRingColor ?? this.cardRingColor,
    floatShadowColor: floatShadowColor ?? this.floatShadowColor,
  );

  @override
  TermxPalette lerp(ThemeExtension<TermxPalette>? other, double t) {
    if (other is! TermxPalette) return this;
    return TermxPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      colorway: t < 0.5 ? colorway : other.colorway,
      bg: Color.lerp(bg, other.bg, t)!,
      bgGlow: Color.lerp(bgGlow, other.bgGlow, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardIdle: Color.lerp(cardIdle, other.cardIdle, t)!,
      sheetBg: Color.lerp(sheetBg, other.sheetBg, t)!,
      sheetGroup: Color.lerp(sheetGroup, other.sheetGroup, t)!,
      sheetInput: Color.lerp(sheetInput, other.sheetInput, t)!,
      chipBg: Color.lerp(chipBg, other.chipBg, t)!,
      chipHover: Color.lerp(chipHover, other.chipHover, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      ink2: Color.lerp(ink2, other.ink2, t)!,
      ink3: Color.lerp(ink3, other.ink3, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      accentGradStart: Color.lerp(accentGradStart, other.accentGradStart, t)!,
      accentGradEnd: Color.lerp(accentGradEnd, other.accentGradEnd, t)!,
      accentShadowColor: Color.lerp(
        accentShadowColor,
        other.accentShadowColor,
        t,
      )!,
      accentGlowSmColor: Color.lerp(
        accentGlowSmColor,
        other.accentGlowSmColor,
        t,
      )!,
      safeStripe: Color.lerp(safeStripe, other.safeStripe, t)!,
      toastAct: Color.lerp(toastAct, other.toastAct, t)!,
      palLtBg: Color.lerp(palLtBg, other.palLtBg, t)!,
      palLtUser: Color.lerp(palLtUser, other.palLtUser, t)!,
      palLtAccent: Color.lerp(palLtAccent, other.palLtAccent, t)!,
      palDkBg: Color.lerp(palDkBg, other.palDkBg, t)!,
      palDkUser: Color.lerp(palDkUser, other.palDkUser, t)!,
      palDkAccent: Color.lerp(palDkAccent, other.palDkAccent, t)!,
      btnPrimaryBg: Color.lerp(btnPrimaryBg, other.btnPrimaryBg, t)!,
      btnPrimaryInk: Color.lerp(btnPrimaryInk, other.btnPrimaryInk, t)!,
      btnBg: Color.lerp(btnBg, other.btnBg, t)!,
      btnHover: Color.lerp(btnHover, other.btnHover, t)!,
      btnInk: Color.lerp(btnInk, other.btnInk, t)!,
      segBg: Color.lerp(segBg, other.segBg, t)!,
      segThumb: Color.lerp(segThumb, other.segThumb, t)!,
      segShadowColor: Color.lerp(segShadowColor, other.segShadowColor, t)!,
      toggleOff: Color.lerp(toggleOff, other.toggleOff, t)!,
      toggleOn: Color.lerp(toggleOn, other.toggleOn, t)!,
      live: Color.lerp(live, other.live, t)!,
      liveGradStart: Color.lerp(liveGradStart, other.liveGradStart, t)!,
      liveGradEnd: Color.lerp(liveGradEnd, other.liveGradEnd, t)!,
      liveSoft: Color.lerp(liveSoft, other.liveSoft, t)!,
      okInk: Color.lerp(okInk, other.okInk, t)!,
      warn: Color.lerp(warn, other.warn, t)!,
      warnSoft: Color.lerp(warnSoft, other.warnSoft, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      onDanger: Color.lerp(onDanger, other.onDanger, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
      heroBgStart: Color.lerp(heroBgStart, other.heroBgStart, t)!,
      heroBgEnd: Color.lerp(heroBgEnd, other.heroBgEnd, t)!,
      heroInk: Color.lerp(heroInk, other.heroInk, t)!,
      heroMuted: Color.lerp(heroMuted, other.heroMuted, t)!,
      heroUser: Color.lerp(heroUser, other.heroUser, t)!,
      heroPath: Color.lerp(heroPath, other.heroPath, t)!,
      heroOk: Color.lerp(heroOk, other.heroOk, t)!,
      heroCur: Color.lerp(heroCur, other.heroCur, t)!,
      heroLine: Color.lerp(heroLine, other.heroLine, t)!,
      heroRing: Color.lerp(heroRing, other.heroRing, t)!,
      heroShadowColor: Color.lerp(heroShadowColor, other.heroShadowColor, t)!,
      lgBg1: Color.lerp(lgBg1, other.lgBg1, t)!,
      lgBg2: Color.lerp(lgBg2, other.lgBg2, t)!,
      lgPlate1: Color.lerp(lgPlate1, other.lgPlate1, t)!,
      lgPlate2: Color.lerp(lgPlate2, other.lgPlate2, t)!,
      lgRim: Color.lerp(lgRim, other.lgRim, t)!,
      lgW1: Color.lerp(lgW1, other.lgW1, t)!,
      lgW2: Color.lerp(lgW2, other.lgW2, t)!,
      lgW3: Color.lerp(lgW3, other.lgW3, t)!,
      cardShadowColor: Color.lerp(cardShadowColor, other.cardShadowColor, t)!,
      cardRingColor: Color.lerp(cardRingColor, other.cardRingColor, t)!,
      floatShadowColor: Color.lerp(
        floatShadowColor,
        other.floatShadowColor,
        t,
      )!,
    );
  }
}

class TermxTheme {
  static ThemeData light([TermxColorway colorway = TermxColorway.iris]) =>
      _build(TermxPalette.resolve(Brightness.light, colorway));

  static ThemeData dark([TermxColorway colorway = TermxColorway.iris]) =>
      _build(TermxPalette.resolve(Brightness.dark, colorway));

  static SystemUiOverlayStyle overlayStyleFor(
    Brightness brightness, [
    TermxColorway colorway = TermxColorway.iris,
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
    final isDark = palette.isDark;
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: palette.accent,
          brightness: brightness,
        ).copyWith(
          primary: palette.btnPrimaryBg,
          onPrimary: palette.btnPrimaryInk,
          primaryContainer: palette.accentSoft,
          onPrimaryContainer: palette.accent,
          secondary: palette.live,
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
          error: palette.danger,
          onError: palette.onDanger,
        );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.bg,
      extensions: [palette],
    );

    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: palette.bg,
        foregroundColor: palette.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        systemOverlayStyle: overlayStyleFor(brightness, palette.colorway),
        titleTextStyle: TermxTypography.title(palette.ink),
      ),
      cardTheme: CardThemeData(
        color: palette.card,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(borderRadius: TermxRadius.brXl),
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
        hintStyle: TermxTypography.sub(palette.ink3),
        border: OutlineInputBorder(
          borderRadius: TermxRadius.brMd,
          borderSide: BorderSide(color: palette.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: TermxRadius.brMd,
          borderSide: BorderSide(color: palette.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: TermxRadius.brMd,
          borderSide: BorderSide(color: palette.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: TermxRadius.brMd,
          borderSide: BorderSide(color: palette.danger, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: TermxRadius.brMd,
          borderSide: BorderSide(color: palette.danger, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.btnPrimaryBg,
          foregroundColor: palette.btnPrimaryInk,
          elevation: 0,
          minimumSize: const Size(0, TermxSizes.cta),
          padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s5),
          shape: const RoundedRectangleBorder(borderRadius: TermxRadius.brPill),
          textStyle: TermxTypography.body(
            palette.btnPrimaryInk,
            weight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: palette.sheetGroup,
          foregroundColor: palette.ink,
          side: BorderSide(color: palette.hairline),
          minimumSize: const Size(0, TermxSizes.cta),
          padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s5),
          shape: const RoundedRectangleBorder(borderRadius: TermxRadius.brPill),
          textStyle: TermxTypography.body(palette.ink, weight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.accent,
          shape: const RoundedRectangleBorder(borderRadius: TermxRadius.brPill),
          textStyle: TermxTypography.sub(
            palette.accent,
            weight: FontWeight.w600,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.sheetGroup,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: TermxRadius.brXl),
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
      popupMenuTheme: PopupMenuThemeData(
        color: palette.sheetGroup,
        surfaceTintColor: Colors.transparent,
        elevation: isDark ? 6 : 10,
        shadowColor: palette.floatShadowColor,
        shape: RoundedRectangleBorder(
          borderRadius: TermxRadius.brLg,
          side: BorderSide(color: palette.hairline),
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
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return palette.segThumb;
            }
            return palette.segBg;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return palette.ink;
            }
            return palette.ink2;
          }),
          side: const WidgetStatePropertyAll(BorderSide.none),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: TermxRadius.brPill),
          ),
          textStyle: WidgetStatePropertyAll(
            TermxTypography.sub(palette.ink, weight: FontWeight.w600),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.toggleOn;
          }
          return palette.toggleOff;
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: palette.accent,
        inactiveTrackColor: palette.toggleOff,
        thumbColor: palette.accent,
        overlayColor: palette.accentSoft,
        trackHeight: 4,
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.btnPrimaryBg;
          }
          return Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll(palette.btnPrimaryInk),
        side: BorderSide(color: palette.outline, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    );
  }
}
