import 'package:material_ui/material_ui.dart';

import '../l10n/termx_l10n.dart';
import '../theme/termx_theme.dart';
import 'common_widgets.dart';
import 'line_icon.dart';

/// Shared title target. Swiping it never competes with breadcrumbs or the editor.
class SessionHeader extends StatefulWidget {
  const SessionHeader({
    super.key,
    required this.count,
    required this.onSwitch,
    required this.onCycle,
    required this.onActions,
    required this.color,
    required this.child,
  });
  final int count;
  final VoidCallback onSwitch;
  final ValueChanged<int> onCycle;
  final VoidCallback onActions;
  final Color color;
  final Widget? child;

  @override
  State<SessionHeader> createState() => _SessionHeaderState();
}

class _SessionHeaderState extends State<SessionHeader> {
  double _dx = 0;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    value: widget.count.toString(),
    label: context.l10n.switchWorkspace,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _dx = 0,
      onHorizontalDragUpdate: (d) => _dx += d.delta.dx,
      onHorizontalDragEnd: (d) {
        if (widget.count < 2) return;
        final v = d.velocity.pixelsPerSecond.dx;
        final distance = v.abs() > 280 ? v : _dx;
        if (distance.abs() >= 36) widget.onCycle(distance < 0 ? 1 : -1);
      },
      child: InkWell(
        borderRadius: TermxRadius.brSm,
        onTap: () {
          TermxFeedback.tap(context);
          widget.onSwitch();
        },
        onLongPress: () {
          TermxFeedback.confirm(context);
          widget.onActions();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            mainAxisAlignment: widget.child == null
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              if (widget.child case final child?) ...[
                Flexible(child: child),
                const SizedBox(width: 5),
              ],
              LineIcon(Glyph.down, size: 14, color: widget.color),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Share the available line between host and session. Short labels like SSH
/// only take their intrinsic width, leaving more room for the hostname.
class SessionTitle extends StatelessWidget {
  const SessionTitle({
    super.key,
    required this.host,
    required this.session,
    required this.foreground,
    required this.muted,
  });
  final String host;
  final String session;
  final Color foreground;
  final Color muted;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      // Keep the existing toolbar height while giving each label the full
      // width on small displays or when the user has enlarged the text.
      final scale = MediaQuery.textScalerOf(context);
      final stacked = bounds.maxWidth < scale.scale(116);
      final compact = bounds.maxWidth < 132 || stacked;
      final hostText = Text(
        host,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style:
            TermxTypography.body(
              foreground,
              weight: FontWeight.w600,
              height: 1.2,
            ).copyWith(
              fontSize: stacked
                  ? 14
                  : compact
                  ? 15
                  : 16.5,
              letterSpacing: -.5,
            ),
      );
      final sessionText = Text(
        session,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TermxTypography.mono(
          color: muted,
          fontSize: compact ? 11.5 : 12.5,
          height: stacked ? 1.15 : null,
        ),
      );
      if (stacked) {
        return MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.45,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [hostText, sessionText],
          ),
        );
      }
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: hostText),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 7),
            child: Text('/', style: TermxTypography.sub(muted)),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: bounds.maxWidth * .44),
            child: sessionText,
          ),
        ],
      );
    },
  );
}
