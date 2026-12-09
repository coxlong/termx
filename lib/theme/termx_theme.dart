import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'termx_tokens.dart';

export 'termx_tokens.dart';

/// Global color, surface, semantic, hero, logo, and shadow token table.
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
    required this.hairline,
    required this.outline,
    required this.scrim,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.placeholder,
    required this.accent,
    required this.accentSoft,
    required this.accentGradStart,
    required this.accentGradEnd,
    required this.accentShadowColor,
    required this.accentGlowSmColor,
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
    required this.segShadowColor,
    required this.toggleOff,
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
    required this.heroPath,
    required this.heroOk,
    required this.heroCur,
    required this.heroLine,
    required this.heroRing,
    required this.heroShadowColor,
    required this.lgBg1,
    required this.lgBg2,
    required this.lgPlate1,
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
  final Color hairline;
  final Color outline;
  final Color scrim;
  final Color ink;
  final Color ink2;
  final Color ink3;
  final Color placeholder;

  final Color accent;
  final Color accentSoft;
  final Color accentGradStart;
  final Color accentGradEnd;
  final Color accentShadowColor;
  final Color accentGlowSmColor;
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
  final Color segShadowColor;
  final Color toggleOff;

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

  final Color heroBgStart;
  final Color heroBgEnd;
  final Color heroInk;
  final Color heroMuted;
  final Color heroPath;
  final Color heroOk;
  final Color heroCur;
  final Color heroLine;
  final Color heroRing;
  final Color heroShadowColor;

  final Color lgBg1;
  final Color lgBg2;
  final Color lgPlate1;
  final Color lgRim;
  final Color lgW1;
  final Color lgW2;
  final Color lgW3;

  final Color cardShadowColor;
  final Color cardRingColor;
  final Color floatShadowColor;

  bool get isDark => brightness == Brightness.dark;

  Color get switchThumb => const Color(0xFFFFFFFF);
  Color get heroGlassPill => const Color(0x18FFFFFF);
  Color get palSplitDivider => const Color(0x1A191826);
  Color get focusTint => accent.withValues(alpha: TermxOpacity.focusTint);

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
            blurRadius: 18,
            spreadRadius: -10,
            offset: const Offset(0, 8),
          ),
        ]
      : [
          BoxShadow(
            color: cardShadowColor,
            blurRadius: 12,
            spreadRadius: -3,
            offset: const Offset(0, 2),
          ),
        ];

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
      blurRadius: isDark ? 16 : 14,
      spreadRadius: -5,
      offset: const Offset(0, 5),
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

  List<BoxShadow> get heroCursorShadow => [
    BoxShadow(color: heroCur.withValues(alpha: TermxOpacity.glow), blurRadius: 6),
  ];

  List<BoxShadow> get liveGlowShadow => [
    BoxShadow(
      color: heroOk.withValues(alpha: TermxOpacity.glowStrong),
      blurRadius: 8,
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

  Border get cardBorder => Border.all(color: cardRingColor, width: 1);
  Border get hairlineBorder => Border.all(color: hairline, width: 1);

  static TermxPalette _light({
    required TermxColorway colorway,
    required Color bg,
    required Color bgGlow,
    required Color cardIdle,
    required Color sheetBg,
    required Color sheetInput,
    required Color chipBg,
    required Color accent,
    required Color accentSoft,
    required Color accentGradStart,
    required Color accentGradEnd,
    required Color accentShadowColor,
    required Color accentGlowSmColor,
    required Color toastAct,
    required Color palLtBg,
    required Color palLtUser,
    required Color palLtAccent,
    required Color palDkBg,
    required Color palDkUser,
    required Color palDkAccent,
    required Color btnPrimaryBg,
    required Color segBg,
    required Color heroBgStart,
    required Color heroBgEnd,
    required Color heroPath,
    required Color heroCur,
    required Color lgBg1,
    required Color lgBg2,
    required Color lgRim,
    required Color lgW2,
    Color hairline = const Color(0x11221C48),
    Color outline = const Color(0x24221C48),
    Color ink = const Color(0xFF191826),
    Color ink2 = const Color(0xFF525068),
    Color ink3 = const Color(0xFF636079),
    Color placeholder = const Color(0xFF6A6782),
    Color btnBg = const Color(0x0E221C48),
  }) => TermxPalette(
    brightness: Brightness.light,
    colorway: colorway,
    bg: bg,
    bgGlow: bgGlow,
    card: const Color(0xFFFFFFFF),
    cardIdle: cardIdle,
    sheetBg: sheetBg,
    sheetGroup: const Color(0xFFFFFFFF),
    sheetInput: sheetInput,
    chipBg: chipBg,
    hairline: hairline,
    outline: outline,
    scrim: const Color(0x47191826),
    ink: ink,
    ink2: ink2,
    ink3: ink3,
    placeholder: placeholder,
    accent: accent,
    accentSoft: accentSoft,
    accentGradStart: accentGradStart,
    accentGradEnd: accentGradEnd,
    accentShadowColor: accentShadowColor,
    accentGlowSmColor: accentGlowSmColor,
    toastAct: toastAct,
    palLtBg: palLtBg,
    palLtUser: palLtUser,
    palLtAccent: palLtAccent,
    palDkBg: palDkBg,
    palDkUser: palDkUser,
    palDkAccent: palDkAccent,
    btnPrimaryBg: btnPrimaryBg,
    btnPrimaryInk: const Color(0xFFFFFFFF),
    btnBg: btnBg,
    segBg: segBg,
    segThumb: const Color(0xFFFFFFFF),
    segShadowColor: const Color(0x17221C48),
    toggleOff: const Color(0xFF8F8CA6),
    live: const Color(0xFF16A672),
    liveGradStart: const Color(0xFF16A672),
    liveGradEnd: const Color(0xFF38D39F),
    liveSoft: const Color(0xFFE5F8F0),
    okInk: const Color(0xFF0F7B55),
    warn: const Color(0xFFB45309),
    warnSoft: const Color(0xFFFEF3DC),
    danger: const Color(0xFFBE1E3C),
    onDanger: const Color(0xFFFFFFFF),
    dangerSoft: const Color(0x17BE1E3C),
    heroBgStart: heroBgStart,
    heroBgEnd: heroBgEnd,
    heroInk: const Color(0xFFF4F3FA),
    heroMuted: const Color(0xFF9894B2),
    heroPath: heroPath,
    heroOk: const Color(0xFF7DE0B8),
    heroCur: heroCur,
    heroLine: const Color(0x17FFFFFF),
    heroRing: const Color(0x1FFFFFFF),
    heroShadowColor: const Color(0x571B1836),
    lgBg1: lgBg1,
    lgBg2: lgBg2,
    lgPlate1: const Color(0xFFFFFFFF),
    lgRim: lgRim,
    lgW1: const Color(0xFF191826),
    lgW2: lgW2,
    lgW3: const Color(0xFF9591B0),
    cardShadowColor: const Color(0x0E221C48),
    cardRingColor: const Color(0x0B221C48),
    floatShadowColor: const Color(0x38191826),
  );

  static TermxPalette _dark({
    required TermxColorway colorway,
    required Color bg,
    required Color bgGlow,
    required Color card,
    required Color cardIdle,
    required Color sheetBg,
    required Color sheetGroup,
    required Color sheetInput,
    required Color chipBg,
    required Color accent,
    required Color accentSoft,
    required Color accentGradStart,
    required Color accentGradEnd,
    required Color accentShadowColor,
    required Color accentGlowSmColor,
    required Color toastAct,
    required Color palLtBg,
    required Color palLtUser,
    required Color palLtAccent,
    required Color palDkBg,
    required Color palDkUser,
    required Color palDkAccent,
    required Color btnPrimaryBg,
    required Color segBg,
    required Color segThumb,
    required Color toggleOff,
    required Color heroBgStart,
    required Color heroBgEnd,
    required Color heroPath,
    required Color heroCur,
    required Color heroRing,
    required Color lgBg1,
    required Color lgBg2,
    required Color lgPlate1,
    required Color lgRim,
    required Color lgW2,
    Color hairline = const Color(0x17E6E0FF),
    Color outline = const Color(0x2BE6E0FF),
    Color ink = const Color(0xFFF5F4FB),
    Color ink2 = const Color(0xFFB8B3CE),
    Color ink3 = const Color(0xFFA49FBC),
    Color placeholder = const Color(0xFF948FAF),
    Color btnBg = const Color(0x14E6E0FF),
  }) => TermxPalette(
    brightness: Brightness.dark,
    colorway: colorway,
    bg: bg,
    bgGlow: bgGlow,
    card: card,
    cardIdle: cardIdle,
    sheetBg: sheetBg,
    sheetGroup: sheetGroup,
    sheetInput: sheetInput,
    chipBg: chipBg,
    hairline: hairline,
    outline: outline,
    scrim: const Color(0x9E06050C),
    ink: ink,
    ink2: ink2,
    ink3: ink3,
    placeholder: placeholder,
    accent: accent,
    accentSoft: accentSoft,
    accentGradStart: accentGradStart,
    accentGradEnd: accentGradEnd,
    accentShadowColor: accentShadowColor,
    accentGlowSmColor: accentGlowSmColor,
    toastAct: toastAct,
    palLtBg: palLtBg,
    palLtUser: palLtUser,
    palLtAccent: palLtAccent,
    palDkBg: palDkBg,
    palDkUser: palDkUser,
    palDkAccent: palDkAccent,
    btnPrimaryBg: btnPrimaryBg,
    btnPrimaryInk: const Color(0xFFFFFFFF),
    btnBg: btnBg,
    segBg: segBg,
    segThumb: segThumb,
    segShadowColor: const Color(0x61000000),
    toggleOff: toggleOff,
    live: const Color(0xFF7CE0B5),
    liveGradStart: const Color(0xFF42C994),
    liveGradEnd: const Color(0xFF7CE0B5),
    liveSoft: const Color(0x247CE0B5),
    okInk: const Color(0xFF7CE0B5),
    warn: const Color(0xFFF6C85C),
    warnSoft: const Color(0x24F6C85C),
    danger: const Color(0xFFF77D94),
    onDanger: const Color(0xFF14131C),
    dangerSoft: const Color(0x24F77D94),
    heroBgStart: heroBgStart,
    heroBgEnd: heroBgEnd,
    heroInk: const Color(0xFFF4F3FA),
    heroMuted: const Color(0xFF9894B2),
    heroPath: heroPath,
    heroOk: const Color(0xFF7DE0B8),
    heroCur: heroCur,
    heroLine: const Color(0x17FFFFFF),
    heroRing: heroRing,
    heroShadowColor: const Color(0xB8000000),
    lgBg1: lgBg1,
    lgBg2: lgBg2,
    lgPlate1: lgPlate1,
    lgRim: lgRim,
    lgW1: const Color(0xFFF5F4FB),
    lgW2: lgW2,
    lgW3: const Color(0xFF8A85A4),
    cardShadowColor: const Color(0x8F000000),
    cardRingColor: const Color(0x14FFFFFF),
    floatShadowColor: const Color(0xB8000000),
  );

  static final lightIris = _light(
    colorway: TermxColorway.iris,
    bg: const Color(0xFFF6F6FB),
    bgGlow: const Color(0x1C7C6BF0),
    cardIdle: const Color(0xFFEFEFF7),
    sheetBg: const Color(0xF7F7F6FC),
    sheetInput: const Color(0xFFF0EFF8),
    chipBg: const Color(0xFFEFEFF8),
    accent: const Color(0xFF5C49D6),
    accentSoft: const Color(0xFFEFEBFD),
    accentGradStart: const Color(0xFF624FD9),
    accentGradEnd: const Color(0xFF4C39C2),
    accentShadowColor: const Color(0x6B5C49D6),
    accentGlowSmColor: const Color(0x7A5C49D6),
    toastAct: const Color(0xFFBEB0FF),
    palLtBg: const Color(0xFFFBFAFE),
    palLtUser: const Color(0xFF0F7B55),
    palLtAccent: const Color(0xFF5C49D6),
    palDkBg: const Color(0xFF100F17),
    palDkUser: const Color(0xFF7CE0B5),
    palDkAccent: const Color(0xFFBEB0FF),
    btnPrimaryBg: const Color(0xFF5C49D6),
    segBg: const Color(0xFFECEBF6),
    heroBgStart: const Color(0xFF211F30),
    heroBgEnd: const Color(0xFF171622),
    heroPath: const Color(0xFFBEB0FF),
    heroCur: const Color(0xFFBEB0FF),
    lgBg1: const Color(0xFFF3F0FE),
    lgBg2: const Color(0xFFE8E3FC),
    lgRim: const Color(0x295C49D6),
    lgW2: const Color(0xFF6653E0),
  );

  static final darkIris = _dark(
    colorway: TermxColorway.iris,
    bg: const Color(0xFF14131C),
    bgGlow: const Color(0x29A492FF),
    card: const Color(0xFF1F1D2B),
    cardIdle: const Color(0xFF191723),
    sheetBg: const Color(0xF7191723),
    sheetGroup: const Color(0xFF242233),
    sheetInput: const Color(0xFF171521),
    chipBg: const Color(0xFF2A273B),
    accent: const Color(0xFFB8A8FF),
    accentSoft: const Color(0x26B8A8FF),
    accentGradStart: const Color(0xFF6A57E0),
    accentGradEnd: const Color(0xFF5341C7),
    accentShadowColor: const Color(0x7A7A66F5),
    accentGlowSmColor: const Color(0x857A66F5),
    toastAct: const Color(0xFF5C49D6),
    palLtBg: const Color(0xFFFBFAFE),
    palLtUser: const Color(0xFF0F7B55),
    palLtAccent: const Color(0xFF5C49D6),
    palDkBg: const Color(0xFF100F17),
    palDkUser: const Color(0xFF7CE0B5),
    palDkAccent: const Color(0xFFBEB0FF),
    btnPrimaryBg: const Color(0xFF6552DC),
    segBg: const Color(0xFF1A1826),
    segThumb: const Color(0xFF2E2B41),
    toggleOff: const Color(0xFF6F6B88),
    heroBgStart: const Color(0xFF100F17),
    heroBgEnd: const Color(0xFF0B0A10),
    heroPath: const Color(0xFFBEB0FF),
    heroCur: const Color(0xFFBEB0FF),
    heroRing: const Color(0x38B8A8FF),
    lgBg1: const Color(0xFF29263B),
    lgBg2: const Color(0xFF1A1826),
    lgPlate1: const Color(0xFF232033),
    lgRim: const Color(0x29BEB2FF),
    lgW2: const Color(0xFFB8A8FF),
  );

  static final lightSky = _light(
    colorway: TermxColorway.sky,
    bg: const Color(0xFFF5F8FC),
    bgGlow: const Color(0x1C2A92F8),
    cardIdle: const Color(0xFFECF2F9),
    sheetBg: const Color(0xF7F5F8FC),
    sheetInput: const Color(0xFFECF2F9),
    chipBg: const Color(0xFFECF2F9),
    accent: const Color(0xFF1B6EC6),
    accentSoft: const Color(0xFFE6F2FE),
    accentGradStart: const Color(0xFF186FC7),
    accentGradEnd: const Color(0xFF1255A3),
    accentShadowColor: const Color(0x661B6EC6),
    accentGlowSmColor: const Color(0x751B6EC6),
    toastAct: const Color(0xFF7EC4FF),
    palLtBg: const Color(0xFFF9FCFF),
    palLtUser: const Color(0xFF0F7B55),
    palLtAccent: const Color(0xFF1B6EC6),
    palDkBg: const Color(0xFF0B1018),
    palDkUser: const Color(0xFF7CE0B5),
    palDkAccent: const Color(0xFF7CC2FF),
    btnPrimaryBg: const Color(0xFF1B6EC6),
    segBg: const Color(0xFFE9F0F8),
    heroBgStart: const Color(0xFF172334),
    heroBgEnd: const Color(0xFF101926),
    heroPath: const Color(0xFF7EC4FF),
    heroCur: const Color(0xFF7EC4FF),
    lgBg1: const Color(0xFFEBF4FE),
    lgBg2: const Color(0xFFDFEEFD),
    lgRim: const Color(0x291B6EC6),
    lgW2: const Color(0xFF227EE0),
    hairline: const Color(0x121A3352),
    outline: const Color(0x241A3352),
    ink: const Color(0xFF141D29),
    ink2: const Color(0xFF47576B),
    ink3: const Color(0xFF5A6B80),
    placeholder: const Color(0xFF607186),
    btnBg: const Color(0x0E1A3352),
  );

  static final darkSky = _dark(
    colorway: TermxColorway.sky,
    bg: const Color(0xFF0F151F),
    bgGlow: const Color(0x265CB4FF),
    card: const Color(0xFF182130),
    cardIdle: const Color(0xFF141B28),
    sheetBg: const Color(0xF7131A26),
    sheetGroup: const Color(0xFF1D2739),
    sheetInput: const Color(0xFF131A26),
    chipBg: const Color(0xFF222E42),
    accent: const Color(0xFF7CC2FF),
    accentSoft: const Color(0x267CC2FF),
    accentGradStart: const Color(0xFF1C74CE),
    accentGradEnd: const Color(0xFF1458A6),
    accentShadowColor: const Color(0x733492F5),
    accentGlowSmColor: const Color(0x7A3492F5),
    toastAct: const Color(0xFF1B6EC6),
    palLtBg: const Color(0xFFF9FCFF),
    palLtUser: const Color(0xFF0F7B55),
    palLtAccent: const Color(0xFF1B6EC6),
    palDkBg: const Color(0xFF0B1018),
    palDkUser: const Color(0xFF7CE0B5),
    palDkAccent: const Color(0xFF7CC2FF),
    btnPrimaryBg: const Color(0xFF1F6EC4),
    segBg: const Color(0xFF151D2B),
    segThumb: const Color(0xFF243248),
    toggleOff: const Color(0xFF62728C),
    heroBgStart: const Color(0xFF0C121B),
    heroBgEnd: const Color(0xFF080C13),
    heroPath: const Color(0xFF7EC4FF),
    heroCur: const Color(0xFF7EC4FF),
    heroRing: const Color(0x387CC2FF),
    lgBg1: const Color(0xFF1E2B3E),
    lgBg2: const Color(0xFF121A26),
    lgPlate1: const Color(0xFF1A2636),
    lgRim: const Color(0x2E7CC2FF),
    lgW2: const Color(0xFF7CC2FF),
    hairline: const Color(0x17D6E8FF),
    outline: const Color(0x2BD6E8FF),
    ink: const Color(0xFFF2F6FC),
    ink2: const Color(0xFFAEC0D8),
    ink3: const Color(0xFF96AAC6),
    placeholder: const Color(0xFF8A9EB9),
    btnBg: const Color(0x14D6E8FF),
  );

  static final lightMint = _light(
    colorway: TermxColorway.mint,
    bg: const Color(0xFFF5F9F7),
    bgGlow: const Color(0x1C109E6B),
    cardIdle: const Color(0xFFEBF3EE),
    sheetBg: const Color(0xF7F5F9F7),
    sheetInput: const Color(0xFFEAF3EE),
    chipBg: const Color(0xFFEAF3EE),
    accent: const Color(0xFF0D7D55),
    accentSoft: const Color(0xFFE3F6EC),
    accentGradStart: const Color(0xFF0C7C54),
    accentGradEnd: const Color(0xFF086141),
    accentShadowColor: const Color(0x610D7D55),
    accentGlowSmColor: const Color(0x700D7D55),
    toastAct: const Color(0xFF8CE8B8),
    palLtBg: const Color(0xFFF9FCFA),
    palLtUser: const Color(0xFF0D7D55),
    palLtAccent: const Color(0xFF0D7D55),
    palDkBg: const Color(0xFF0B120F),
    palDkUser: const Color(0xFF7CE4B6),
    palDkAccent: const Color(0xFFD6F07A),
    btnPrimaryBg: const Color(0xFF0D7D55),
    segBg: const Color(0xFFE8F1EC),
    heroBgStart: const Color(0xFF16241F),
    heroBgEnd: const Color(0xFF0F1A16),
    heroPath: const Color(0xFFD6F07A),
    heroCur: const Color(0xFFD6F07A),
    lgBg1: const Color(0xFFE6F7EE),
    lgBg2: const Color(0xFFD8F0E4),
    lgRim: const Color(0x290D7D55),
    lgW2: const Color(0xFF129868),
    hairline: const Color(0x12153629),
    outline: const Color(0x24153629),
    ink: const Color(0xFF14211C),
    ink2: const Color(0xFF465C52),
    ink3: const Color(0xFF586F65),
    placeholder: const Color(0xFF5D756A),
    btnBg: const Color(0x0E153629),
  );

  static final darkMint = _dark(
    colorway: TermxColorway.mint,
    bg: const Color(0xFF101714),
    bgGlow: const Color(0x247CE0B5),
    card: const Color(0xFF18231E),
    cardIdle: const Color(0xFF141D19),
    sheetBg: const Color(0xF7121B17),
    sheetGroup: const Color(0xFF1D2A24),
    sheetInput: const Color(0xFF121B17),
    chipBg: const Color(0xFF22312A),
    accent: const Color(0xFF7CE4B6),
    accentSoft: const Color(0x267CE4B6),
    accentGradStart: const Color(0xFF0D8057),
    accentGradEnd: const Color(0xFF096343),
    accentShadowColor: const Color(0x6B1EB078),
    accentGlowSmColor: const Color(0x751EB078),
    toastAct: const Color(0xFF0D7D55),
    palLtBg: const Color(0xFFF9FCFA),
    palLtUser: const Color(0xFF0D7D55),
    palLtAccent: const Color(0xFF0D7D55),
    palDkBg: const Color(0xFF0B120F),
    palDkUser: const Color(0xFF7CE4B6),
    palDkAccent: const Color(0xFFD6F07A),
    btnPrimaryBg: const Color(0xFF0F7F56),
    segBg: const Color(0xFF151F1A),
    segThumb: const Color(0xFF24352D),
    toggleOff: const Color(0xFF60776D),
    heroBgStart: const Color(0xFF0D1512),
    heroBgEnd: const Color(0xFF080E0B),
    heroPath: const Color(0xFFD6F07A),
    heroCur: const Color(0xFFD6F07A),
    heroRing: const Color(0x387CE4B6),
    lgBg1: const Color(0xFF1D2D25),
    lgBg2: const Color(0xFF111B16),
    lgPlate1: const Color(0xFF18261F),
    lgRim: const Color(0x2E7CE4B6),
    lgW2: const Color(0xFF7CE4B6),
    hairline: const Color(0x17D4F5E5),
    outline: const Color(0x2BD4F5E5),
    ink: const Color(0xFFF2F9F5),
    ink2: const Color(0xFFAEC5BA),
    ink3: const Color(0xFF95B0A4),
    placeholder: const Color(0xFF88A397),
    btnBg: const Color(0x14D4F5E5),
  );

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
    return Theme.of(context).brightness == Brightness.dark ? darkIris : lightIris;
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
      bgGlow: c(bgGlow, other.bgGlow),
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
      accentGradStart: c(accentGradStart, other.accentGradStart),
      accentGradEnd: c(accentGradEnd, other.accentGradEnd),
      accentShadowColor: c(accentShadowColor, other.accentShadowColor),
      accentGlowSmColor: c(accentGlowSmColor, other.accentGlowSmColor),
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
      segShadowColor: c(segShadowColor, other.segShadowColor),
      toggleOff: c(toggleOff, other.toggleOff),
      live: c(live, other.live),
      liveGradStart: c(liveGradStart, other.liveGradStart),
      liveGradEnd: c(liveGradEnd, other.liveGradEnd),
      liveSoft: c(liveSoft, other.liveSoft),
      okInk: c(okInk, other.okInk),
      warn: c(warn, other.warn),
      warnSoft: c(warnSoft, other.warnSoft),
      danger: c(danger, other.danger),
      onDanger: c(onDanger, other.onDanger),
      dangerSoft: c(dangerSoft, other.dangerSoft),
      heroBgStart: c(heroBgStart, other.heroBgStart),
      heroBgEnd: c(heroBgEnd, other.heroBgEnd),
      heroInk: c(heroInk, other.heroInk),
      heroMuted: c(heroMuted, other.heroMuted),
      heroPath: c(heroPath, other.heroPath),
      heroOk: c(heroOk, other.heroOk),
      heroCur: c(heroCur, other.heroCur),
      heroLine: c(heroLine, other.heroLine),
      heroRing: c(heroRing, other.heroRing),
      heroShadowColor: c(heroShadowColor, other.heroShadowColor),
      lgBg1: c(lgBg1, other.lgBg1),
      lgBg2: c(lgBg2, other.lgBg2),
      lgPlate1: c(lgPlate1, other.lgPlate1),
      lgRim: c(lgRim, other.lgRim),
      lgW1: c(lgW1, other.lgW1),
      lgW2: c(lgW2, other.lgW2),
      lgW3: c(lgW3, other.lgW3),
      cardShadowColor: c(cardShadowColor, other.cardShadowColor),
      cardRingColor: c(cardRingColor, other.cardRingColor),
      floatShadowColor: c(floatShadowColor, other.floatShadowColor),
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
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.bg,
      extensions: [palette],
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
          foregroundColor: palette.accent,
          shape: const RoundedRectangleBorder(borderRadius: TermxRadius.brPill),
          textStyle: TermxTypography.sub(
            palette.accent,
            weight: FontWeight.w600,
          ),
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
