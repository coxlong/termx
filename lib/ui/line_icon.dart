import 'package:material_ui/material_ui.dart';

enum Glyph {
  folder,
  shell,
  plus,
  dots,
  sliders,
  back,
  bolt,
  filePlus,
  close,
  eye,
  eyeOff,
  pulse,
  down,
  pencil,
  copy,
  keyboard,
}

/// Stroke icons share an optical grid independent of the control's hit area.
class LineIcon extends StatelessWidget {
  const LineIcon(this.glyph, {super.key, this.size = 20, this.color});
  final Glyph glyph;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _Stroke(
      glyph,
      color ??
          IconTheme.of(context).color ??
          Theme.of(context).colorScheme.onSurface,
    ),
  );
}

class _Stroke extends CustomPainter {
  const _Stroke(this.glyph, this.color);
  final Glyph glyph;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..color = color
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void draw(Path path) => canvas.drawPath(path, pen);
    void dot(double x, double y, double r) =>
        canvas.drawCircle(Offset(x, y), r, Paint()..color = color);
    switch (glyph) {
      case Glyph.folder:
        draw(
          Path()
            ..moveTo(2.5, 6)
            ..quadraticBezierTo(2.5, 4, 4.5, 4)
            ..lineTo(9, 4)
            ..lineTo(12, 7)
            ..lineTo(19.5, 7)
            ..quadraticBezierTo(21.5, 7, 21.5, 9)
            ..lineTo(21.5, 18)
            ..quadraticBezierTo(21.5, 20, 19.5, 20)
            ..lineTo(4.5, 20)
            ..quadraticBezierTo(2.5, 20, 2.5, 18)
            ..close(),
        );
      case Glyph.shell:
        draw(
          Path()
            ..moveTo(3, 5)
            ..lineTo(10, 12)
            ..lineTo(3, 19)
            ..moveTo(12, 19)
            ..lineTo(21, 19),
        );
      case Glyph.plus:
        draw(
          Path()
            ..moveTo(3, 12)
            ..lineTo(21, 12)
            ..moveTo(12, 3)
            ..lineTo(12, 21),
        );
      case Glyph.dots:
        for (final x in [4.0, 12.0, 20.0]) {
          dot(x, 12, 1.6);
        }
      case Glyph.sliders:
        for (var i = 0; i < 3; i++) {
          final x = i == 1 ? 16.0 : 8.0, y = 5.0 + i * 7;
          draw(
            Path()
              ..moveTo(2, y)
              ..lineTo(x - 2, y)
              ..moveTo(x + 2, y)
              ..lineTo(22, y),
          );
          canvas.drawCircle(Offset(x, y), 2, pen);
        }
      case Glyph.back:
        draw(
          Path()
            ..moveTo(15, 4)
            ..lineTo(7, 12)
            ..lineTo(15, 20),
        );
      case Glyph.down:
        draw(
          Path()
            ..moveTo(5, 9)
            ..lineTo(12, 16)
            ..lineTo(19, 9),
        );
      case Glyph.close:
        draw(
          Path()
            ..moveTo(5, 5)
            ..lineTo(19, 19)
            ..moveTo(5, 19)
            ..lineTo(19, 5),
        );
      case Glyph.bolt:
        draw(
          Path()
            ..moveTo(14, 2)
            ..lineTo(4, 14)
            ..lineTo(11, 14)
            ..lineTo(10, 22)
            ..lineTo(20, 10)
            ..lineTo(13, 10)
            ..close(),
        );
      case Glyph.filePlus:
        draw(
          Path()
            ..moveTo(13, 2)
            ..lineTo(5, 2)
            ..lineTo(5, 22)
            ..lineTo(19, 22)
            ..lineTo(19, 8)
            ..close()
            ..moveTo(13, 2)
            ..lineTo(13, 8)
            ..lineTo(19, 8)
            ..moveTo(12, 11)
            ..lineTo(12, 18)
            ..moveTo(8.5, 14.5)
            ..lineTo(15.5, 14.5),
        );
      case Glyph.eye || Glyph.eyeOff:
        draw(
          Path()
            ..moveTo(1.5, 12)
            ..cubicTo(7, 1, 17, 1, 22.5, 12)
            ..cubicTo(17, 23, 7, 23, 1.5, 12)
            ..close(),
        );
        canvas.drawCircle(const Offset(12, 12), 3, pen);
        if (glyph == Glyph.eyeOff) {
          draw(
            Path()
              ..moveTo(3, 3)
              ..lineTo(21, 21),
          );
        }
      case Glyph.pulse:
        draw(
          Path()
            ..moveTo(2, 12)
            ..lineTo(7, 12)
            ..lineTo(10, 3)
            ..lineTo(14, 21)
            ..lineTo(17, 12)
            ..lineTo(22, 12),
        );
      case Glyph.pencil:
        draw(
          Path()
            ..moveTo(4, 16)
            ..lineTo(17, 3)
            ..lineTo(21, 7)
            ..lineTo(8, 20)
            ..lineTo(3, 21)
            ..close()
            ..moveTo(14, 6)
            ..lineTo(18, 10),
        );
      case Glyph.copy:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(8, 8, 13, 13),
            const Radius.circular(2),
          ),
          pen,
        );
        draw(
          Path()
            ..moveTo(4, 16)
            ..lineTo(3, 16)
            ..lineTo(3, 3)
            ..lineTo(16, 3)
            ..lineTo(16, 4),
        );
      case Glyph.keyboard:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(2, 5, 20, 14),
            const Radius.circular(2),
          ),
          pen,
        );
        for (var i = 0; i < 5; i++) {
          dot(5 + i * 3.5, 9, .7);
          dot(5 + i * 3.5, 12, .7);
        }
        draw(
          Path()
            ..moveTo(8, 15.5)
            ..lineTo(16, 15.5),
        );
    }
  }

  @override
  bool shouldRepaint(_Stroke old) => old.glyph != glyph || old.color != color;
}
