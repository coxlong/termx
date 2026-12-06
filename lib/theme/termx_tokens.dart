import 'package:material_ui/material_ui.dart';

/// Curated brand colorways matching TermX Soft Sculpted & Lively v0.4.0.
enum TermxColorway {
  iris('薰衣草', Color(0xFF7A67F2)),
  sky('晴空', Color(0xFF3A9BFF)),
  mint('青柠', Color(0xFF1EB87F));

  const TermxColorway(this.label, this.swatch);

  final String label;
  final Color swatch;
}

/// 4px spatial rhythm & global alignment spine.
abstract final class TermxSpacing {
  static const double s1 = 4;
  static const double s2 = 8;
  static const double s3 = 12;
  static const double s4 = 16;
  static const double s5 = 20;
  static const double s6 = 24;

  static const double pagePx = s4;
  static const double cardP = s4;
  static const double stackGap = s3;
  static const double itemGap = s2;

  /// Horizontal safe edge reserved for OS back gestures (Android/iOS).
  static const double safeEdge = 28;

  /// Home host-row swipe reveal travel & tray width.
  static const double rowSwipeWidth = 132;
  static const double rowActionsWidth = 146;

  static const EdgeInsets pagePadding = EdgeInsets.symmetric(
    horizontal: pagePx,
  );
  static const EdgeInsets cardPadding = EdgeInsets.all(cardP);
  static const EdgeInsets sheetScrollPadding = EdgeInsets.fromLTRB(
    pagePx,
    0,
    pagePx,
    s4,
  );
  static const EdgeInsets homeScrollPadding = EdgeInsets.fromLTRB(
    pagePx,
    s2,
    pagePx,
    s5,
  );
  static const EdgeInsets paneScrollPadding = EdgeInsets.fromLTRB(
    pagePx,
    s2,
    pagePx,
    32,
  );
}

/// Organic soft corner radius scale.
abstract final class TermxRadius {
  static const double xs = 10;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double sheet = 28;
  static const double pill = 999;

  static const BorderRadius brXs = BorderRadius.all(Radius.circular(xs));
  static const BorderRadius brSm = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius brMd = BorderRadius.all(Radius.circular(md));
  static const BorderRadius brLg = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius brXl = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius brSheet = BorderRadius.all(Radius.circular(sheet));
  static const BorderRadius brSheetTop = BorderRadius.vertical(
    top: Radius.circular(sheet),
  );
  static const BorderRadius brPill = BorderRadius.all(Radius.circular(pill));
}

/// Unified control, bar, icon, and touch sizes.
abstract final class TermxSizes {
  static const double ctrl = 32;
  static const double row = 44;
  static const double cta = 48;
  static const double bar = 50;
  static const double topBar = 42;

  static const double circleBtn = 38;
  static const double sheetCloseBtn = 34;
  static const double topIconBtn = 38;
  static const double topActionAccent = 34;

  static const double dockBrowseHeight = 40;
  static const double dockTypingHeight = 38;
  static const double dockKeyHeight = 28;
  static const double dockKeyMinWidth = 26;
  static const double dockTypingKeyMinWidth = 28;
  static const double dockActBtn = 30;
  static const double dockRestoreHeight = 34;

  static const double hostRowMinHeight = 60;
  static const double fileRowMinHeight = 54;
  static const double fileIconBox = 34;
  static const double swipeActionHeight = 44;
  static const double sessionChipHeight = 30;
  static const double quickPillHeight = 38;

  static const double switchWidth = 46;
  static const double switchHeight = 28;
  static const double switchThumb = 22;

  static const double sheetHandleWidth = 38;
  static const double sheetHandleHeight = 4;

  static const double liveDot = 7;
  static const double smallDot = 6;
  static const double iconXs = 14;
  static const double iconSm = 15;
  static const double iconMd = 16;
  static const double iconStd = 18;
  static const double iconNav = 19;
  static const double logoHome = 28;
  static const double logoFooter = 18;
  static const double emptyEmblem = 92;
  static const double emptyLogo = 58;

  static const double rulerHeight = 46;
  static const double rulerTickWidth = 14;
}

/// Unified spring motion system.
abstract final class TermxMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration med = Duration(milliseconds: 240);
  static const Duration page = Duration(milliseconds: 320);

  static const Curve ease = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Curve spring = Cubic(0.22, 1.12, 0.36, 1.0);
}

/// Strict 4-step UI typography scale + monospace helpers.
abstract final class TermxTypography {
  static const double titleSize = 20;
  static const double bodySize = 15;
  static const double subSize = 13;
  static const double metaSize = 11;

  static const double lhTight = 1.25;
  static const double lhBody = 1.42;
  static const double lhProse = 1.56;

  static const List<String> monoFallback = <String>[
    'SF Mono',
    'JetBrains Mono',
    'Menlo',
    'Monaco',
    'Consolas',
    'Liberation Mono',
    'Noto Sans Mono CJK SC',
    'monospace',
  ];

  static TextStyle title(Color color, {FontWeight weight = FontWeight.w700}) =>
      TextStyle(
        fontSize: titleSize,
        fontWeight: weight,
        height: lhTight,
        letterSpacing: -0.4,
        color: color,
      );

  static TextStyle body(
    Color color, {
    FontWeight weight = FontWeight.w500,
    double? height,
  }) => TextStyle(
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
    fontSize: subSize,
    fontWeight: weight,
    height: height ?? lhBody,
    color: color,
  );

  static TextStyle meta(
    Color color, {
    FontWeight weight = FontWeight.w500,
    bool tabular = false,
  }) => TextStyle(
    fontSize: metaSize,
    fontWeight: weight,
    height: lhTight,
    color: color,
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
  );

  static TextStyle mono({
    double fontSize = subSize,
    FontWeight fontWeight = FontWeight.w400,
    Color? color,
    double? height,
    double? letterSpacing,
    bool tabular = false,
  }) => TextStyle(
    fontFamily: 'monospace',
    fontFamilyFallback: monoFallback,
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
  );
}
