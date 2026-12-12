import 'package:material_ui/material_ui.dart';

/// Each family has a light and dark theme for system appearance changes.
enum TermxColorway { neutral, marine, earth }

/// 4px spatial rhythm & global alignment spine.
abstract final class TermxSpacing {
  static const double s05 = 2;
  static const double s075 = 3;
  static const double s1 = 4;
  static const double s15 = 6;
  static const double s2 = 8;
  static const double s25 = 10;
  static const double s3 = 12;
  static const double s35 = 14;
  static const double s4 = 16;
  static const double s45 = 18;
  static const double s5 = 20;
  static const double s6 = 24;
  static const double s8 = 32;

  static const double pagePx = s4;
  static const double cardP = s4;
  static const double stackGap = s3;
  static const double itemGap = s2;

  /// Horizontal safe edge reserved for OS back gestures (Android/iOS).
  static const double safeEdge = 28;

  /// Home host-row swipe reveal travel & tray width.
  static const double rowSwipeWidth = 176;
  static const double rowActionsWidth = 192;

  static const EdgeInsets cardPadding = EdgeInsets.all(cardP);
  static const EdgeInsets compactCardPadding = EdgeInsets.all(s35);
  static const EdgeInsets chipPadding = EdgeInsets.symmetric(
    horizontal: s25,
    vertical: s1,
  );
  static const EdgeInsets pillPadding = EdgeInsets.symmetric(
    horizontal: s35,
    vertical: s15,
  );
  static const EdgeInsets paneScrollPadding = EdgeInsets.fromLTRB(
    pagePx,
    s2,
    pagePx,
    s8,
  );
}

/// Shared radius scale for controls, panels, and sheets.
abstract final class TermxRadius {
  static const double xs = 7;
  static const double sm = 10;
  static const double md = 12;
  static const double lg = 16;
  static const double sheet = 26;
  static const double pill = 999;

  static const BorderRadius brXs = BorderRadius.all(Radius.circular(xs));
  static const BorderRadius brSm = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius brMd = BorderRadius.all(Radius.circular(md));
  static const BorderRadius brLg = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius brSheetTop = BorderRadius.vertical(
    top: Radius.circular(sheet),
  );
  static const BorderRadius brPill = BorderRadius.all(Radius.circular(pill));
}

/// Unified, deduplicated control, bar, icon, and surface dimensions.
abstract final class TermxSizes {
  // Interactive heights
  static const double chip = 30;
  static const double ctrl = 32;
  static const double compactBtn = 34;
  static const double circleBtn = 40;
  static const double topBar = 46;
  static const double row = 44;
  static const double cta = 48;
  static const double extraKeysBar = 48;
  static const double bar = 50;
  static const double fileRow = 54;
  static const double hostRow = 70;

  // Component geometry
  static const double touchMin = 36;
  static const double extraKeyH = 36;
  static const double switchW = 43;
  static const double switchH = 26;
  static const double switchThumb = 20;
  static const double handleW = 32;
  static const double handleH = 4;
  static const double segW = 216;
  static const double segCompactW = 152;
  static const double segH = 38;
  static const double swatchH = 40;
  static const double peekPillH = 36;
  static const double failIcon = 48;
  static const double stateSubMaxW = 264;

  // Dots, icons, logos, progress & preview bounds
  static const double dotSm = 6;
  static const double dot = 7;
  static const double iconXxs = 10;
  static const double iconXs = 14;
  static const double iconSm = 16;
  static const double iconMd = 18;
  static const double iconBar = 20;
  static const double iconLg = 24;
  static const double iconXl = 36;
  static const double logoFooter = 18;
  static const double logoHome = 28;
  static const double spinnerSm = 24;
  static const double spinnerLg = 40;
  static const double spinnerStroke = 2.5;
  static const double progressTrackH = 6;
  static const double meterTrackH = 7;
  static const double sparklineH = 34;
  static const double previewMaxH = 280;
  static const double imagePreviewH = 200;
  static const double emptyBoxH = 160;

  // Responsive wide-screen (tablet / foldable / landscape) max content widths
  static const double sheetMaxW = 560;
  static const double homeMaxW = 640;
  static const double sftpMaxW = 720;
}

/// Centralized opacity scale.
abstract final class TermxOpacity {
  static const double focusTint = 0.055;
  static const double glass = 0.10;
  static const double selectLight = 0.28;
  static const double subtle = 0.32;
  static const double selectDark = 0.34;
  static const double disabled = 0.48;
  static const double muted = 0.60;
  static const double soft = 0.72;
  static const double dim = 0.80;
  static const double overlay = 0.92;
}

/// Unified spring motion and feedback timing tokens.
abstract final class TermxMotion {
  static const Duration press = Duration(milliseconds: 90);
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration med = Duration(milliseconds: 240);
  static const Duration page = Duration(milliseconds: 255);
  static const Duration shake = Duration(milliseconds: 320);
  static const Duration bar = Duration(milliseconds: 360);
  static const Duration badge = Duration(milliseconds: 900);
  static const Duration toast = Duration(milliseconds: 2200);

  static const Curve ease = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Curve spring = Cubic(0.22, 1.12, 0.36, 1.0);

  /// Respects OS "Reduce Motion" accessibility preference.
  static Duration of(BuildContext context, Duration normal) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;
}

/// Strict UI typography scale + monospace helpers.
abstract final class TermxTypography {
  static const double titleSize = 20;
  static const double bodySize = 15;
  static const double subSize = 13;
  static const double codeSize = 12;
  static const double metaSize = 11.5;

  static const double lhTight = 1.25;
  static const double lhBody = 1.42;
  static const double lhProse = 1.56;

  static const sansFallback = ['Noto Sans SC', 'PingFang SC', 'sans-serif'];

  static const String monoPrimary = 'JetBrainsMono';

  static const List<String> monoFallback = <String>[
    'SymbolsNerdFontMono',
    'SF Mono',
    'JetBrains Mono',
    'Menlo',
    'Monaco',
    'Consolas',
    'Liberation Mono',
    'Noto Sans Mono CJK SC',
    'monospace',
    'Noto Sans SC',
    'PingFang SC',
    'Roboto',
    'sans-serif',
  ];

  static TextStyle pageTitle(Color color) => TextStyle(
    fontFamilyFallback: sansFallback,
    fontSize: 32,
    fontWeight: FontWeight.w700,
    height: 1.15,
    letterSpacing: -0.6,
    color: color,
  );

  static TextStyle title(Color color, {FontWeight weight = FontWeight.w700}) =>
      TextStyle(
        fontFamilyFallback: sansFallback,
        fontSize: titleSize,
        fontWeight: weight,
        height: lhTight,
        letterSpacing: -0.4,
        color: color,
      );

  static TextStyle section(Color color) => TextStyle(
    fontFamilyFallback: sansFallback,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.35,
    letterSpacing: -.2,
    color: color,
  );

  static TextStyle body(
    Color color, {
    FontWeight weight = FontWeight.w500,
    double? height,
  }) => TextStyle(
    fontFamilyFallback: sansFallback,
    fontSize: bodySize,
    fontWeight: weight,
    height: height ?? lhBody,
    letterSpacing: -0.1,
    color: color,
  );

  static TextStyle sub(
    Color color, {
    FontWeight weight = FontWeight.w500,
    double? height,
  }) => TextStyle(
    fontFamilyFallback: sansFallback,
    fontSize: subSize,
    fontWeight: weight,
    height: height ?? lhBody,
    color: color,
  );

  static TextStyle caption(
    Color color, {
    FontWeight weight = FontWeight.w500,
  }) => TextStyle(
    fontFamilyFallback: sansFallback,
    fontSize: codeSize,
    fontWeight: weight,
    height: lhTight,
    color: color,
  );

  static TextStyle meta(
    Color color, {
    FontWeight weight = FontWeight.w500,
    bool tabular = false,
  }) => TextStyle(
    fontFamilyFallback: sansFallback,
    fontSize: metaSize,
    fontWeight: weight,
    height: lhTight,
    color: color,
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
  );

  static TextStyle mono({
    double fontSize = codeSize,
    FontWeight fontWeight = FontWeight.w400,
    Color? color,
    double? height,
    double? letterSpacing,
    bool tabular = false,
  }) => TextStyle(
    fontFamily: monoPrimary,
    fontFamilyFallback: monoFallback,
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
  );
}
