import 'package:material_ui/material_ui.dart';

import '../host_store.dart';
import '../theme/termx_theme.dart';

class HostIdentity extends StatelessWidget {
  const HostIdentity({super.key, required this.host, this.status});

  final HostProfile host;
  final Color? status;

  static bool compact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 360 ||
      MediaQuery.textScalerOf(context).scale(12) > 15;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final small = compact(context);
    final hostDetails = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (small && status != null) ...[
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

    return Row(
      children: [
        if (!small) ...[_HostGlyph(status: status), const SizedBox(width: 12)],
        Expanded(child: hostDetails),
      ],
    );
  }
}

/// A rack with a separate status lamp. The name and address stay aligned
/// whether or not the host has a live connection.
class _HostGlyph extends StatelessWidget {
  const _HostGlyph({this.status});

  final Color? status;

  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: status != null ? p.accentSoft : p.cardIdle,
            borderRadius: TermxRadius.brSm,
          ),
          alignment: Alignment.center,
          child: CustomPaint(
            size: const Size.square(22),
            painter: _Rack(status != null ? p.accent : p.ink2),
          ),
        ),
        if (status != null)
          Positioned(
            bottom: -2,
            right: -2,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: status,
                shape: BoxShape.circle,
                border: Border.all(color: p.card, width: 2),
              ),
              child: const SizedBox.square(dimension: 12),
            ),
          ),
      ],
    );
  }
}

class _Rack extends CustomPainter {
  const _Rack(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.55
      ..color = color;
    final fill = Paint()..color = color;
    for (final y in [3.0, 12.5]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(2, y, 18, 6.5),
          const Radius.circular(2.1),
        ),
        edge,
      );
      canvas.drawCircle(Offset(5.7, y + 3.25), 1.05, fill);
    }
  }

  @override
  bool shouldRepaint(_Rack oldDelegate) => oldDelegate.color != color;
}

/// Static detail confined to the trailing edge of a session preview.
class ConnectionTrace extends CustomPainter {
  const ConnectionTrace(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width, size.height / 2);
    final dot = Paint();
    for (var x = 8.0; x < 168; x += 10) {
      dot.color = color.withValues(alpha: .33 * (1 - x / 168));
      for (var y = -40.0; y <= 40; y += 10) {
        canvas.drawCircle(Offset(-x, y), .85, dot);
      }
    }
    for (final (x, y) in [(-78.0, 10.0), (-118.0, 20.0), (-48.0, 30.0)]) {
      final trace = Path()
        ..moveTo(x, y)
        ..lineTo(x + 20, y)
        ..relativeLineTo(20, -20)
        ..lineTo(0, y - 20);
      canvas.drawPath(
        trace,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = color.withValues(alpha: .20),
      );
      canvas.drawCircle(
        Offset(x, y),
        2,
        Paint()..color = color.withValues(alpha: .5),
      );
    }
  }

  @override
  bool shouldRepaint(ConnectionTrace oldDelegate) => oldDelegate.color != color;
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
