import 'package:material_ui/material_ui.dart';

import '../theme/termx_theme.dart';
import 'sftp_service.dart';

class FileGlyph extends StatelessWidget {
  const FileGlyph(this.entry, {super.key, this.size = 24});
  final SftpEntry entry;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    return CustomPaint(
      size: Size.square(size),
      painter: _FileIcon(entry.kind, p),
    );
  }
}

class _FileIcon extends CustomPainter {
  const _FileIcon(this.type, this.p);
  final SftpEntryKind type;
  final TermxPalette p;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 26);
    final stroke = Paint()
      ..color = type == SftpEntryKind.dir ? p.brand : p.ink3
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.4;
    if (type == SftpEntryKind.dir) {
      final folder = Path()
        ..moveTo(2, 7)
        ..quadraticBezierTo(2, 5, 4, 5)
        ..lineTo(10, 5)
        ..lineTo(13, 8)
        ..lineTo(22, 8)
        ..quadraticBezierTo(24, 8, 24, 10)
        ..lineTo(24, 20)
        ..quadraticBezierTo(24, 22, 22, 22)
        ..lineTo(4, 22)
        ..quadraticBezierTo(2, 22, 2, 20)
        ..close();
      canvas.drawPath(folder, stroke);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(2, 10, 22, 12),
          const Radius.circular(2),
        ),
        Paint()..color = p.brand.withValues(alpha: p.isDark ? .62 : .72),
      );
      return;
    }
    canvas.drawPath(
      Path()
        ..moveTo(5, 5)
        ..quadraticBezierTo(5, 3, 7, 3)
        ..lineTo(15, 3)
        ..lineTo(21, 9)
        ..lineTo(21, 21)
        ..quadraticBezierTo(21, 23, 19, 23)
        ..lineTo(7, 23)
        ..quadraticBezierTo(5, 23, 5, 21)
        ..close()
        ..moveTo(15, 3)
        ..lineTo(15, 9)
        ..lineTo(21, 9),
      stroke,
    );
    final path = Path();
    switch (type) {
      case SftpEntryKind.code:
        path
          ..moveTo(11, 12)
          ..lineTo(8, 15)
          ..lineTo(11, 18)
          ..moveTo(15, 12)
          ..lineTo(18, 15)
          ..lineTo(15, 18);
      case SftpEntryKind.archive:
        for (var i = 0; i < 4; i++) {
          path.addRect(Rect.fromLTWH(10.0 + (i % 2) * 2, 5.0 + i * 3, 1, 1));
        }
      case SftpEntryKind.image:
        path
          ..moveTo(8, 18)
          ..lineTo(11, 14)
          ..lineTo(13, 16)
          ..lineTo(16, 13)
          ..lineTo(18, 17);
      default:
        path
          ..moveTo(8.5, 12)
          ..lineTo(17, 12)
          ..moveTo(8.5, 15.5)
          ..lineTo(17, 15.5)
          ..moveTo(8.5, 19)
          ..lineTo(13, 19);
    }
    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(_FileIcon old) => old.type != type || old.p != p;
}
