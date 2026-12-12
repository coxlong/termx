import 'package:material_ui/material_ui.dart';

import '../theme/termx_theme.dart';
import 'sftp_service.dart';

class FileGlyph extends StatelessWidget {
  const FileGlyph(this.entry, {super.key, this.size = 36});

  final SftpEntry entry;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    final (icon, tint) = switch (entry.kind) {
      SftpEntryKind.dir => (Icons.folder_rounded, p.accent),
      SftpEntryKind.code => (Icons.code_rounded, p.path),
      SftpEntryKind.log => (Icons.subject_rounded, p.live),
      SftpEntryKind.image => (Icons.image_outlined, p.live),
      SftpEntryKind.archive => (Icons.inventory_2_outlined, p.warn),
      SftpEntryKind.file => (Icons.insert_drive_file_outlined, p.ink3),
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Color.lerp(p.card, tint, p.isDark ? .13 : .085),
        borderRadius: TermxRadius.brSm,
      ),
      child: Icon(icon, size: size * .59, color: tint),
    );
  }
}
