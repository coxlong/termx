import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/termx_l10n.dart';
import '../theme/termx_theme.dart';
import 'common_widgets.dart';

/// In-place 1:1 morphing left-swipe host row respecting 28px L/R OS edge zones.
class SwipeableHostRow extends StatefulWidget {
  const SwipeableHostRow({
    super.key,
    required this.isSwiped,
    required this.onSwipeChanged,
    required this.onOpenMonitor,
    required this.onOpenSftp,
    this.onOpenMore,
    required this.leftContent,
    required this.rightContent,
    this.onTapRow,
    this.onLongPressRow,
    this.hasAnySwipedRow = false,
    this.onDismissAnySwipe,
    this.enabled = true,
  });

  final bool isSwiped;
  final ValueChanged<bool> onSwipeChanged;
  final VoidCallback onOpenMonitor;
  final VoidCallback onOpenSftp;
  final VoidCallback? onOpenMore;
  final Widget leftContent;
  final Widget rightContent;
  final VoidCallback? onTapRow;
  final VoidCallback? onLongPressRow;
  final bool hasAnySwipedRow;
  final VoidCallback? onDismissAnySwipe;
  final bool enabled;

  @override
  State<SwipeableHostRow> createState() => _SwipeableHostRowState();
}

class _SwipeableHostRowState extends State<SwipeableHostRow>
    with TickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    lowerBound: -0.05,
    upperBound: 1.16,
    value: widget.isSwiped ? 1.0 : 0.0,
    duration: TermxMotion.med,
  );
  late final AnimationController _overDragAnim = AnimationController(
    vsync: this,
    lowerBound: 0,
    upperBound: 22.0,
    value: 0,
    duration: TermxMotion.fast,
  );

  bool _dragging = false;
  bool _edgeBlocked = false;
  double _startValue = 0;
  double _dragDx = 0;

  @override
  void didUpdateWidget(covariant SwipeableHostRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isSwiped != widget.isSwiped && !_dragging) {
      _animateTo(widget.isSwiped ? 1.0 : 0.0);
    }
  }

  void _animateTo(double target) {
    final reduceMotion = mounted && MediaQuery.disableAnimationsOf(context);
    if (_overDragAnim.value > 0) {
      if (reduceMotion) {
        _overDragAnim.value = 0;
      } else {
        _overDragAnim.animateTo(
          0,
          duration: TermxMotion.fast,
          curve: TermxMotion.spring,
        );
      }
    }
    if (reduceMotion) {
      _anim.value = target;
      return;
    }
    _anim.animateTo(
      target,
      duration: TermxMotion.med,
      curve: target > 0.5 ? TermxMotion.spring : TermxMotion.ease,
    );
  }

  void _onDragStart(DragStartDetails details) {
    if (!widget.enabled) return;
    final screenW = MediaQuery.sizeOf(context).width;
    final gx = details.globalPosition.dx;
    if (gx < TermxSpacing.safeEdge || gx > screenW - TermxSpacing.safeEdge) {
      _edgeBlocked = true;
      return;
    }
    if (!widget.isSwiped && widget.hasAnySwipedRow) {
      widget.onDismissAnySwipe?.call();
    }
    _edgeBlocked = false;
    _dragging = true;
    _startValue = _anim.value;
    _dragDx = 0;
    _anim.stop();
    _overDragAnim.stop();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!widget.enabled || _edgeBlocked || !_dragging) return;
    _dragDx += details.delta.dx;
    final rawPx = -_startValue * TermxSpacing.rowSwipeWidth + _dragDx;
    if (rawPx >= 0) {
      _overDragAnim.value = 0;
      _anim.value = 0;
    } else if (-rawPx <= TermxSpacing.rowSwipeWidth) {
      _overDragAnim.value = 0;
      _anim.value = (-rawPx / TermxSpacing.rowSwipeWidth).clamp(0.0, 1.0);
    } else {
      _anim.value = 1.0;
      _overDragAnim.value = ((-rawPx - TermxSpacing.rowSwipeWidth) * 0.24)
          .clamp(0.0, 22.0);
    }
  }

  void _onDragEnd(DragEndDetails details) {
    if (_edgeBlocked || !_dragging) return;
    _dragging = false;
    final vx = details.velocity.pixelsPerSecond.dx;
    final fastOpen = vx < -320;
    final fastClose = vx > 320;
    final shouldOpen = !fastClose && (fastOpen || _anim.value >= 0.42);
    _animateTo(shouldOpen ? 1.0 : 0.0);
    if (shouldOpen != widget.isSwiped) {
      TermxFeedback.selection(context);
      widget.onSwipeChanged(shouldOpen);
    }
  }

  void _onDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _animateTo(widget.isSwiped ? 1.0 : 0.0);
  }

  @override
  void dispose() {
    _anim.dispose();
    _overDragAnim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;

    return Semantics(
      customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
        CustomSemanticsAction(label: l10n.serverMonitor): widget.onOpenMonitor,
        CustomSemanticsAction(label: l10n.fileManager): widget.onOpenSftp,
        if (widget.onOpenMore != null)
          CustomSemanticsAction(label: l10n.swipeMore): widget.onOpenMore!,
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: _onDragStart,
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: _onDragEnd,
        onHorizontalDragCancel: _onDragCancel,
        child: ClipRect(
          child: AnimatedBuilder(
            animation: Listenable.merge([_anim, _overDragAnim]),
            builder: (context, _) {
              final rawP = _anim.value;
              final p = rawP.clamp(0.0, 1.0);
              final overDrag = _overDragAnim.value;
              final leftShift = -rawP * TermxSpacing.s1 - overDrag * 0.14;
              final rightShift = -p * TermxSpacing.s6;
              final rightScale = (1.0 - p * 0.08).clamp(0.85, 1.0);
              final rightOpacity = (1.0 - p * 1.6).clamp(0.0, 1.0);
              final trayShift =
                  (1.0 - rawP) * TermxSpacing.rowSwipeWidth - overDrag * 0.2;
              final trayOpacity = (p * 1.35).clamp(0.0, 1.0);
              final tileScale = (0.86 + rawP * 0.14).clamp(0.84, 1.04);
              final trayOpen = p >= 0.35;

              return Stack(
                alignment: Alignment.centerLeft,
                children: [
                  InkWell(
                    onTap: !widget.enabled
                        ? null
                        : () {
                            if (widget.isSwiped || _anim.value > 0.1) {
                              widget.onSwipeChanged(false);
                              _animateTo(0);
                            } else if (widget.hasAnySwipedRow) {
                              widget.onDismissAnySwipe?.call();
                            } else {
                              widget.onTapRow?.call();
                            }
                          },
                    onLongPress: !widget.enabled || widget.isSwiped
                        ? null
                        : widget.onLongPressRow,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: TermxSizes.hostRow,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 6, 2, 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Transform.translate(
                                offset: Offset(leftShift, 0),
                                child: Padding(
                                  padding: EdgeInsets.only(right: 82 * p),
                                  child: widget.leftContent,
                                ),
                              ),
                            ),
                            const SizedBox(width: TermxSpacing.s2),
                            ExcludeSemantics(
                              excluding: trayOpen,
                              child: IgnorePointer(
                                ignoring: trayOpen,
                                child: Opacity(
                                  opacity: rightOpacity,
                                  child: Transform.translate(
                                    offset: Offset(rightShift, 0),
                                    child: Transform.scale(
                                      scale: rightScale,
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 196,
                                        ),
                                        child: widget.rightContent,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    width: TermxSpacing.rowActionsWidth,
                    child: ExcludeSemantics(
                      excluding: !trayOpen,
                      child: IgnorePointer(
                        ignoring: !trayOpen,
                        child: Opacity(
                          opacity: trayOpacity,
                          child: Transform.translate(
                            offset: Offset(trayShift, 0),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(
                                TermxSpacing.s5,
                                0,
                                TermxSpacing.s3,
                                0,
                              ),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                  colors: [
                                    palette.card.withValues(alpha: 0),
                                    palette.card,
                                    palette.card,
                                  ],
                                  stops: const [0.0, 0.14, 1.0],
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Transform.scale(
                                      scale: tileScale,
                                      child: _SwipeActionTile(
                                        icon: Icons.monitor_heart_outlined,
                                        label: l10n.swipeMonitor,
                                        background: palette.chipBg,
                                        foreground: palette.ink2,
                                        onTap: () {
                                          widget.onSwipeChanged(false);
                                          _animateTo(0);
                                          widget.onOpenMonitor();
                                        },
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: TermxSpacing.s15),
                                  Expanded(
                                    child: Transform.scale(
                                      scale: tileScale,
                                      child: _SwipeActionTile(
                                        icon: Icons.folder_outlined,
                                        label: l10n.swipeFiles,
                                        background: palette.chipBg,
                                        foreground: palette.ink2,
                                        onTap: () {
                                          widget.onSwipeChanged(false);
                                          _animateTo(0);
                                          widget.onOpenSftp();
                                        },
                                      ),
                                    ),
                                  ),
                                  if (widget.onOpenMore != null) ...[
                                    const SizedBox(width: TermxSpacing.s15),
                                    Expanded(
                                      child: Transform.scale(
                                        scale: tileScale,
                                        child: _SwipeActionTile(
                                          icon: Icons.more_horiz_rounded,
                                          label: l10n.swipeMore,
                                          background: palette.chipBg,
                                          foreground: palette.ink2,
                                          onTap: () {
                                            widget.onSwipeChanged(false);
                                            _animateTo(0);
                                            widget.onOpenMore!();
                                          },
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
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SwipeActionTile extends StatelessWidget {
  const _SwipeActionTile({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TermxPressable(
      pressedScale: 0.92,
      child: Material(
        color: background,
        borderRadius: TermxRadius.brSm,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            TermxFeedback.tap(context);
            onTap();
          },
          child: SizedBox(
            height: TermxSizes.row,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: TermxSizes.iconSm, color: foreground),
                const SizedBox(height: TermxSpacing.s1),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TermxTypography.meta(
                    foreground,
                    weight: FontWeight.w600,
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
