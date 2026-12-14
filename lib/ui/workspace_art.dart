import 'package:material_ui/material_ui.dart';

import '../host_store.dart';
import '../theme/termx_theme.dart';

class HostIdentity extends StatelessWidget {
  const HostIdentity({super.key, required this.host, this.onCopyAddress});

  final HostProfile host;
  final VoidCallback? onCopyAddress;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                host.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TermxTypography.section(palette.ink).copyWith(
                  fontSize: 18,
                  letterSpacing: -.55,
                  fontWeight: FontWeight.w600,
                ),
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
        GestureDetector(
          onLongPress: onCopyAddress,
          child: Text(
            host.displayAddress,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TermxTypography.mono(fontSize: 12.5, color: palette.ink3),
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

enum _Device { server, database, laptop, storage, cube }

class HostGlyph extends StatelessWidget {
  const HostGlyph({super.key, required this.host, required this.active});
  final HostProfile host;
  final bool active;

  _Device get _device {
    final words = host.name.toLowerCase().split(RegExp('[^a-z0-9]+'));
    if (words.any(
      {
        'db',
        'mysql',
        'pgsql',
        'postgres',
        'postgresql',
        'redis',
        'mongo',
        'database',
      }.contains,
    )) {
      return _Device.database;
    }
    if (words.any({'nas', 'backup', 'storage', 'disk'}.contains)) {
      return _Device.storage;
    }
    if (words.any(
      {'laptop', 'mac', 'macbook', 'dev', 'local', 'desktop'}.contains,
    )) {
      return _Device.laptop;
    }
    if (words.any(
      {'ci', 'build', 'docker', 'container', 'worker', 'runner'}.contains,
    )) {
      return _Device.cube;
    }
    return _Device.server;
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(29),
    painter: _Hardware(TermxPalette.of(context), _device, active),
  );
}

class _Hardware extends CustomPainter {
  const _Hardware(this.p, this.type, this.active);
  final TermxPalette p;
  final _Device type;
  final bool active;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 32);
    final color = active ? p.ink2 : p.ink3;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..color = color
      ..strokeWidth = 1.3
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    void face(Path path, double shade) {
      canvas.drawPath(path, Paint()..color = Color.lerp(p.bg, color, shade)!);
      canvas.drawPath(path, pen);
    }

    void light(double x, double y) => canvas.drawCircle(
      Offset(x, y),
      1.25,
      Paint()..color = active ? p.brand : color,
    );
    void layer(double top) {
      canvas.save();
      canvas.translate(0, top);
      face(
        Path()
          ..moveTo(3, 10.5)
          ..lineTo(16, 4)
          ..lineTo(29, 10.5)
          ..lineTo(29, 15.2)
          ..lineTo(16, 22)
          ..lineTo(3, 15.2)
          ..close(),
        .065,
      );
      face(
        Path()
          ..moveTo(3, 10.5)
          ..lineTo(16, 4)
          ..lineTo(29, 10.5)
          ..lineTo(16, 17.2)
          ..close(),
        .23,
      );
      face(
        Path()
          ..moveTo(16, 17.2)
          ..lineTo(29, 10.5)
          ..lineTo(29, 15.2)
          ..lineTo(16, 22)
          ..close(),
        .16,
      );
      light(6.5, 14.6);
      canvas.drawLine(const Offset(20, 17.5), const Offset(25, 15), pen);
      canvas.restore();
    }

    switch (type) {
      case _Device.server:
        layer(7.5);
        layer(-1);
      case _Device.cube:
        face(
          Path()
            ..moveTo(4, 9)
            ..lineTo(16, 3)
            ..lineTo(28, 9)
            ..lineTo(28, 23)
            ..lineTo(16, 29)
            ..lineTo(4, 23)
            ..close(),
          .03,
        );
        face(
          Path()
            ..moveTo(4, 9)
            ..lineTo(16, 15.5)
            ..lineTo(28, 9)
            ..lineTo(16, 3)
            ..close(),
          .24,
        );
        face(
          Path()
            ..moveTo(16, 15.5)
            ..lineTo(16, 29)
            ..lineTo(28, 23)
            ..lineTo(28, 9)
            ..close(),
          .12,
        );
        canvas.drawPath(
          Path()
            ..moveTo(10, 6)
            ..lineTo(22, 12.5)
            ..lineTo(22, 18),
          pen,
        );
        light(7.5, 20.8);
      case _Device.database:
        face(
          Path()
            ..moveTo(5, 8)
            ..cubicTo(5, 1.5, 27, 1.5, 27, 8)
            ..lineTo(27, 24)
            ..cubicTo(27, 30.5, 5, 30.5, 5, 24)
            ..close(),
          .06,
        );
        face(Path()..addOval(const Rect.fromLTWH(5, 3.2, 22, 9.6)), .17);
        canvas.drawPath(
          Path()
            ..moveTo(5, 16)
            ..cubicTo(5, 22.5, 27, 22.5, 27, 16),
          pen,
        );
        light(9, 15.6);
        light(9, 23.4);
      case _Device.laptop:
        face(
          Path()..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(5, 6, 22, 18),
              const Radius.circular(2),
            ),
          ),
          .1,
        );
        face(
          Path()
            ..moveTo(2, 22)
            ..lineTo(13, 22)
            ..lineTo(14, 23)
            ..lineTo(18, 23)
            ..lineTo(19, 22)
            ..lineTo(30, 22)
            ..quadraticBezierTo(30, 26, 26, 26)
            ..lineTo(6, 26)
            ..quadraticBezierTo(2, 26, 2, 22)
            ..close(),
          .26,
        );
        canvas.drawPath(
          Path()
            ..moveTo(10, 11)
            ..lineTo(13, 14)
            ..lineTo(10, 17)
            ..moveTo(15, 17)
            ..lineTo(20, 17),
          pen,
        );
      case _Device.storage:
        face(
          Path()..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(3, 14, 26, 13),
              const Radius.circular(2),
            ),
          ),
          .05,
        );
        face(
          Path()
            ..moveTo(3, 14.5)
            ..lineTo(8, 5)
            ..lineTo(24, 5)
            ..lineTo(29, 14.5)
            ..close(),
          .17,
        );
        canvas.drawLine(const Offset(8, 21), const Offset(17.5, 21), pen);
        light(24, 21);
    }
  }

  @override
  bool shouldRepaint(_Hardware old) =>
      old.p != p || old.type != type || old.active != active;
}
