import 'dart:async';
import 'dart:ui';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/termx_l10n.dart';
import '../theme/termx_theme.dart';

OverlayEntry? _activeToastEntry;

void _removeActiveToast() {
  final entry = _activeToastEntry;
  _activeToastEntry = null;
  entry?.remove();
}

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
                  child: destructive
                      ? TermxDangerSolidButton(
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

/// Consistent floating pill toast rendered on the root Overlay so it stays
/// visible even above open modal bottom sheets.
void showTermxToast(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay != null) {
    final palette = TermxPalette.of(context);
    _removeActiveToast();
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (overlayContext) => _TermxToastBanner(
        message: message,
        palette: palette,
        actionLabel: actionLabel,
        onAction: onAction,
        onDismiss: () {
          if (identical(_activeToastEntry, entry)) {
            _removeActiveToast();
          } else {
            entry.remove();
          }
        },
      ),
    );
    _activeToastEntry = entry;
    overlay.insert(entry);
    return;
  }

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

class _TermxToastBanner extends StatefulWidget {
  const _TermxToastBanner({
    required this.message,
    required this.palette,
    required this.onDismiss,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final TermxPalette palette;
  final VoidCallback onDismiss;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  State<_TermxToastBanner> createState() => _TermxToastBannerState();
}

class _TermxToastBannerState extends State<_TermxToastBanner> {
  Timer? _timer;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _visible = true);
    });
    _timer = Timer(TermxMotion.toast, () {
      if (mounted) widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final bottomOffset =
        mq.viewInsets.bottom + mq.padding.bottom + TermxSpacing.s4;
    final palette = widget.palette;
    return Positioned(
      left: TermxSpacing.pagePx,
      right: TermxSpacing.pagePx,
      bottom: bottomOffset,
      child: IgnorePointer(
        ignoring: widget.actionLabel == null || widget.onAction == null,
        child: Center(
          child: AnimatedOpacity(
            duration: TermxMotion.fast,
            opacity: _visible ? 1 : 0,
            child: Material(
              color: palette.ink,
              borderRadius: TermxRadius.brPill,
              elevation: 0,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 420),
                padding: const EdgeInsets.symmetric(
                  horizontal: TermxSpacing.s4,
                  vertical: TermxSpacing.s25,
                ),
                decoration: BoxDecoration(
                  color: palette.ink,
                  borderRadius: TermxRadius.brPill,
                  boxShadow: palette.floatShadow,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        widget.message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.sub(
                          palette.bg,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (widget.actionLabel != null &&
                        widget.onAction != null) ...[
                      const SizedBox(width: TermxSpacing.s3),
                      InkWell(
                        onTap: () {
                          widget.onDismiss();
                          widget.onAction!();
                        },
                        borderRadius: TermxRadius.brPill,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: TermxSpacing.s15,
                            vertical: TermxSpacing.s05,
                          ),
                          child: Text(
                            widget.actionLabel!,
                            style: TermxTypography.sub(
                              palette.toastAct,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Soft radial top glow canvas behind Home and SFTP screens.
class TermxCanvasBackground extends StatelessWidget {
  const TermxCanvasBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return ColoredBox(
      color: palette.bg,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -1.15),
            radius: 1.05,
            colors: [palette.bgGlow, palette.bg.withValues(alpha: 0)],
            stops: const [0.0, 0.72],
          ),
        ),
        child: child,
      ),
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
      decoration: BoxDecoration(
        color: color ?? palette.card,
        borderRadius: radius,
        border: palette.cardBorder,
        boxShadow: palette.cardShadow,
      ),
      clipBehavior: clipBehavior,
      child: Material(
        type: MaterialType.transparency,
        child: padding != null
            ? Padding(padding: padding!, child: child)
            : child,
      ),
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
      4,
      4,
      508,
      508,
      const Radius.circular(124),
    );
    final outerBg = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: const Alignment(0.75, 1.0),
        colors: [palette.lgPlate1, palette.lgBg1, palette.lgBg2],
        stops: const [0.0, 0.52, 1.0],
      ).createShader(const Rect.fromLTWH(4, 4, 504, 504));
    canvas.drawRRect(outerRect, outerBg);
    canvas.drawRRect(
      outerRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = palette.lgRim,
    );

    canvas.translate(256, 256);
    canvas.scale(1.08, 1.08);
    canvas.translate(-256, -256);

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
    final enabled = onTap != null;
    final button = Opacity(
      opacity: enabled ? 1.0 : TermxOpacity.disabled,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: primary ? null : palette.card,
          gradient: primary ? palette.accentGradient : null,
          border: primary ? null : palette.cardBorder,
          boxShadow: primary && enabled
              ? palette.accentShadow
              : palette.cardShadow,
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
    this.color,
  });

  final TermxDotTone tone;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final dotColor =
        color ??
        switch (tone) {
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
        color: dotColor,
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
    this.titleLeading,
    this.subtitle,
    this.trailing,
    this.onClose,
    this.closeEnabled = true,
    this.maxHeightFactor = 0.88,
    this.scrollable = true,
  });

  final String title;
  final Widget? titleLeading;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onClose;
  final bool closeEnabled;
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
              TermxSpacing.pagePx,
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
                _SheetCloseButton(
                  onTap: closeEnabled
                      ? (onClose ?? () => Navigator.of(context).pop())
                      : null,
                ),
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

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Tooltip(
      message: context.l10n.close,
      child: Opacity(
        opacity: onTap != null ? 1.0 : TermxOpacity.disabled,
        child: Material(
          color: palette.btnBg,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: TermxSizes.touchMin,
              height: TermxSizes.touchMin,
              child: Icon(
                Icons.close_rounded,
                size: TermxSizes.iconMd,
                color: palette.ink2,
              ),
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

/// Standard 48px+ settings / action list row matching `.sitem`.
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
      constraints: const BoxConstraints(minHeight: TermxSizes.cta),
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
    return InkWell(onTap: onTap, child: content);
  }
}

/// Borderless label-left + right-aligned input row inside [TermxSettingsGroup] (`.sitem` + `.sinput`).
class TermxInlineInputRow extends StatelessWidget {
  const TermxInlineInputRow({
    super.key,
    required this.label,
    required this.controller,
    this.hintText,
    this.errorText,
    this.mono = false,
    this.obscureText = false,
    this.autofocus = false,
    this.enabled = true,
    this.labelMinWidth,
    this.keyboardType,
    this.textInputAction,
    this.trailing,
    this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final String? hintText;
  final String? errorText;
  final bool mono;
  final bool obscureText;
  final bool autofocus;
  final bool enabled;
  final double? labelMinWidth;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Widget? trailing;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final hasError = errorText != null && errorText!.isNotEmpty;
    final textColor = hasError ? palette.danger : palette.ink;
    final inputStyle = mono
        ? TermxTypography.mono(
            fontSize: TermxTypography.subSize,
            color: textColor,
          )
        : TermxTypography.body(textColor, weight: FontWeight.w400);
    final hintStyle = mono
        ? TermxTypography.mono(
            fontSize: TermxTypography.subSize,
            color: palette.placeholder,
          )
        : TermxTypography.sub(palette.placeholder);
    final idleBorder = OutlineInputBorder(
      borderRadius: TermxRadius.brSm,
      borderSide: BorderSide(
        color: hasError ? palette.danger : palette.hairline,
        width: hasError ? 1.5 : 1,
      ),
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: TermxRadius.brSm,
      borderSide: BorderSide(
        color: hasError ? palette.danger : palette.accent,
        width: 1.5,
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: TermxSizes.cta),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: TermxSpacing.cardP,
              vertical: TermxSpacing.s2,
            ),
            child: Row(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: labelMinWidth ?? 0,
                    maxWidth: 132,
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TermxTypography.body(
                      palette.ink,
                      weight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: TermxSpacing.s3),
                Expanded(
                  child: TextField(
                    controller: controller,
                    enabled: enabled,
                    autofocus: autofocus,
                    obscureText: obscureText,
                    autocorrect: false,
                    enableSuggestions: !obscureText && !mono,
                    enableIMEPersonalizedLearning: !obscureText,
                    keyboardType: keyboardType,
                    textInputAction: textInputAction,
                    style: inputStyle,
                    cursorColor: palette.accent,
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: palette.sheetInput,
                      hintText: hintText,
                      hintStyle: hintStyle,
                      suffixIcon: trailing == null
                          ? null
                          : Padding(
                              padding: const EdgeInsets.only(
                                right: TermxSpacing.s1,
                              ),
                              child: trailing,
                            ),
                      suffixIconConstraints: const BoxConstraints(
                        minWidth: TermxSizes.touchMin,
                        minHeight: TermxSizes.touchMin,
                      ),
                      border: idleBorder,
                      enabledBorder: idleBorder,
                      focusedBorder: focusedBorder,
                      disabledBorder: idleBorder,
                      errorBorder: idleBorder,
                      focusedErrorBorder: focusedBorder,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: TermxSpacing.s3,
                        vertical: TermxSpacing.s2,
                      ),
                    ),
                    onChanged: onChanged,
                    onSubmitted: onSubmitted,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              TermxSpacing.cardP,
              0,
              TermxSpacing.cardP,
              TermxSpacing.s3,
            ),
            child: Text(
              errorText!,
              style: TermxTypography.sub(palette.danger),
            ),
          ),
      ],
    );
  }
}

/// Sculpted pill-shaped standalone input matching `.solo-input`.
class TermxSoloInput extends StatelessWidget {
  const TermxSoloInput({
    super.key,
    required this.controller,
    this.hintText,
    this.errorText,
    this.mono = true,
    this.autofocus = false,
    this.enabled = true,
    this.textInputAction = TextInputAction.done,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String? hintText;
  final String? errorText;
  final bool mono;
  final bool autofocus;
  final bool enabled;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final hasError = errorText != null && errorText!.isNotEmpty;
    final idleBorder = OutlineInputBorder(
      borderRadius: TermxRadius.brPill,
      borderSide: BorderSide(
        color: hasError ? palette.danger : palette.hairline,
        width: hasError ? 1.5 : 1,
      ),
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: TermxRadius.brPill,
      borderSide: BorderSide(
        color: hasError ? palette.danger : palette.accent,
        width: 1.5,
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          enabled: enabled,
          autofocus: autofocus,
          autocorrect: false,
          textInputAction: textInputAction,
          style: mono
              ? TermxTypography.mono(
                  fontSize: TermxTypography.bodySize,
                  color: palette.ink,
                )
              : TermxTypography.body(palette.ink, weight: FontWeight.w400),
          cursorColor: palette.accent,
          decoration: InputDecoration(
            filled: true,
            fillColor: palette.sheetInput,
            hintText: hintText,
            hintStyle: TermxTypography.body(
              palette.placeholder,
              weight: FontWeight.w400,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: TermxSpacing.s45,
              vertical: TermxSpacing.s3,
            ),
            border: idleBorder,
            enabledBorder: idleBorder,
            focusedBorder: focusedBorder,
            disabledBorder: idleBorder,
          ),
          onChanged: onChanged,
          onSubmitted: onSubmitted,
        ),
        if (hasError) ...[
          const SizedBox(height: TermxSpacing.s15),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s2),
            child: Text(
              errorText!,
              style: TermxTypography.sub(palette.danger),
            ),
          ),
        ],
      ],
    );
  }
}

/// Pill segmented control with gliding thumb matching `.seg-ctrl`.
class TermxPillSegmentedControl<T> extends StatelessWidget {
  const TermxPillSegmentedControl({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.width,
  });

  final T value;
  final List<(T value, String label)> options;
  final ValueChanged<T> onChanged;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final inner = Container(
      height: TermxSizes.segH,
      padding: const EdgeInsets.all(TermxSpacing.s075),
      decoration: BoxDecoration(
        color: palette.segBg,
        borderRadius: TermxRadius.brPill,
      ),
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: TermxSpacing.s05),
            Expanded(
              child: _SegmentItem(
                selected: options[i].$1 == value,
                label: options[i].$2,
                onTap: () => onChanged(options[i].$1),
              ),
            ),
          ],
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
    required this.onTap,
  });

  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: TermxMotion.fast,
          curve: TermxMotion.ease,
          padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s1),
          decoration: BoxDecoration(
            color: selected ? palette.segThumb : Colors.transparent,
            borderRadius: TermxRadius.brPill,
            boxShadow: selected ? palette.segShadow : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TermxTypography.sub(
              selected ? palette.ink : palette.ink2,
              weight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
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
            padding: const EdgeInsets.all(TermxSpacing.s075),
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
    this.isConnecting = false,
    this.isActive = false,
    this.onClose,
  });

  final String label;
  final bool isConnected;
  final bool isConnecting;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final fg = isActive
        ? palette.btnPrimaryInk
        : (isConnected ? palette.ink : palette.ink2);
    final dotColor = isActive
        ? (isConnected
              ? palette.btnPrimaryInk
              : (isConnecting ? palette.warn : palette.danger))
        : (isConnected
              ? palette.live
              : (isConnecting ? palette.warn : palette.ink3));

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 168),
      child: Container(
        height: TermxSizes.ctrl,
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
              Flexible(
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: TermxSpacing.s25,
                      right: onClose != null
                          ? TermxSpacing.s15
                          : TermxSpacing.s25,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: TermxSizes.dotSm,
                          height: TermxSizes.dotSm,
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: TermxSpacing.s15),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TermxTypography.mono(
                              fontSize: TermxTypography.codeSize,
                              fontWeight: (isConnected || isActive)
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: fg,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (onClose != null)
                Tooltip(
                  message: l10n.closeTab,
                  child: InkWell(
                    onTap: onClose,
                    child: SizedBox(
                      width: TermxSizes.ctrl,
                      height: TermxSizes.ctrl,
                      child: Icon(
                        Icons.close_rounded,
                        size: TermxSizes.iconXs,
                        color: isActive ? palette.btnPrimaryInk : palette.ink2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared PEM/OpenSSH private key editor inside [TermxSettingsGroup] (`.sitem` + `.smini` + `.sarea`).
class TermxPemKeyField extends StatelessWidget {
  const TermxPemKeyField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.enabled = true,
    this.statusMessage,
    this.errorMessage,
    this.isValid = false,
    this.showHeader = true,
  });

  static const int maxKeyLength = 64 * 1024;

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final String? statusMessage;
  final String? errorMessage;
  final bool isValid;
  final bool showHeader;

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
    final areaBorder = OutlineInputBorder(
      borderRadius: TermxRadius.brMd,
      borderSide: BorderSide(color: palette.hairline),
    );
    final areaFocusBorder = OutlineInputBorder(
      borderRadius: TermxRadius.brMd,
      borderSide: BorderSide(color: palette.accent, width: 1.5),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showHeader)
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: TermxSizes.cta),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: TermxSpacing.cardP,
                vertical: TermxSpacing.s2,
              ),
              child: Row(
                children: [
                  Text(
                    l10n.privateKeyLabel,
                    style: TermxTypography.body(
                      palette.ink,
                      weight: FontWeight.w500,
                    ),
                  ),
                  const Spacer(),
                  Opacity(
                    opacity: enabled ? 1.0 : TermxOpacity.disabled,
                    child: Material(
                      color: palette.accentSoft,
                      borderRadius: TermxRadius.brPill,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: enabled ? () => _paste(context) : null,
                        child: Container(
                          height: TermxSizes.ctrl,
                          padding: const EdgeInsets.symmetric(
                            horizontal: TermxSpacing.s3,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            l10n.paste,
                            style: TermxTypography.sub(
                              palette.accent,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          const SizedBox(height: TermxSpacing.s3),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            TermxSpacing.cardP,
            0,
            TermxSpacing.cardP,
            TermxSpacing.s3,
          ),
          child: TextField(
            controller: controller,
            enabled: enabled,
            minLines: 3,
            maxLines: 5,
            style: TermxTypography.mono(
              height: TermxTypography.lhBody,
              color: palette.ink,
            ),
            keyboardType: TextInputType.multiline,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            decoration: InputDecoration(
              filled: true,
              fillColor: palette.sheetInput,
              hintText: l10n.privateKeyHint,
              hintStyle: TermxTypography.sub(palette.placeholder),
              contentPadding: const EdgeInsets.all(TermxSpacing.s3),
              border: areaBorder,
              enabledBorder: areaBorder,
              focusedBorder: areaFocusBorder,
              disabledBorder: areaBorder,
            ),
            onChanged: onChanged,
          ),
        ),
        if (errorMessage != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              TermxSpacing.cardP,
              0,
              TermxSpacing.cardP,
              TermxSpacing.s3,
            ),
            child: Text(
              errorMessage!,
              style: TermxTypography.sub(palette.danger),
            ),
          )
        else if (statusMessage != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              TermxSpacing.cardP,
              0,
              TermxSpacing.cardP,
              TermxSpacing.s3,
            ),
            child: Text(
              statusMessage!,
              style: TermxTypography.sub(
                isValid ? palette.okInk : palette.danger,
                weight: isValid ? FontWeight.w500 : FontWeight.w400,
              ),
            ),
          ),
      ],
    );
  }
}

enum _PillButtonVariant { primary, secondary, dangerSoft, dangerSolid }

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
    final isSecondary = variant == _PillButtonVariant.secondary;
    final fg = switch (variant) {
      _PillButtonVariant.primary => palette.btnPrimaryInk,
      _PillButtonVariant.secondary => palette.ink,
      _PillButtonVariant.dangerSoft => palette.danger,
      _PillButtonVariant.dangerSolid => palette.onDanger,
    };
    final bg = switch (variant) {
      _PillButtonVariant.primary => null,
      _PillButtonVariant.secondary => palette.sheetGroup,
      _PillButtonVariant.dangerSoft => palette.dangerSoft,
      _PillButtonVariant.dangerSolid => palette.danger,
    };
    return Opacity(
      opacity: enabled ? 1.0 : TermxOpacity.disabled,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: TermxRadius.brPill,
          color: bg,
          gradient: isPrimary ? palette.accentGradient : null,
          border: isSecondary ? palette.cardBorder : null,
          boxShadow: isPrimary && enabled
              ? palette.accentShadow
              : (isSecondary ? palette.cardShadow : null),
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
    variant: _PillButtonVariant.dangerSoft,
    label: label,
    icon: icon,
    onPressed: onPressed,
    height: height,
  );
}

class TermxDangerSolidButton extends StatelessWidget {
  const TermxDangerSolidButton({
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
    variant: _PillButtonVariant.dangerSolid,
    label: label,
    icon: icon,
    onPressed: onPressed,
    height: height,
  );
}

/// Compact sculpted quick-action tile used in 3-column sheet action grids.
class TermxQuickActionTile extends StatelessWidget {
  const TermxQuickActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconBg,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? iconBg;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final bg = iconBg ?? palette.accentSoft;
    final fg = iconColor ?? palette.accent;

    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1.0 : TermxOpacity.disabled,
      child: Container(
        decoration: BoxDecoration(
          color: palette.sheetGroup,
          borderRadius: TermxRadius.brLg,
          border: palette.cardBorder,
          boxShadow: palette.cardShadow,
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: TermxSpacing.s2,
                vertical: TermxSpacing.s3,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: TermxSizes.ctrl,
                    height: TermxSizes.ctrl,
                    decoration: BoxDecoration(
                      color: bg,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(icon, size: TermxSizes.iconMd, color: fg),
                  ),
                  const SizedBox(height: TermxSpacing.s2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TermxTypography.caption(
                      palette.ink,
                      weight: FontWeight.w600,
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
