import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme/termx_theme.dart';

/// Unified modal bottom sheet presentation with blurred scrim & soft 28px top corners.
Future<T?> showTermxSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isDismissible = true,
  bool enableDrag = true,
}) {
  final palette = TermxPalette.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    backgroundColor: Colors.transparent,
    barrierColor: palette.scrim,
    builder: (sheetContext) => BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: builder(sheetContext),
    ),
  );
}

/// Consistent floating pill toast notification respecting global tokens.
void showTermxToast(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 2200),
        action: actionLabel != null && onAction != null
            ? SnackBarAction(label: actionLabel, onPressed: onAction)
            : null,
      ),
    );
}

/// Soft radial top glow canvas behind Home and SFTP screens.
class TermxCanvasBackground extends StatelessWidget {
  const TermxCanvasBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.bg,
        gradient: RadialGradient(
          center: const Alignment(0, -1.15),
          radius: 1.05,
          colors: [palette.bgGlow, palette.bg.withValues(alpha: 0)],
          stops: const [0.0, 0.72],
        ),
      ),
      child: child,
    );
  }
}

/// Sculpted TermX brand emblem (1:1 match with `#termx-logo` SVG symbol).
class TermxLogoMark extends StatelessWidget {
  const TermxLogoMark({super.key, this.size = TermxSizes.logoHome});

  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _TermxLogoPainter(palette)),
    );
  }
}

class _TermxLogoPainter extends CustomPainter {
  const _TermxLogoPainter(this.palette);

  final TermxPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 512.0;
    final sy = size.height / 512.0;
    canvas.save();
    canvas.scale(sx, sy);

    final outerRect = RRect.fromLTRBR(
      24,
      24,
      488,
      488,
      const Radius.circular(124),
    );
    final outerBg = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: const Alignment(0.7, 1.0),
        colors: [palette.lgBg1, palette.lgBg2],
      ).createShader(const Rect.fromLTWH(24, 24, 464, 464));
    canvas.drawRRect(outerRect, outerBg);
    canvas.drawRRect(
      outerRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = palette.lgRim,
    );

    final plateRect = RRect.fromLTRBR(
      66,
      66,
      446,
      446,
      const Radius.circular(86),
    );
    final plateBg = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [palette.lgPlate1, palette.lgPlate2],
      ).createShader(const Rect.fromLTWH(66, 66, 380, 380));
    canvas.drawRRect(plateRect, plateBg);
    canvas.drawRRect(
      plateRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = palette.lgRim,
    );

    final p1 = Path()
      ..moveTo(138, 164)
      ..lineTo(184, 164)
      ..lineTo(256, 256)
      ..lineTo(184, 348)
      ..lineTo(138, 348)
      ..lineTo(210, 256)
      ..close();
    canvas.drawPath(p1, Paint()..color = palette.lgW1);

    final p2 = Path()
      ..moveTo(328, 164)
      ..lineTo(374, 164)
      ..lineTo(309, 247)
      ..lineTo(263, 247)
      ..close();
    canvas.drawPath(p2, Paint()..color = palette.lgW2);

    final p3 = Path()
      ..moveTo(263, 265)
      ..lineTo(309, 265)
      ..lineTo(374, 348)
      ..lineTo(328, 348)
      ..close();
    canvas.drawPath(p3, Paint()..color = palette.lgW3);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TermxLogoPainter oldDelegate) =>
      oldDelegate.palette != palette;
}

/// Top grab handle shared by every bottom sheet.
class SheetDragHandle extends StatelessWidget {
  const SheetDragHandle({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Center(
      child: Container(
        width: TermxSizes.sheetHandleWidth,
        height: TermxSizes.sheetHandleHeight,
        decoration: BoxDecoration(
          color: palette.outline,
          borderRadius: TermxRadius.brPill,
        ),
      ),
    );
  }
}

/// Circular elevated or accent-gradient action button (`.circle-btn`).
class TermxCircleButton extends StatelessWidget {
  const TermxCircleButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.primary = false,
    this.size = TermxSizes.circleBtn,
    this.iconSize = TermxSizes.iconStd,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool primary;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: primary ? null : palette.card,
          gradient: primary ? palette.accentGradient : null,
          shape: BoxShape.circle,
          border: primary ? null : palette.cardBorder,
          boxShadow: primary ? palette.accentShadow : palette.cardShadow,
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Center(
              child: Icon(
                icon,
                size: iconSize,
                color: primary ? palette.btnPrimaryInk : palette.ink2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum TermxDotTone { live, hero, warn, danger }

/// Crisp 7px status dot matching `.live-dot`.
class TermxLiveDot extends StatelessWidget {
  const TermxLiveDot({
    super.key,
    this.tone = TermxDotTone.live,
    this.size = TermxSizes.liveDot,
  });

  final TermxDotTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final color = switch (tone) {
      TermxDotTone.live => palette.live,
      TermxDotTone.hero => palette.heroOk,
      TermxDotTone.warn => palette.warn,
      TermxDotTone.danger => palette.danger,
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: tone == TermxDotTone.hero
            ? [
                BoxShadow(
                  color: palette.heroOk.withValues(alpha: 0.55),
                  blurRadius: 8,
                ),
              ]
            : null,
      ),
    );
  }
}

/// Unified bottom sheet container with 28px top radius, drag handle, header, and scrollable body.
class TermxSheetFrame extends StatelessWidget {
  const TermxSheetFrame({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.titleLeading,
    this.headerTrailing,
    this.onClose,
    this.maxHeightFactor = 0.88,
  });

  final String title;
  final String? subtitle;
  final Widget? titleLeading;
  final Widget? headerTrailing;
  final VoidCallback? onClose;
  final Widget child;
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final media = MediaQuery.of(context);
    final maxHeight = media.size.height * maxHeightFactor;
    final bottomInset = media.viewInsets.bottom;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: BoxDecoration(
          color: palette.sheetBg,
          borderRadius: TermxRadius.brSheetTop,
          border: Border(top: BorderSide(color: palette.hairline)),
          boxShadow: palette.floatShadow,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              const SheetDragHandle(),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  TermxSpacing.pagePx,
                  TermxSpacing.s2,
                  TermxSpacing.s3,
                  TermxSpacing.s2,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              if (titleLeading != null) ...[
                                titleLeading!,
                                const SizedBox(width: TermxSpacing.s2),
                              ],
                              Expanded(
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TermxTypography.title(palette.ink),
                                ),
                              ),
                            ],
                          ),
                          if (subtitle != null && subtitle!.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TermxTypography.mono(
                                fontSize: TermxTypography.subSize,
                                color: palette.ink3,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (headerTrailing != null) ...[
                      const SizedBox(width: TermxSpacing.s2),
                      headerTrailing!,
                    ],
                    const SizedBox(width: TermxSpacing.s1),
                    _SheetCloseButton(
                      onTap: onClose ?? () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    TermxSpacing.pagePx,
                    TermxSpacing.s1,
                    TermxSpacing.pagePx,
                    TermxSpacing.s4 + bottomInset,
                  ),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetCloseButton extends StatelessWidget {
  const _SheetCloseButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Tooltip(
      message: '关闭',
      child: Material(
        color: palette.btnBg,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: TermxSizes.sheetCloseBtn,
            height: TermxSizes.sheetCloseBtn,
            child: Icon(
              Icons.close_rounded,
              size: TermxSizes.iconMd,
              color: palette.ink2,
            ),
          ),
        ),
      ),
    );
  }
}

/// Sculpted grouped card container (`.sgroup`) with inset hairline dividers.
class TermxSettingsGroup extends StatelessWidget {
  const TermxSettingsGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: palette.sheetGroup,
        borderRadius: TermxRadius.brXl,
        border: palette.cardBorder,
        boxShadow: palette.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TermxSpacing.cardP,
                  ),
                  child: Divider(
                    height: 1,
                    thickness: 1,
                    color: palette.hairline,
                  ),
                ),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// Single row inside a [TermxSettingsGroup] (`.sitem`).
class TermxSettingsRow extends StatelessWidget {
  const TermxSettingsRow({
    super.key,
    required this.label,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.labelColor,
    this.accentLabel = false,
  });

  final String label;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? labelColor;
  final bool accentLabel;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final effectiveColor =
        labelColor ?? (accentLabel ? palette.accent : palette.ink);
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: TermxSizes.cta),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TermxSpacing.cardP,
          vertical: TermxSpacing.s3,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TermxTypography.body(
                      effectiveColor,
                      weight: accentLabel ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TermxTypography.sub(palette.ink3),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: TermxSpacing.s3),
              trailing!,
            ],
          ],
        ),
      ),
    );

    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      splashColor: palette.accentSoft,
      highlightColor: palette.btnBg,
      child: content,
    );
  }
}

/// Aligned pill segmented control (`.seg-ctrl`).
class TermxPillSegmentedControl<T> extends StatelessWidget {
  const TermxPillSegmentedControl({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.width,
  });

  final T value;
  final List<(T, String, Color?)> options;
  final ValueChanged<T> onChanged;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final bar = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.segBg,
        borderRadius: TermxRadius.brPill,
      ),
      child: Row(
        children: [
          for (final (optionValue, label, dotColor) in options)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(optionValue),
                child: AnimatedContainer(
                  duration: TermxMotion.fast,
                  curve: TermxMotion.ease,
                  height: TermxSizes.ctrl,
                  decoration: BoxDecoration(
                    color: value == optionValue
                        ? palette.segThumb
                        : Colors.transparent,
                    borderRadius: TermxRadius.brPill,
                    boxShadow: value == optionValue ? palette.segShadow : null,
                  ),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (dotColor != null) ...[
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TermxTypography.sub(
                            value == optionValue ? palette.ink : palette.ink2,
                            weight: value == optionValue
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (width != null) {
      return SizedBox(width: width, child: bar);
    }
    return bar;
  }
}

/// Plump spring toggle switch matching `.switch` (46×28, accent gradient when ON).
class TermxSpringSwitch extends StatelessWidget {
  const TermxSpringSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Semantics(
        toggled: value,
        enabled: onChanged != null,
        child: AnimatedContainer(
          duration: TermxMotion.fast,
          curve: TermxMotion.ease,
          width: TermxSizes.switchWidth,
          height: TermxSizes.switchHeight,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: value ? null : palette.toggleOff,
            gradient: value ? palette.accentGradient : null,
            borderRadius: TermxRadius.brPill,
          ),
          child: AnimatedAlign(
            duration: TermxMotion.fast,
            curve: TermxMotion.spring,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: TermxSizes.switchThumb,
              height: TermxSizes.switchThumb,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: palette.switchThumbShadow,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Primary accent-gradient pill CTA button (`.btn-pri`).
class TermxPrimaryButton extends StatelessWidget {
  const TermxPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final enabled = onPressed != null;
    return Opacity(
      opacity: enabled ? 1 : 0.48,
      child: Container(
        height: TermxSizes.cta,
        decoration: BoxDecoration(
          gradient: palette.accentGradient,
          borderRadius: TermxRadius.brPill,
          boxShadow: enabled ? palette.accentShadow : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: TermxRadius.brPill,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(
                      icon,
                      size: TermxSizes.iconStd,
                      color: palette.btnPrimaryInk,
                    ),
                    const SizedBox(width: TermxSpacing.s2),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TermxTypography.body(
                        palette.btnPrimaryInk,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Secondary elevated pill button (`.btn-sec`).
class TermxSecondaryButton extends StatelessWidget {
  const TermxSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Container(
      height: TermxSizes.cta,
      decoration: BoxDecoration(
        color: palette.sheetGroup,
        borderRadius: TermxRadius.brPill,
        border: palette.cardBorder,
        boxShadow: palette.cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: TermxRadius.brPill,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s5),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: TermxSizes.iconStd, color: palette.ink),
                  const SizedBox(width: TermxSpacing.s2),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TermxTypography.body(
                      palette.ink,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Soft-tinted destructive action pill (`.btn-danger-row`).
class TermxDangerSoftButton extends StatelessWidget {
  const TermxDangerSoftButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Container(
      height: TermxSizes.cta,
      decoration: BoxDecoration(
        color: palette.dangerSoft,
        borderRadius: TermxRadius.brPill,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: TermxRadius.brPill,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Center(
            child: Text(
              label,
              style: TermxTypography.body(
                palette.danger,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Optional visual overlay displaying the 28px L/R OS edge-back safe zones.
class TermxSafeZoneOverlay extends StatelessWidget {
  const TermxSafeZoneOverlay({
    super.key,
    required this.visible,
    this.borderColor,
  });

  final bool visible;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final palette = TermxPalette.of(context);
    final lineColor = borderColor ?? palette.accent;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: TermxSpacing.safeEdge,
            child: CustomPaint(
              painter: _SafeZoneStripePainter(
                stripeColor: palette.safeStripe,
                borderColor: lineColor,
                isLeft: true,
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: TermxSpacing.safeEdge,
            child: CustomPaint(
              painter: _SafeZoneStripePainter(
                stripeColor: palette.safeStripe,
                borderColor: lineColor,
                isLeft: false,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SafeZoneStripePainter extends CustomPainter {
  const _SafeZoneStripePainter({
    required this.stripeColor,
    required this.borderColor,
    required this.isLeft,
  });

  final Color stripeColor;
  final Color borderColor;
  final bool isLeft;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final stripePaint = Paint()
      ..color = stripeColor
      ..strokeWidth = 4;
    const step = 13.0;
    for (var y = -size.width; y < size.height + size.width; y += step) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y + size.width),
        stripePaint,
      );
    }
    final borderPaint = Paint()
      ..color = borderColor.withValues(alpha: 0.72)
      ..strokeWidth = 1;
    final x = isLeft ? size.width - 0.5 : 0.5;
    for (var y = 0.0; y < size.height; y += 8) {
      canvas.drawLine(Offset(x, y), Offset(x, (y + 4).clamp(0, size.height)), borderPaint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SafeZoneStripePainter oldDelegate) =>
      oldDelegate.stripeColor != stripeColor ||
      oldDelegate.borderColor != borderColor ||
      oldDelegate.isLeft != isLeft;
}

class PopupMenuItemRow extends StatelessWidget {
  const PopupMenuItemRow({
    super.key,
    required this.icon,
    required this.label,
    this.color,
  });

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: TermxSizes.iconStd, color: color),
      const SizedBox(width: TermxSpacing.s2),
      Text(label, style: color == null ? null : TextStyle(color: color)),
    ],
  );
}
