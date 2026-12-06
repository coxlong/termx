import 'dart:ui';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/termx_l10n.dart';
import '../theme/termx_theme.dart';

/// Unified modal bottom sheet with blurred scrim & soft 28px top corners.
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
      filter: ImageFilter.blur(
        sigmaX: TermxSizes.blurSigma,
        sigmaY: TermxSizes.blurSigma,
      ),
      child: builder(sheetContext),
    ),
  );
}

/// Consistent sculpted confirmation bottom sheet replacing raw AlertDialog.
Future<bool> showTermxConfirmSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  String? message,
  String? confirmLabel,
  bool destructive = false,
}) async {
  final l10n = context.l10n;
  final confirmed = await showTermxSheet<bool>(
    context,
    builder: (sheetCtx) {
      final palette = TermxPalette.of(sheetCtx);
      return TermxSheetFrame(
        title: title,
        subtitle: subtitle,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (message != null && message.isNotEmpty) ...[
              Text(message, style: TermxTypography.sub(palette.ink2)),
              const SizedBox(height: TermxSpacing.s4),
            ],
            Row(
              children: [
                Expanded(
                  child: TermxSecondaryButton(
                    label: l10n.cancel,
                    onPressed: () => Navigator.pop(sheetCtx, false),
                  ),
                ),
                const SizedBox(width: TermxSpacing.itemGap),
                Expanded(
                  flex: 2,
                  child: destructive
                      ? TermxDangerSoftButton(
                          label: confirmLabel ?? l10n.confirm,
                          onPressed: () => Navigator.pop(sheetCtx, true),
                        )
                      : TermxPrimaryButton(
                          label: confirmLabel ?? l10n.confirm,
                          onPressed: () => Navigator.pop(sheetCtx, true),
                        ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
  return confirmed == true;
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
        duration: TermxMotion.toast,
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

/// Shared sculpted surface card container.
class TermxCard extends StatelessWidget {
  const TermxCard({
    super.key,
    required this.child,
    this.padding,
    this.color,
    this.radius = TermxRadius.brXl,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final BorderRadius radius;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? palette.card,
        borderRadius: radius,
        border: palette.cardBorder,
        boxShadow: palette.cardShadow,
      ),
      clipBehavior: clipBehavior,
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
    canvas.save();
    canvas.scale(size.width / 512.0, size.height / 512.0);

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
        width: TermxSizes.handleW,
        height: TermxSizes.handleH,
        decoration: BoxDecoration(
          color: palette.outline,
          borderRadius: TermxRadius.brPill,
        ),
      ),
    );
  }
}

/// 38px circle icon button (card surface or primary accent gradient).
class TermxCircleButton extends StatelessWidget {
  const TermxCircleButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.primary = false,
    this.size = TermxSizes.circleBtn,
    this.iconSize = TermxSizes.iconMd,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final bool primary;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final button = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: primary ? null : palette.card,
        gradient: primary ? palette.accentGradient : null,
        border: primary ? null : palette.cardBorder,
        boxShadow: primary ? palette.accentShadow : palette.cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Icon(
            icon,
            size: iconSize,
            color: primary ? palette.btnPrimaryInk : palette.ink2,
          ),
        ),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

enum TermxDotTone { live, hero, warn, danger, idle }

/// Compact status indicator dot.
class TermxLiveDot extends StatelessWidget {
  const TermxLiveDot({
    super.key,
    this.tone = TermxDotTone.live,
    this.size = TermxSizes.dot,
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
      TermxDotTone.idle => palette.ink3,
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        boxShadow: tone == TermxDotTone.hero ? palette.liveGlowShadow : null,
      ),
    );
  }
}

/// Shared bottom-sheet frame with handle, title bar, optional trailing, and close button.
class TermxSheetFrame extends StatelessWidget {
  const TermxSheetFrame({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
    this.maxHeightFactor = 0.88,
    this.scrollable = true,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final double maxHeightFactor;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final mq = MediaQuery.of(context);
    final bottomInset = mq.viewInsets.bottom + mq.padding.bottom;

    return Container(
      constraints: BoxConstraints(maxHeight: mq.size.height * maxHeightFactor),
      decoration: BoxDecoration(
        color: palette.sheetBg,
        borderRadius: TermxRadius.brSheetTop,
        border: Border(top: BorderSide(color: palette.hairline)),
        boxShadow: palette.floatShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: TermxSpacing.s25),
          const SheetDragHandle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              TermxSpacing.s5,
              TermxSpacing.s3,
              TermxSpacing.pagePx,
              TermxSpacing.s3,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.title(palette.ink),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: TermxSpacing.s05),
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
                if (trailing != null) ...[
                  const SizedBox(width: TermxSpacing.s2),
                  trailing!,
                ],
                const SizedBox(width: TermxSpacing.s2),
                _SheetCloseButton(onTap: () => Navigator.of(context).pop()),
              ],
            ),
          ),
          Flexible(
            child: scrollable
                ? SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      TermxSpacing.pagePx,
                      0,
                      TermxSpacing.pagePx,
                      TermxSpacing.s5 + bottomInset,
                    ),
                    child: child,
                  )
                : Padding(
                    padding: EdgeInsets.fromLTRB(
                      TermxSpacing.pagePx,
                      0,
                      TermxSpacing.pagePx,
                      TermxSpacing.s5 + bottomInset,
                    ),
                    child: child,
                  ),
          ),
        ],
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
      message: context.l10n.close,
      child: Material(
        color: palette.btnBg,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: TermxSizes.compactBtn,
            height: TermxSizes.compactBtn,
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

/// Sculpted rounded group container with inset hairline dividers.
class TermxSettingsGroup extends StatelessWidget {
  const TermxSettingsGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return TermxCard(
      color: palette.sheetGroup,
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
                child: Divider(height: 1, thickness: 1, color: palette.hairline),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Standard 44px+ settings / action list row.
class TermxSettingsRow extends StatelessWidget {
  const TermxSettingsRow({
    super.key,
    required this.label,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.destructive = false,
  });

  final String label;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final labelColor = destructive ? palette.danger : palette.ink;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: TermxSizes.row),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TermxSpacing.cardP,
          vertical: TermxSpacing.s3,
        ),
        child: Row(
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: TermxSpacing.s3),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TermxTypography.body(
                      labelColor,
                      weight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: TermxSpacing.s05),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TermxTypography.meta(palette.ink3),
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
    return InkWell(onTap: onTap, child: content);
  }
}

/// Pill segmented control with spring-gliding thumb and optional swatch dot.
class TermxPillSegmentedControl<T> extends StatelessWidget {
  const TermxPillSegmentedControl({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.width,
  });

  final T value;
  final List<(T value, String label, Color? dot)> options;
  final ValueChanged<T> onChanged;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final inner = Container(
      height: TermxSizes.ctrl,
      padding: const EdgeInsets.all(TermxSpacing.s05),
      decoration: BoxDecoration(
        color: palette.segBg,
        borderRadius: TermxRadius.brPill,
      ),
      child: Row(
        mainAxisSize: width == null ? MainAxisSize.min : MainAxisSize.max,
        children: [
          for (final opt in options)
            Expanded(
              flex: width == null ? 0 : 1,
              child: _SegmentItem(
                selected: opt.$1 == value,
                label: opt.$2,
                dot: opt.$3,
                onTap: () => onChanged(opt.$1),
              ),
            ),
        ],
      ),
    );
    if (width == null) return inner;
    return SizedBox(width: width, child: inner);
  }
}

class _SegmentItem extends StatelessWidget {
  const _SegmentItem({
    required this.selected,
    required this.label,
    required this.dot,
    required this.onTap,
  });

  final bool selected;
  final String label;
  final Color? dot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: TermxMotion.fast,
        curve: TermxMotion.ease,
        padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s15),
        decoration: BoxDecoration(
          color: selected ? palette.segThumb : Colors.transparent,
          borderRadius: TermxRadius.brPill,
          boxShadow: selected ? palette.segShadow : null,
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (dot != null) ...[
              Container(
                width: TermxSizes.dot,
                height: TermxSizes.dot,
                decoration: BoxDecoration(
                  color: dot,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: TermxSpacing.s1),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TermxTypography.meta(
                  selected ? palette.ink : palette.ink2,
                  weight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sculpted 46×28 spring switch matching TermX accent gradient.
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
    final enabled = onChanged != null;
    return Semantics(
      toggled: value,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged!(!value) : null,
        child: AnimatedOpacity(
          duration: TermxMotion.fast,
          opacity: enabled ? 1.0 : TermxOpacity.disabled,
          child: AnimatedContainer(
            duration: TermxMotion.med,
            curve: TermxMotion.spring,
            width: TermxSizes.switchW,
            height: TermxSizes.switchH,
            padding: const EdgeInsets.all(TermxSpacing.s05 + 1),
            decoration: BoxDecoration(
              borderRadius: TermxRadius.brPill,
              color: value ? null : palette.toggleOff,
              gradient: value ? palette.accentGradient : null,
            ),
            child: AnimatedAlign(
              duration: TermxMotion.med,
              curve: TermxMotion.spring,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: TermxSizes.switchThumb,
                height: TermxSizes.switchThumb,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.switchThumb,
                  boxShadow: palette.switchThumbShadow,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared session pill chip used on Home host rows & Terminal Switcher sheet.
class TermxSessionChip extends StatelessWidget {
  const TermxSessionChip({
    super.key,
    required this.label,
    required this.isConnected,
    required this.onTap,
    this.isActive = false,
    this.onClose,
  });

  final String label;
  final bool isConnected;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final fg = isActive
        ? palette.btnPrimaryInk
        : (isConnected ? palette.ink : palette.ink2);
    final dotColor = isActive
        ? palette.btnPrimaryInk
        : (isConnected ? palette.live : palette.warn);

    return Container(
      height: TermxSizes.chip,
      decoration: BoxDecoration(
        color: isActive ? null : palette.chipBg,
        gradient: isActive ? palette.accentGradient : null,
        borderRadius: TermxRadius.brPill,
        boxShadow: isActive ? palette.accentGlowSm : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: TermxRadius.brPill,
        clipBehavior: Clip.antiAlias,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: onTap,
              child: Padding(
                padding: EdgeInsets.only(
                  left: TermxSpacing.s25,
                  right: onClose != null ? TermxSpacing.s15 : TermxSpacing.s25,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isConnected || isActive) ...[
                      Container(
                        width: TermxSizes.dotSm,
                        height: TermxSizes.dotSm,
                        decoration: BoxDecoration(
                          color: dotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: TermxSpacing.s15),
                    ],
                    Text(
                      label,
                      style: TermxTypography.mono(
                        fontSize: TermxTypography.codeSize,
                        fontWeight: (isConnected || isActive)
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: fg,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (onClose != null)
              InkWell(
                onTap: onClose,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    TermxSpacing.s05,
                    TermxSpacing.s1,
                    TermxSpacing.s2,
                    TermxSpacing.s1,
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    size: TermxSizes.iconXs,
                    color: isActive
                        ? palette.btnPrimaryInk.withValues(
                            alpha: TermxOpacity.dim,
                          )
                        : palette.ink3,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Shared PEM/OpenSSH private key editor + clipboard paste + live validation.
class TermxPemKeyField extends StatelessWidget {
  const TermxPemKeyField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.enabled = true,
    this.statusMessage,
    this.isValid = false,
  });

  static const int maxKeyLength = 64 * 1024;

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final String? statusMessage;
  final bool isValid;

  static ({String? pem, bool encrypted, bool tooLong}) inspect(String raw) {
    if (raw.length > maxKeyLength) {
      return (pem: null, encrypted: false, tooLong: true);
    }
    final pem = raw.trim().replaceAll('\r\n', '\n');
    if (pem.isEmpty) return (pem: null, encrypted: false, tooLong: false);
    try {
      final encrypted = SSHKeyPair.isEncryptedPem(pem);
      return (pem: pem, encrypted: encrypted, tooLong: false);
    } catch (_) {
      return (pem: null, encrypted: false, tooLong: false);
    }
  }

  Future<void> _paste(BuildContext context) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) {
      if (context.mounted) showTermxToast(context, context.l10n.clipboardEmpty);
      return;
    }
    controller.text = text.trim();
    onChanged(controller.text);
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              l10n.privateKeyLabel,
              style: TermxTypography.sub(palette.ink2, weight: FontWeight.w600),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: enabled ? () => _paste(context) : null,
              icon: const Icon(
                Icons.content_paste_rounded,
                size: TermxSizes.iconSm,
              ),
              label: Text(l10n.paste),
            ),
          ],
        ),
        TextField(
          controller: controller,
          enabled: enabled,
          minLines: 4,
          maxLines: 6,
          style: TermxTypography.mono(color: palette.ink),
          keyboardType: TextInputType.multiline,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          decoration: const InputDecoration(
            hintText: '-----BEGIN OPENSSH PRIVATE KEY-----',
            alignLabelWithHint: true,
          ),
          onChanged: onChanged,
        ),
        if (statusMessage != null) ...[
          const SizedBox(height: TermxSpacing.s2),
          Row(
            children: [
              Icon(
                isValid
                    ? Icons.check_circle_rounded
                    : Icons.info_outline_rounded,
                size: TermxSizes.iconXs,
                color: isValid ? palette.okInk : palette.warn,
              ),
              const SizedBox(width: TermxSpacing.s15),
              Expanded(
                child: Text(
                  statusMessage!,
                  style: TermxTypography.caption(
                    isValid ? palette.okInk : palette.ink2,
                    weight: isValid ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

enum _PillButtonVariant { primary, secondary, danger }

class _TermxPillButton extends StatelessWidget {
  const _TermxPillButton({
    required this.variant,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = TermxSizes.cta,
  });

  final _PillButtonVariant variant;
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double height;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final enabled = onPressed != null;
    final isPrimary = variant == _PillButtonVariant.primary;
    final fg = switch (variant) {
      _PillButtonVariant.primary => palette.btnPrimaryInk,
      _PillButtonVariant.secondary => palette.ink,
      _PillButtonVariant.danger => palette.danger,
    };
    final bg = switch (variant) {
      _PillButtonVariant.primary => null,
      _PillButtonVariant.secondary => palette.sheetGroup,
      _PillButtonVariant.danger => palette.dangerSoft,
    };
    return Opacity(
      opacity: enabled ? 1.0 : TermxOpacity.disabled,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: TermxRadius.brPill,
          color: bg,
          gradient: isPrimary ? palette.accentGradient : null,
          border: variant == _PillButtonVariant.secondary
              ? palette.hairlineBorder
              : null,
          boxShadow: isPrimary && enabled ? palette.accentShadow : null,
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
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: TermxSizes.iconMd, color: fg),
                    const SizedBox(width: TermxSpacing.s2),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TermxTypography.body(fg, weight: FontWeight.w600),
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

class TermxPrimaryButton extends StatelessWidget {
  const TermxPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = TermxSizes.cta,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double height;

  @override
  Widget build(BuildContext context) => _TermxPillButton(
    variant: _PillButtonVariant.primary,
    label: label,
    icon: icon,
    onPressed: onPressed,
    height: height,
  );
}

class TermxSecondaryButton extends StatelessWidget {
  const TermxSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = TermxSizes.cta,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double height;

  @override
  Widget build(BuildContext context) => _TermxPillButton(
    variant: _PillButtonVariant.secondary,
    label: label,
    icon: icon,
    onPressed: onPressed,
    height: height,
  );
}

class TermxDangerSoftButton extends StatelessWidget {
  const TermxDangerSoftButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = TermxSizes.cta,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double height;

  @override
  Widget build(BuildContext context) => _TermxPillButton(
    variant: _PillButtonVariant.danger,
    label: label,
    icon: icon,
    onPressed: onPressed,
    height: height,
  );
}
