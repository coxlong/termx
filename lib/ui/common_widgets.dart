import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/termx_l10n.dart';
import '../sftp/sftp_service.dart';
import '../theme/termx_theme.dart';
import 'line_icon.dart';

/// Root scope propagating the user's global haptic-feedback preference.
class TermxHapticsScope extends InheritedWidget {
  const TermxHapticsScope({
    super.key,
    required this.enabled,
    required super.child,
  });

  final bool enabled;

  static bool isEnabled(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TermxHapticsScope>()?.enabled ??
      true;

  @override
  bool updateShouldNotify(covariant TermxHapticsScope oldWidget) =>
      oldWidget.enabled != enabled;
}

/// Scope that adapts modal bottom sheets opened from a terminal workspace
/// to match the terminal palette's brightness (eliminating nighttime white-sheet
/// flash when using a dark terminal inside a light app theme).
class TermxSheetBrightnessScope extends InheritedWidget {
  const TermxSheetBrightnessScope({
    super.key,
    required this.brightness,
    required this.colorway,
    required super.child,
  });

  final Brightness? brightness;
  final TermxColorway colorway;

  static TermxSheetBrightnessScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TermxSheetBrightnessScope>();

  @override
  bool updateShouldNotify(covariant TermxSheetBrightnessScope oldWidget) =>
      oldWidget.brightness != brightness || oldWidget.colorway != colorway;
}

/// Semantic haptic feedback helpers that automatically respect [TermxHapticsScope].
abstract final class TermxFeedback {
  static void selection(BuildContext context) {
    if (TermxHapticsScope.isEnabled(context)) {
      HapticFeedback.selectionClick();
    }
  }

  static void tap(BuildContext context) {
    if (TermxHapticsScope.isEnabled(context)) {
      HapticFeedback.lightImpact();
    }
  }

  static void confirm(BuildContext context) {
    if (TermxHapticsScope.isEnabled(context)) {
      HapticFeedback.mediumImpact();
    }
  }

  static void destructive(BuildContext context) {
    if (TermxHapticsScope.isEnabled(context)) {
      HapticFeedback.heavyImpact();
    }
  }
}

/// Non-intrusive spring press micro-interaction wrapper.
/// Uses [Listener] so it never competes with [InkWell], drag, or scroll gestures.
class TermxPressable extends StatefulWidget {
  const TermxPressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.97,
  });

  final Widget child;
  final bool enabled;
  final double pressedScale;

  @override
  State<TermxPressable> createState() => _TermxPressableState();
}

class _TermxPressableState extends State<TermxPressable> {
  bool _pressed = false;
  int? _pointerId;
  Offset? _downPos;

  void _setPressed(bool value) {
    if (_pressed == value || !mounted) return;
    setState(() => _pressed = value);
  }

  void _release([int? pointer]) {
    if (pointer != null && _pointerId != null && _pointerId != pointer) return;
    _pointerId = null;
    _downPos = null;
    _setPressed(false);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final active = _pressed && widget.enabled && !reduceMotion;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: widget.enabled
          ? (e) {
              _pointerId = e.pointer;
              _downPos = e.position;
              _setPressed(true);
            }
          : null,
      onPointerMove: (e) {
        if (!_pressed || _pointerId != e.pointer || _downPos == null) return;
        if ((e.position - _downPos!).distance > kTouchSlop) {
          _release(e.pointer);
        }
      },
      onPointerUp: (e) => _release(e.pointer),
      onPointerCancel: (e) => _release(e.pointer),
      child: AnimatedScale(
        scale: active ? widget.pressedScale : 1.0,
        duration: active
            ? TermxMotion.of(context, TermxMotion.press)
            : TermxMotion.of(context, TermxMotion.med),
        curve: active ? Curves.easeOutCubic : TermxMotion.spring,
        child: widget.child,
      ),
    );
  }
}

/// Damped horizontal shake micro-animation for form validation errors.
class TermxShake extends StatefulWidget {
  const TermxShake({
    super.key,
    required this.trigger,
    required this.child,
    this.amplitude = 7.0,
  });

  final int trigger;
  final Widget child;
  final double amplitude;

  @override
  State<TermxShake> createState() => _TermxShakeState();
}

class _TermxShakeState extends State<TermxShake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: TermxMotion.shake,
  );

  @override
  void didUpdateWidget(covariant TermxShake oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != oldWidget.trigger && widget.trigger > 0) {
      if (!MediaQuery.disableAnimationsOf(context)) {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        final dx = t == 0 || t == 1
            ? 0.0
            : math.sin(t * math.pi * 3) * (1.0 - t) * widget.amplitude;
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}

/// Smooth height + fade reveal for conditional form rows inside [TermxSettingsGroup].
class TermxAnimatedReveal extends StatelessWidget {
  const TermxAnimatedReveal({
    super.key,
    required this.visible,
    required this.child,
    this.showTopDivider = false,
  });

  final bool visible;
  final Widget child;
  final bool showTopDivider;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return ClipRect(
      child: AnimatedSize(
        duration: TermxMotion.of(context, TermxMotion.med),
        curve: TermxMotion.ease,
        alignment: Alignment.topCenter,
        child: visible
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showTopDivider)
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
                  child,
                ],
              )
            : const SizedBox(width: double.infinity, height: 0),
      ),
    );
  }
}

OverlayEntry? _activeToastEntry;

void _removeActiveToast() {
  final entry = _activeToastEntry;
  _activeToastEntry = null;
  entry?.remove();
}

/// Action panels open near their trigger. Forms use a scrollable bottom sheet.
Future<T?> showTermxSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isDismissible = true,
  bool enableDrag = true,
  bool floating = false,
  bool compact = false,
  Rect? anchor,
  Brightness? brightnessOverride,
}) {
  final scope = TermxSheetBrightnessScope.maybeOf(context);
  final resolvedBrightness = brightnessOverride ?? scope?.brightness;
  final currentPalette = TermxPalette.of(context);
  final resolvedColorway = scope?.colorway ?? currentPalette.colorway;
  final effectivePalette = resolvedBrightness != null
      ? TermxPalette.resolve(resolvedBrightness, resolvedColorway)
      : currentPalette;
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  final themeOverride = resolvedBrightness != null
      ? (resolvedBrightness == Brightness.dark
            ? TermxTheme.dark(resolvedColorway)
            : TermxTheme.light(resolvedColorway))
      : null;

  Widget content() {
    final body = Builder(builder: builder);
    if (themeOverride == null || resolvedBrightness == null) return body;
    return TermxSheetBrightnessScope(
      brightness: resolvedBrightness,
      colorway: resolvedColorway,
      child: Theme(data: themeOverride, child: body),
    );
  }

  if (floating) {
    final topInset = MediaQuery.paddingOf(context).top;
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: isDismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: effectivePalette.scrim,
      transitionDuration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 165),
      transitionBuilder: (_, animation, _, child) {
        final curve = animation.drive(CurveTween(curve: Curves.easeOutCubic));
        return FadeTransition(
          opacity: curve,
          child: ScaleTransition(
            alignment: compact ? Alignment.topRight : Alignment.topCenter,
            scale: Tween(begin: .975, end: 1.0).animate(curve),
            child: child,
          ),
        );
      },
      pageBuilder: (ctx, _, _) => SafeArea(
        minimum: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: LayoutBuilder(
            builder: (ctx, bounds) {
              final h = bounds.maxHeight;
              final bar = h < 390 ? 5.0 : 50.0;
              final top = anchor == null ? bar : anchor.bottom - topInset;
              final above = anchor != null && h - top < math.min(390, h / 2);
              final gap = above ? h - top + anchor.height : top;
              final edge = (gap.clamp(
                0.0,
                math.max(0, h - math.min(390.0, h * .60)),
              )).toDouble();
              return Padding(
                padding: EdgeInsets.only(
                  top: above ? 0 : edge,
                  bottom: above ? edge : 0,
                ),
                child: Align(
                  alignment: Alignment(
                    compact && bounds.maxWidth < 640 ? 1 : 0,
                    above ? 1 : -1,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: compact ? 306 : 434),
                    child: _FloatingPanel(child: content()),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    constraints: const BoxConstraints(maxWidth: TermxSizes.sheetMaxW),
    backgroundColor: Colors.transparent,
    barrierColor: effectivePalette.scrim,
    sheetAnimationStyle: reduceMotion
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: TermxMotion.page,
            reverseDuration: TermxMotion.med,
            curve: TermxMotion.ease,
            reverseCurve: TermxMotion.ease,
          ),
    builder: (_) => content(),
  );
}

class _FloatingPanel extends InheritedWidget {
  const _FloatingPanel({required super.child});
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_FloatingPanel>() != null;
  @override
  bool updateShouldNotify(_FloatingPanel oldWidget) => false;
}

/// Consistent sculpted confirmation bottom sheet replacing raw AlertDialog.
Future<bool> showTermxConfirmSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  String? message,
  String? confirmLabel,
  bool destructive = false,
  IconData destructiveIcon = Icons.warning_amber_rounded,
  Brightness? brightnessOverride,
}) async {
  final l10n = context.l10n;
  final confirmed = await showTermxSheet<bool>(
    context,
    brightnessOverride: brightnessOverride,
    builder: (sheetCtx) {
      final palette = TermxPalette.of(sheetCtx);
      return TermxSheetFrame(
        title: title,
        titleLeading: destructive
            ? Icon(destructiveIcon, color: palette.danger, size: 22)
            : null,
        subtitle: subtitle,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (message != null && message.isNotEmpty) ...[
              Text(
                message,
                style: TermxTypography.sub(
                  palette.ink2,
                  height: TermxTypography.lhProse,
                ),
              ),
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
  Timer? _exitTimer;
  bool _visible = false;
  bool _dismissing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_dismissing) setState(() => _visible = true);
    });
    _timer = Timer(TermxMotion.toast, _startDismiss);
  }

  void _startDismiss({bool immediate = false}) {
    if (_dismissing) return;
    _dismissing = true;
    _timer?.cancel();
    final exitDuration = immediate || !mounted
        ? Duration.zero
        : TermxMotion.of(context, TermxMotion.fast);
    if (exitDuration == Duration.zero) {
      widget.onDismiss();
      return;
    }
    setState(() => _visible = false);
    _exitTimer = Timer(exitDuration, () {
      if (mounted) widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _exitTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final bottomOffset =
        mq.viewInsets.bottom + mq.padding.bottom + TermxSpacing.s4;
    final palette = widget.palette;
    final slideDur = TermxMotion.of(
      context,
      _dismissing ? TermxMotion.fast : TermxMotion.med,
    );
    final fadeDur = TermxMotion.of(context, TermxMotion.fast);
    final curve = _dismissing ? TermxMotion.ease : TermxMotion.spring;
    return Positioned(
      left: TermxSpacing.pagePx,
      right: TermxSpacing.pagePx,
      bottom: bottomOffset,
      child: IgnorePointer(
        ignoring:
            _dismissing ||
            widget.actionLabel == null ||
            widget.onAction == null,
        child: Center(
          child: AnimatedSlide(
            offset: _visible ? Offset.zero : const Offset(0, 0.35),
            duration: slideDur,
            curve: curve,
            child: AnimatedScale(
              scale: _visible ? 1.0 : 0.94,
              duration: slideDur,
              curve: curve,
              child: AnimatedOpacity(
                duration: fadeDur,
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
                              TermxFeedback.tap(context);
                              _startDismiss(immediate: true);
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
        ),
      ),
    );
  }
}

/// Shared surface for scrollable workspaces.
class TermxCanvasBackground extends StatelessWidget {
  const TermxCanvasBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: TermxPalette.of(context).bg, child: child);
}

/// Bordered content surface shared by sheets and workspaces.
class TermxCard extends StatelessWidget {
  const TermxCard({
    super.key,
    required this.child,
    this.padding,
    this.color,
    this.radius = TermxRadius.brLg,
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

/// Shared progress and recovery states for hosts and directory listings.
class TermxListState extends StatelessWidget {
  const TermxListState({
    super.key,
    required this.message,
    this.icon,
    this.action,
    this.onRetry,
  });

  final String message;
  final IconData? icon;
  final String? action;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Icon(icon, size: 32, color: p.ink3)
          else
            SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(
                strokeWidth: TermxSizes.spinnerStroke,
                backgroundColor: p.hairline,
                color: p.accent,
              ),
            ),
          const SizedBox(height: 12),
          Text(
            message,
            style: TermxTypography.body(p.ink2),
            textAlign: TextAlign.center,
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: 148,
              child: TermxPrimaryButton(
                height: 44,
                icon: Icons.refresh_rounded,
                label: action ?? context.l10n.retry,
                onPressed: onRetry,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A continuous list surface without building all rows up front.
class TermxListTileSurface extends StatelessWidget {
  const TermxListTileSurface({
    super.key,
    required this.first,
    required this.last,
    required this.indent,
    required this.child,
  });

  final bool first;
  final bool last;
  final double indent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    const radius = Radius.circular(TermxRadius.lg);
    return Material(
      color: p.card,
      borderRadius: BorderRadius.vertical(
        top: first ? radius : Radius.zero,
        bottom: last ? radius : Radius.zero,
      ),
      clipBehavior: first || last ? Clip.antiAlias : Clip.none,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!first) Divider(indent: indent, endIndent: 14, color: p.hairline),
          child,
        ],
      ),
    );
  }
}

/// Terminal prompt mark used in the app chrome.
class TermxLogoMark extends StatelessWidget {
  const TermxLogoMark({super.key, this.size = TermxSizes.logoHome});

  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return CustomPaint(
      size: Size.square(size),
      painter: _PromptMark(palette.brand),
    );
  }
}

class _PromptMark extends CustomPainter {
  const _PromptMark(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64, size.height / 64);
    final mark = Path()
      ..moveTo(2, 9)
      ..lineTo(20, 9)
      ..lineTo(41, 32)
      ..lineTo(20, 55)
      ..lineTo(2, 55)
      ..lineTo(23, 32)
      ..close()
      ..moveTo(46, 9)
      ..lineTo(64, 9)
      ..lineTo(49, 27)
      ..lineTo(45, 27)
      ..lineTo(37, 18)
      ..close()
      ..moveTo(41, 43)
      ..lineTo(62, 43)
      ..lineTo(62, 55)
      ..lineTo(31, 55)
      ..close();
    canvas.drawPath(mark, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PromptMark oldDelegate) => oldDelegate.color != color;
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
          color: palette.toggleOff,
          borderRadius: TermxRadius.brPill,
        ),
      ),
    );
  }
}

/// 38px circle icon button (card surface or primary accent gradient) with tactile press.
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
    final button = TermxPressable(
      enabled: enabled,
      pressedScale: 0.91,
      child: Opacity(
        opacity: enabled ? 1.0 : TermxOpacity.disabled,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: primary ? palette.btnPrimaryBg : palette.btnBg,
            border: primary ? null : palette.cardBorder,
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled
                  ? () {
                      TermxFeedback.tap(context);
                      onTap!();
                    }
                  : null,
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
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

enum TermxDotTone { live, warn, danger, idle }

/// Compact animated status indicator dot.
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
          TermxDotTone.warn => palette.warn,
          TermxDotTone.danger => palette.danger,
          TermxDotTone.idle => palette.ink3,
        };
    return AnimatedContainer(
      duration: TermxMotion.med,
      curve: TermxMotion.ease,
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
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
    this.footer,
  });

  final String title;
  final Widget? titleLeading;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onClose;
  final bool closeEnabled;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    if (_FloatingPanel.of(context)) {
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: palette.floatShadow,
        ),
        child: Material(
          color: palette.card,
          surfaceTintColor: Colors.transparent,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: palette.ink.withValues(alpha: .055),
              width: .75,
            ),
          ),
          child: LayoutBuilder(
            builder: (ctx, bounds) {
              final pin = bounds.maxHeight > 245;
              final heading = Padding(
                padding: const EdgeInsets.fromLTRB(18, 9, 5, 3),
                child: Row(
                  children: [
                    if (titleLeading != null) ...[
                      titleLeading!,
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TermxTypography.section(palette.ink)
                                .copyWith(fontSize: 17, letterSpacing: -.45),
                          ),
                          if (subtitle case final text? when text.isNotEmpty)
                            Text(
                              text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TermxTypography.mono(
                                color: palette.ink3,
                                fontSize: 11.5,
                              ),
                            ),
                        ],
                      ),
                    ),
                    ?trailing,
                    _SheetCloseButton(
                      onTap: closeEnabled
                          ? (onClose ?? () => Navigator.pop(context))
                          : null,
                    ),
                  ],
                ),
              );
              final bottom = footer == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                      child: footer,
                    );
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (pin) heading,
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!pin) heading,
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 9),
                            child: child,
                          ),
                          if (!pin && bottom != null) bottom,
                        ],
                      ),
                    ),
                  ),
                  if (pin && bottom != null) bottom,
                ],
              );
            },
          ),
        ),
      );
    }
    final mq = MediaQuery.of(context);
    final bottomInset = mq.viewInsets.bottom + mq.padding.bottom;
    final height = mq.size.height * (mq.viewInsets.bottom > 0 ? .96 : .88);
    // Keep actions above the keyboard. When space is tight in landscape,
    // let them scroll with the fields so the focused field stays reachable.
    final pinned = footer != null && height - bottomInset > 252;

    return Center(
      heightFactor: 1.0,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: TermxSizes.sheetMaxW,
          maxHeight: height,
        ),
        decoration: BoxDecoration(
          color: palette.sheetBg,
          borderRadius: TermxRadius.brSheetTop,
          border: Border(top: BorderSide(color: palette.hairline)),
          boxShadow: palette.floatShadow,
        ),
        child: Material(
          type: MaterialType.transparency,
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
                                  maxLines: 2,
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
                              style: TermxTypography.sub(
                                palette.ink3,
                                weight: FontWeight.w400,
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
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    TermxSpacing.pagePx,
                    0,
                    TermxSpacing.pagePx,
                    pinned ? 2 : TermxSpacing.s5 + bottomInset,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      child,
                      if (footer != null && !pinned)
                        Padding(
                          padding: const EdgeInsets.only(top: TermxSpacing.s4),
                          child: footer,
                        ),
                    ],
                  ),
                ),
              ),
              if (pinned)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    TermxSpacing.pagePx,
                    14,
                    TermxSpacing.pagePx,
                    TermxSpacing.s4 + bottomInset,
                  ),
                  child: footer,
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

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final enabled = onTap != null;
    return Tooltip(
      message: context.l10n.close,
      child: TermxPressable(
        enabled: enabled,
        pressedScale: 0.90,
        child: Opacity(
          opacity: enabled ? 1.0 : TermxOpacity.disabled,
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled
                  ? () {
                      TermxFeedback.tap(context);
                      onTap!();
                    }
                  : null,
              child: SizedBox(
                width: TermxSizes.touchMin,
                height: TermxSizes.touchMin,
                child: Center(
                  child: LineIcon(Glyph.close, size: 18, color: palette.ink2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Grouped surface container with inset hairline dividers.
class TermxSettingsGroup extends StatelessWidget {
  const TermxSettingsGroup({super.key, required this.children, this.header});

  final List<Widget> children;
  final String? header;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    if (_FloatingPanel.of(context) && header == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    final card = TermxCard(
      color: palette.sheetGroup,
      radius: TermxRadius.brLg,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0 && children[i] is! TermxAnimatedReveal)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: TermxSpacing.cardP,
                ),
                child: Divider(
                  height: 1,
                  thickness: .75,
                  color: palette.hairline,
                ),
              ),
            children[i],
          ],
        ],
      ),
    );
    if (header == null || header!.isEmpty) return card;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 3, bottom: TermxSpacing.s2),
          child: Text(
            header!,
            style: TermxTypography.sub(palette.ink2, weight: FontWeight.w600),
          ),
        ),
        card,
      ],
    );
  }
}

/// Standard 48px+ settings / action list row.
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
    final floating = _FloatingPanel.of(context);
    final labelColor = destructive ? palette.danger : palette.ink;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: TermxSizes.cta),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: floating ? 11 : TermxSpacing.cardP,
          vertical: floating ? 8 : TermxSpacing.s3,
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
                    style: TermxTypography.body(
                      labelColor,
                      weight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: TermxSpacing.s05),
                    Text(
                      subtitle!,
                      maxLines: floating ? 1 : null,
                      overflow: floating ? TextOverflow.ellipsis : null,
                      style: floating
                          ? TermxTypography.mono(
                              color: palette.ink3,
                              fontSize: 11.5,
                            )
                          : TermxTypography.sub(
                              palette.ink3,
                              weight: FontWeight.w400,
                            ),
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
      onTap: () {
        TermxFeedback.tap(context);
        onTap!();
      },
      child: content,
    );
  }
}

/// Unified frameless top-labeled form row inside [TermxSettingsGroup].
/// Eliminates nested box-in-box clutter, guarantees one clean left vertical
/// spine across every sheet in TermX, and provides subtle focus tint + smooth
/// inline error transitions.
class TermxFormField extends StatefulWidget {
  const TermxFormField({
    super.key,
    required this.label,
    required this.controller,
    this.hintText,
    this.errorText,
    this.helperText,
    this.mono = false,
    this.hero = false,
    this.obscureText = false,
    this.autofocus = false,
    this.enabled = true,
    this.minLines = 1,
    this.maxLines = 1,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.labelTrailing,
    this.trailing,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
  });

  final String label;
  final TextEditingController controller;
  final String? hintText;
  final String? errorText;
  final String? helperText;
  final bool mono;
  final bool hero;
  final bool obscureText;
  final bool autofocus;
  final bool enabled;
  final int minLines;
  final int maxLines;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final Widget? labelTrailing;
  final Widget? trailing;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;

  @override
  State<TermxFormField> createState() => _TermxFormFieldState();
}

class _TermxFormFieldState extends State<TermxFormField> {
  FocusNode? _ownedNode;
  bool _focused = false;

  FocusNode get _focusNode => widget.focusNode ?? (_ownedNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focused = _focusNode.hasFocus;
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant TermxFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownedNode)?.removeListener(_onFocusChange);
      if (widget.focusNode != null) {
        _ownedNode?.dispose();
        _ownedNode = null;
      }
      _focused = _focusNode.hasFocus;
      _focusNode.addListener(_onFocusChange);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _ownedNode?.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    final next = _focusNode.hasFocus;
    if (next != _focused && mounted) {
      setState(() => _focused = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;
    final hasHelper =
        !hasError && widget.helperText != null && widget.helperText!.isNotEmpty;
    final textColor = widget.enabled ? palette.ink : palette.ink3;
    final fontSize = widget.hero
        ? TermxTypography.bodySize + 1
        : TermxTypography.bodySize;

    final inputStyle = widget.mono
        ? TermxTypography.mono(
            fontSize: fontSize,
            fontWeight: widget.hero ? FontWeight.w500 : FontWeight.w400,
            height: TermxTypography.lhBody,
            color: textColor,
          )
        : TermxTypography.body(
            textColor,
            weight: widget.hero ? FontWeight.w500 : FontWeight.w400,
          );
    final hintStyle = widget.mono
        ? TermxTypography.mono(
            fontSize: fontSize,
            height: TermxTypography.lhBody,
            color: palette.placeholder,
          )
        : TermxTypography.body(palette.placeholder, weight: FontWeight.w400);

    final labelColor = hasError
        ? palette.danger
        : (_focused ? palette.accent : palette.ink3);
    final rowBg = hasError
        ? palette.dangerSoft
        : (_focused ? palette.focusTint : Colors.transparent);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.enabled ? () => _focusNode.requestFocus() : null,
      child: AnimatedContainer(
        duration: TermxMotion.of(context, TermxMotion.fast),
        curve: TermxMotion.ease,
        color: rowBg,

        padding: const EdgeInsets.fromLTRB(
          TermxSpacing.cardP,
          TermxSpacing.s25,
          TermxSpacing.cardP,
          TermxSpacing.s3,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: AnimatedDefaultTextStyle(
                    duration: TermxMotion.fast,
                    curve: TermxMotion.ease,
                    style: DefaultTextStyle.of(context).style.merge(
                      TermxTypography.caption(
                        labelColor,
                        weight: (_focused || hasError)
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (widget.labelTrailing != null) ...[
                  const SizedBox(width: TermxSpacing.s2),
                  widget.labelTrailing!,
                ],
              ],
            ),
            const SizedBox(height: TermxSpacing.s1),
            Row(
              crossAxisAlignment: widget.maxLines > 1
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: TextField(
                    focusNode: _focusNode,
                    controller: widget.controller,
                    enabled: widget.enabled,
                    autofocus: widget.autofocus,
                    obscureText: widget.obscureText,
                    minLines: widget.minLines,
                    maxLines: widget.obscureText ? 1 : widget.maxLines,
                    autocorrect: false,
                    enableSuggestions: !widget.obscureText && !widget.mono,
                    enableIMEPersonalizedLearning: !widget.obscureText,
                    smartQuotesType: widget.mono
                        ? SmartQuotesType.disabled
                        : SmartQuotesType.enabled,
                    smartDashesType: widget.mono
                        ? SmartDashesType.disabled
                        : SmartDashesType.enabled,
                    keyboardType: widget.keyboardType,
                    textInputAction: widget.textInputAction,
                    style: inputStyle,
                    cursorColor: palette.accent,
                    cursorWidth: 1.8,
                    cursorRadius: const Radius.circular(2),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      filled: false,
                      hintText: widget.hintText,
                      hintStyle: hintStyle,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: TermxSpacing.s05,
                      ),
                    ),
                    onChanged: widget.onChanged,
                    onSubmitted: widget.onSubmitted,
                  ),
                ),
                if (widget.trailing != null) ...[
                  const SizedBox(width: TermxSpacing.s2),
                  widget.trailing!,
                ],
              ],
            ),
            AnimatedSize(
              duration: TermxMotion.fast,
              curve: TermxMotion.ease,
              alignment: Alignment.topLeft,
              child: hasError
                  ? Padding(
                      padding: const EdgeInsets.only(top: TermxSpacing.s15),
                      child: Text(
                        widget.errorText!,
                        style: TermxTypography.caption(
                          palette.danger,
                          weight: FontWeight.w500,
                        ),
                      ),
                    )
                  : hasHelper
                  ? Padding(
                      padding: const EdgeInsets.only(top: TermxSpacing.s15),
                      child: Text(
                        widget.helperText!,
                        style: TermxTypography.caption(palette.ink3),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pill segmented control with true horizontal gliding thumb & haptic feedback.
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
    final count = options.length;
    var selectedIdx = options.indexWhere((o) => o.$1 == value);
    if (selectedIdx < 0) selectedIdx = 0;
    final alignX = count <= 1 ? 0.0 : -1.0 + (2.0 * selectedIdx) / (count - 1);

    final inner = Container(
      height: TermxSizes.segH,
      padding: const EdgeInsets.all(TermxSpacing.s075),
      decoration: BoxDecoration(
        color: palette.segBg,
        borderRadius: TermxRadius.brSm,
      ),
      child: Stack(
        children: [
          if (count > 0)
            AnimatedAlign(
              duration: TermxMotion.of(context, TermxMotion.med),
              curve: TermxMotion.spring,
              alignment: Alignment(alignX, 0),
              child: FractionallySizedBox(
                widthFactor: 1.0 / count,
                heightFactor: 1.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: palette.segThumb,
                    borderRadius: TermxRadius.brXs,
                    boxShadow: [
                      BoxShadow(
                        color: palette.floatShadowColor,
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Row(
            children: [
              for (var i = 0; i < count; i++)
                Expanded(
                  child: _SegmentItem(
                    selected: i == selectedIdx,
                    label: options[i].$2,
                    onTap: () {
                      if (options[i].$1 != value) {
                        TermxFeedback.selection(context);
                        onChanged(options[i].$1);
                      }
                    },
                  ),
                ),
            ],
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
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: TermxRadius.brSm,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s1),
            alignment: Alignment.center,
            child: AnimatedDefaultTextStyle(
              duration: TermxMotion.of(context, TermxMotion.fast),
              curve: TermxMotion.ease,
              style: DefaultTextStyle.of(context).style.merge(
                TermxTypography.sub(
                  selected ? palette.accent : palette.ink2,
                  weight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sculpted 46×28 spring switch with haptic feedback.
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
      child: TermxPressable(
        enabled: enabled,
        pressedScale: 0.93,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled
              ? () {
                  TermxFeedback.selection(context);
                  onChanged!(!value);
                }
              : null,
          child: AnimatedOpacity(
            duration: TermxMotion.fast,
            opacity: enabled ? 1.0 : TermxOpacity.disabled,
            child: AnimatedContainer(
              duration: TermxMotion.of(context, TermxMotion.med),
              curve: TermxMotion.spring,
              width: TermxSizes.switchW,
              height: TermxSizes.switchH,
              padding: const EdgeInsets.all(TermxSpacing.s075),
              decoration: BoxDecoration(
                borderRadius: TermxRadius.brPill,
                color: value ? palette.btnPrimaryBg : palette.toggleOff,
              ),
              child: AnimatedAlign(
                duration: TermxMotion.of(context, TermxMotion.med),
                curve: TermxMotion.spring,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: TermxSizes.switchThumb,
                  height: TermxSizes.switchThumb,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: value ? palette.btnPrimaryInk : palette.switchThumb,
                    boxShadow: palette.switchThumbShadow,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Unified frameless PEM/OpenSSH private key field inside [TermxSettingsGroup].
/// Shares the exact focus-tint and top-label visual grammar of [TermxFormField].
class TermxPemKeyField extends StatefulWidget {
  const TermxPemKeyField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.enabled = true,
    this.statusMessage,
    this.errorMessage,
    this.isValid = false,
    this.showHeader = true,
    this.pickLocalFileOverride,
  });

  static const int maxKeyLength = 64 * 1024;

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final String? statusMessage;
  final String? errorMessage;
  final bool isValid;
  final bool showHeader;
  final Future<PickedLocalFile?> Function()? pickLocalFileOverride;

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

  @override
  State<TermxPemKeyField> createState() => _TermxPemKeyFieldState();
}

class _TermxPemKeyFieldState extends State<TermxPemKeyField> {
  final _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    final next = _focusNode.hasFocus;
    if (next != _focused && mounted) {
      setState(() => _focused = next);
    }
  }

  Future<void> _paste(BuildContext context) async {
    TermxFeedback.tap(context);
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) {
      if (context.mounted) showTermxToast(context, context.l10n.clipboardEmpty);
      return;
    }
    widget.controller.text = text.trim();
    widget.onChanged(widget.controller.text);
  }

  Future<void> _importFromFile(BuildContext context) async {
    TermxFeedback.tap(context);
    final picker =
        widget.pickLocalFileOverride ?? DeviceFileTransfer.pickLocalFile;
    PickedLocalFile? picked;
    try {
      picked = await picker();
      if (picked == null || !context.mounted) return;
      final size = await picked.file.length();
      if (size > TermxPemKeyField.maxKeyLength) {
        if (context.mounted) showTermxToast(context, context.l10n.keyTooLong);
        return;
      }
      final raw = await picked.file.readAsBytes();
      final text = utf8.decode(raw, allowMalformed: false).trim();
      if (!context.mounted) return;
      widget.controller.text = text;
      widget.onChanged(text);
    } catch (_) {
      if (context.mounted) {
        showTermxToast(context, context.l10n.importKeyFailed);
      }
    } finally {
      if (picked != null && widget.pickLocalFileOverride == null) {
        try {
          if (await picked.file.exists()) await picked.file.delete();
        } catch (_) {}
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final hasError =
        widget.errorMessage != null && widget.errorMessage!.isNotEmpty;
    final hasStatus =
        !hasError &&
        widget.statusMessage != null &&
        widget.statusMessage!.isNotEmpty;
    final labelColor = hasError
        ? palette.danger
        : (_focused ? palette.accent : palette.ink3);
    final rowBg = hasError
        ? palette.dangerSoft
        : (_focused ? palette.focusTint : Colors.transparent);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.enabled ? () => _focusNode.requestFocus() : null,
      child: AnimatedContainer(
        duration: TermxMotion.of(context, TermxMotion.fast),
        curve: TermxMotion.ease,
        color: rowBg,

        padding: const EdgeInsets.fromLTRB(
          TermxSpacing.cardP,
          TermxSpacing.s25,
          TermxSpacing.cardP,
          TermxSpacing.s3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.showHeader) ...[
              Row(
                children: [
                  Expanded(
                    child: AnimatedDefaultTextStyle(
                      duration: TermxMotion.fast,
                      curve: TermxMotion.ease,
                      style: DefaultTextStyle.of(context).style.merge(
                        TermxTypography.caption(
                          labelColor,
                          weight: (_focused || hasError)
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                      child: Text(l10n.privateKeyLabel),
                    ),
                  ),
                  TermxPressable(
                    enabled: widget.enabled,
                    pressedScale: 0.93,
                    child: Opacity(
                      opacity: widget.enabled ? 1.0 : TermxOpacity.disabled,
                      child: Material(
                        color: palette.chipBg,
                        borderRadius: TermxRadius.brPill,
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: widget.enabled
                              ? () => _importFromFile(context)
                              : null,
                          child: Container(
                            height: TermxSizes.chip,
                            padding: const EdgeInsets.symmetric(
                              horizontal: TermxSpacing.s25,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              l10n.importFile,
                              style: TermxTypography.caption(
                                palette.ink2,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: TermxSpacing.s15),
                  TermxPressable(
                    enabled: widget.enabled,
                    pressedScale: 0.93,
                    child: Opacity(
                      opacity: widget.enabled ? 1.0 : TermxOpacity.disabled,
                      child: Material(
                        color: palette.accentSoft,
                        borderRadius: TermxRadius.brPill,
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: widget.enabled ? () => _paste(context) : null,
                          child: Container(
                            height: TermxSizes.chip,
                            padding: const EdgeInsets.symmetric(
                              horizontal: TermxSpacing.s3,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              l10n.paste,
                              style: TermxTypography.caption(
                                palette.accent,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: TermxSpacing.s15),
            ],
            TextField(
              focusNode: _focusNode,
              controller: widget.controller,
              enabled: widget.enabled,
              minLines: 3,
              maxLines: 5,
              style: TermxTypography.mono(
                fontSize: TermxTypography.subSize,
                height: TermxTypography.lhBody,
                color: widget.enabled ? palette.ink : palette.ink3,
              ),
              cursorColor: palette.accent,
              cursorWidth: 1.8,
              cursorRadius: const Radius.circular(2),
              keyboardType: TextInputType.multiline,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              smartQuotesType: SmartQuotesType.disabled,
              smartDashesType: SmartDashesType.disabled,
              decoration: InputDecoration(
                isCollapsed: true,
                filled: false,
                hintText: l10n.privateKeyHint,
                hintStyle: TermxTypography.sub(palette.placeholder),
                contentPadding: const EdgeInsets.symmetric(
                  vertical: TermxSpacing.s05,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
              ),
              onChanged: widget.onChanged,
            ),
            AnimatedSize(
              duration: TermxMotion.fast,
              curve: TermxMotion.ease,
              alignment: Alignment.topLeft,
              child: hasError
                  ? Padding(
                      padding: const EdgeInsets.only(top: TermxSpacing.s2),
                      child: Text(
                        widget.errorMessage!,
                        style: TermxTypography.caption(
                          palette.danger,
                          weight: FontWeight.w500,
                        ),
                      ),
                    )
                  : hasStatus
                  ? Padding(
                      padding: const EdgeInsets.only(top: TermxSpacing.s2),
                      child: Text(
                        widget.statusMessage!,
                        style: TermxTypography.caption(
                          widget.isValid ? palette.okInk : palette.danger,
                          weight: widget.isValid
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

enum _ActionButtonVariant { primary, secondary, dangerSoft, dangerSolid }

/// Unified full-width action button with concentric 16px corners,
/// tactile press spring, and semantic haptic feedback.
class _TermxActionButton extends StatelessWidget {
  const _TermxActionButton({
    required this.variant,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = TermxSizes.cta,
  });

  final _ActionButtonVariant variant;
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double height;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final enabled = onPressed != null;
    final isSecondary = variant == _ActionButtonVariant.secondary;
    final fg = switch (variant) {
      _ActionButtonVariant.primary => palette.btnPrimaryInk,
      _ActionButtonVariant.secondary => palette.ink,
      _ActionButtonVariant.dangerSoft => palette.danger,
      _ActionButtonVariant.dangerSolid => palette.onDanger,
    };
    final bg = switch (variant) {
      _ActionButtonVariant.primary => palette.btnPrimaryBg,
      _ActionButtonVariant.secondary => palette.sheetGroup,
      _ActionButtonVariant.dangerSoft => palette.dangerSoft,
      _ActionButtonVariant.dangerSolid => palette.danger,
    };
    return TermxPressable(
      enabled: enabled,
      pressedScale: 0.975,
      child: Opacity(
        opacity: enabled ? 1.0 : TermxOpacity.disabled,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            borderRadius: TermxRadius.brMd,
            color: bg,
            border: isSecondary ? palette.cardBorder : null,
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: TermxRadius.brMd,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled
                  ? () {
                      switch (variant) {
                        case _ActionButtonVariant.primary:
                          TermxFeedback.confirm(context);
                        case _ActionButtonVariant.dangerSolid:
                          TermxFeedback.destructive(context);
                        case _ActionButtonVariant.secondary:
                        case _ActionButtonVariant.dangerSoft:
                          TermxFeedback.tap(context);
                      }
                      onPressed!();
                    }
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: TermxSpacing.s3,
                ),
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
                        style: TermxTypography.body(
                          fg,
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
  Widget build(BuildContext context) => _TermxActionButton(
    variant: _ActionButtonVariant.primary,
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
  Widget build(BuildContext context) => _TermxActionButton(
    variant: _ActionButtonVariant.secondary,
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
  Widget build(BuildContext context) => _TermxActionButton(
    variant: _ActionButtonVariant.dangerSoft,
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
  Widget build(BuildContext context) => _TermxActionButton(
    variant: _ActionButtonVariant.dangerSolid,
    label: label,
    icon: icon,
    onPressed: onPressed,
    height: height,
  );
}
