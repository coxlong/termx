import 'package:material_ui/material_ui.dart';

import '../host_store.dart';
import '../theme/termx_theme.dart';

class HostIdentity extends StatelessWidget {
  const HostIdentity({super.key, required this.host, this.status});

  final HostProfile host;
  final Color? status;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (status != null) ...[
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: status,
                ),
              ),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text(
                host.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TermxTypography.section(palette.ink),
              ),
            ),
            if (host.isTemporary) ...[
              const SizedBox(width: 4),
              Icon(Icons.bolt_rounded, size: 16, color: palette.accent),
            ],
            if (host.pinned) ...[
              const SizedBox(width: TermxSpacing.s15),
              Icon(
                Icons.push_pin_rounded,
                size: TermxSizes.iconXs,
                color: palette.accent,
              ),
            ],
          ],
        ),
        const SizedBox(height: TermxSpacing.s05),
        Text(
          host.address,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TermxTypography.mono(
            fontSize: TermxTypography.codeSize,
            color: palette.ink3,
          ),
        ),
      ],
    );
  }
}

/// A terminal connected to two endpoints. Drawn at logical pixel scale so
/// the empty workspace remains crisp on high-density screens.
class WorkspaceIllustration extends StatelessWidget {
  const WorkspaceIllustration({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size(240, 134),
      painter: _TerminalIllustration(TermxPalette.of(context)),
    ),
  );
}

class _TerminalIllustration extends CustomPainter {
  const _TerminalIllustration(this.p);
  final TermxPalette p;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 240, size.height / 134);
    final line = Paint()
      ..color = p.accent.withValues(alpha: .35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var x = 0; x <= 20; x++) {
      for (var y = 0; y <= 10; y++) {
        final point = Offset(x * 12, y * 12 + 7);
        final fade = (1 - (point - const Offset(120, 67)).distance / 132).clamp(
          0.0,
          1.0,
        );
        canvas.drawCircle(
          point,
          1.2,
          Paint()..color = p.accent.withValues(alpha: fade * .5),
        );
      }
    }
    canvas.drawPath(
      Path()
        ..moveTo(24, 91)
        ..lineTo(42, 91)
        ..lineTo(66, 67)
        ..lineTo(174, 67)
        ..lineTo(198, 43)
        ..lineTo(216, 43),
      line,
    );
    for (final node in [const Offset(24, 91), const Offset(216, 43)]) {
      canvas.drawCircle(node, 9, Paint()..color = p.accentSoft);
      canvas.drawCircle(node, 4, Paint()..color = p.accent);
    }
    final frame = RRect.fromRectAndRadius(
      const Rect.fromLTWH(62, 25, 116, 84),
      const Radius.circular(14),
    );
    canvas.drawShadow(
      Path()..addRRect(frame),
      p.accent.withValues(alpha: .32),
      10,
      false,
    );
    canvas.drawRRect(frame, Paint()..color = p.card);
    canvas.drawRRect(frame, line);
    canvas.drawLine(
      const Offset(63, 47),
      const Offset(177, 47),
      line..color = p.hairline,
    );
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset(77 + i * 8, 36),
        2.25,
        Paint()..color = p.accent.withValues(alpha: 1 - i * .28),
      );
    }
    line
      ..strokeWidth = 4
      ..color = p.accent
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(99, 66)
        ..lineTo(110, 76)
        ..lineTo(99, 86),
      line,
    );
    canvas.drawLine(
      const Offset(118, 86),
      const Offset(136, 86),
      line..color = p.ink,
    );
  }

  @override
  bool shouldRepaint(_TerminalIllustration oldDelegate) => oldDelegate.p != p;
}
