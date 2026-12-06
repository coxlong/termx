import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../l10n/termx_l10n.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import 'sftp_service.dart';

Future<void> showSftpFilePreviewSheet(
  BuildContext context, {
  required SftpEntry entry,
  required SftpBackend backend,
  required Future<void> Function(SftpEntry entry) onDownload,
  required Future<void> Function(SftpEntry entry, Uint8List bytes) onSaveEdited,
  void Function(SftpEntry entry)? onTailInTerminal,
}) => showTermxSheet<void>(
  context,
  builder: (_) => _FilePreviewSheet(
    entry: entry,
    backend: backend,
    onDownload: onDownload,
    onSaveEdited: onSaveEdited,
    onTailInTerminal: onTailInTerminal,
  ),
);

class _FilePreviewSheet extends StatefulWidget {
  const _FilePreviewSheet({
    required this.entry,
    required this.backend,
    required this.onDownload,
    required this.onSaveEdited,
    this.onTailInTerminal,
  });

  final SftpEntry entry;
  final SftpBackend backend;
  final Future<void> Function(SftpEntry entry) onDownload;
  final Future<void> Function(SftpEntry entry, Uint8List bytes) onSaveEdited;
  final void Function(SftpEntry entry)? onTailInTerminal;

  @override
  State<_FilePreviewSheet> createState() => _FilePreviewSheetState();
}

class _FilePreviewSheetState extends State<_FilePreviewSheet> {
  static const int _textPreviewLimit = 512 * 1024;
  static const int _imagePreviewLimit = 8 * 1024 * 1024;

  bool _loading = true;
  bool _loadFailed = false;
  bool _truncated = false;
  Uint8List? _bytes;
  String? _text;
  bool _editing = false;
  bool _saving = false;
  late int _currentSizeBytes = widget.entry.sizeBytes;
  final _editor = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.entry.kind == SftpEntryKind.archive) {
      _loading = false;
    } else {
      unawaited(_loadContent());
    }
  }

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }

  Future<void> _loadContent() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final limit = widget.entry.kind == SftpEntryKind.image
          ? _imagePreviewLimit
          : _textPreviewLimit;
      final res = await widget.backend.readFilePreview(
        widget.entry.fullPath,
        maxBytes: limit,
      );
      if (!mounted) return;
      String? text;
      if (widget.entry.kind != SftpEntryKind.image && !_looksBinary(res.bytes)) {
        text = utf8.decode(res.bytes, allowMalformed: true);
      }
      setState(() {
        _bytes = res.bytes;
        _text = text;
        _truncated = res.truncated;
        _currentSizeBytes = res.totalBytes;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  bool _looksBinary(Uint8List bytes) {
    final limit = bytes.length < 4096 ? bytes.length : 4096;
    for (var i = 0; i < limit; i++) {
      if (bytes[i] == 0) return true;
    }
    return false;
  }

  String _kindLabel(SftpEntryKind kind, TermxL10n l10n) => switch (kind) {
    SftpEntryKind.code => l10n.fileKindCode,
    SftpEntryKind.log => l10n.fileKindLog,
    SftpEntryKind.image => l10n.fileKindImage,
    SftpEntryKind.archive => l10n.fileKindArchive,
    SftpEntryKind.file => l10n.fileKindFile,
    SftpEntryKind.dir => l10n.fileKindDir,
  };

  Future<void> _saveEdit() async {
    if (_saving || _truncated) return;
    setState(() => _saving = true);
    try {
      final text = _editor.text;
      final bytes = Uint8List.fromList(utf8.encode(text));
      await widget.onSaveEdited(widget.entry, bytes);
      if (!mounted) return;
      setState(() {
        _text = text;
        _bytes = bytes;
        _currentSizeBytes = bytes.length;
        _editing = false;
        _saving = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      final l10n = context.l10n;
      showTermxToast(context, error is SftpSafeReplaceUnavailable
          ? l10n.sftpSafeReplaceUnavailable
          : l10n.uploadFailed(widget.entry.name));
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final entry = widget.entry;
    final mtime = entry.modifiedLabel(l10n);

    return TermxSheetFrame(
      title: entry.name,
      subtitle: entry.fullPath,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: TermxSpacing.s15,
            runSpacing: TermxSpacing.s15,
            children: [
              _MetaChip(label: _kindLabel(entry.kind, l10n)),
              if (_currentSizeBytes > 0)
                _MetaChip(label: formatFileSize(_currentSizeBytes)),
              if (entry.permissions.isNotEmpty)
                _MetaChip(label: entry.permissions),
              if (mtime.isNotEmpty) _MetaChip(label: mtime),
              if (_truncated)
                _MetaChip(
                  label: l10n.previewTruncated(
                    formatFileSize(_bytes?.length ?? _textPreviewLimit),
                  ),
                ),
            ],
          ),
          const SizedBox(height: TermxSpacing.stackGap),
          if (entry.kind != SftpEntryKind.archive) ...[
            _buildPreviewBody(palette, l10n),
            const SizedBox(height: TermxSpacing.s4),
          ],
          _buildActions(l10n),
        ],
      ),
    );
  }

  Widget _buildPreviewBody(TermxPalette palette, TermxL10n l10n) {
    if (_loading) {
      return Container(
        height: TermxSizes.emptyBoxH,
        decoration: BoxDecoration(
          color: palette.sheetInput,
          borderRadius: TermxRadius.brLg,
          border: palette.hairlineBorder,
        ),
        alignment: Alignment.center,
        child: SizedBox(
          width: TermxSizes.spinnerSm,
          height: TermxSizes.spinnerSm,
          child: CircularProgressIndicator(
            strokeWidth: TermxSizes.spinnerStroke,
            color: palette.accent,
          ),
        ),
      );
    }
    if (_loadFailed) {
      return Container(
        padding: TermxSpacing.cardPadding,
        decoration: BoxDecoration(
          color: palette.sheetInput,
          borderRadius: TermxRadius.brLg,
          border: palette.hairlineBorder,
        ),
        child: Text(
          l10n.previewLoadFailed,
          style: TermxTypography.sub(palette.danger),
        ),
      );
    }

    if (widget.entry.kind == SftpEntryKind.image) {
      final bytes = _bytes;
      return Container(
        padding: TermxSpacing.cardPadding,
        decoration: BoxDecoration(
          color: palette.sheetInput,
          borderRadius: TermxRadius.brLg,
          border: palette.hairlineBorder,
        ),
        child: bytes == null || _truncated
            ? Center(
                child: Text(
                  l10n.previewImageFailed,
                  style: TermxTypography.sub(palette.ink3),
                ),
              )
            : ClipRRect(
                borderRadius: TermxRadius.brMd,
                child: Image.memory(
                  bytes,
                  height: TermxSizes.imagePreviewH,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Padding(
                    padding: TermxSpacing.cardPadding,
                    child: Text(
                      l10n.previewImageFailed,
                      style: TermxTypography.sub(palette.ink3),
                    ),
                  ),
                ),
              ),
      );
    }

    if (_text != null) {
      if (_editing) {
        return Container(
          padding: TermxSpacing.compactCardPadding,
          decoration: BoxDecoration(
            color: palette.heroBgStart,
            borderRadius: TermxRadius.brLg,
            border: Border.all(color: palette.heroRing),
          ),
          child: TextField(
            controller: _editor,
            readOnly: _saving,
            maxLines: 14,
            minLines: 8,
            style: TermxTypography.mono(
              height: TermxTypography.lhProse,
              color: palette.heroInk,
            ),
            decoration: const InputDecoration(
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        );
      }

      final lines = _text!.split('\n');
      final previewLines = lines.length > 200 ? lines.sublist(0, 200) : lines;
      return Container(
        constraints: const BoxConstraints(maxHeight: TermxSizes.previewMaxH),
        decoration: BoxDecoration(
          color: palette.heroBgStart,
          borderRadius: TermxRadius.brLg,
          border: Border.all(color: palette.heroRing),
        ),
        child: SingleChildScrollView(
          padding: TermxSpacing.compactCardPadding,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SelectableText.rich(
              TextSpan(
                style: TermxTypography.mono(
                  height: TermxTypography.lhProse,
                  color: palette.heroInk,
                ),
                children: [
                  for (var i = 0; i < previewLines.length; i++) ...[
                    TextSpan(
                      text: '${(i + 1).toString().padLeft(3)}  ',
                      style: TermxTypography.mono(
                        color: palette.heroMuted.withValues(
                          alpha: TermxOpacity.muted,
                        ),
                      ),
                    ),
                    TextSpan(text: previewLines[i]),
                    if (i < previewLines.length - 1) const TextSpan(text: '\n'),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildActions(TermxL10n l10n) {
    final entry = widget.entry;
    if (_editing) {
      return Row(
        children: [
          Expanded(
            child: TermxSecondaryButton(
              label: l10n.discard,
              onPressed: _saving
                  ? null
                  : () => setState(() => _editing = false),
            ),
          ),
          const SizedBox(width: TermxSpacing.itemGap),
          Expanded(
            flex: 2,
            child: TermxPrimaryButton(
              label: l10n.saveAndUpload,
              icon: Icons.cloud_upload_outlined,
              onPressed: _saving ? null : _saveEdit,
            ),
          ),
        ],
      );
    }

    final canEdit =
        !_truncated &&
        _text != null &&
        (entry.kind == SftpEntryKind.code || entry.kind == SftpEntryKind.file);
    final canTail =
        entry.kind == SftpEntryKind.log && widget.onTailInTerminal != null;

    return Row(
      children: [
        Expanded(
          child: TermxPrimaryButton(
            label: l10n.download,
            icon: Icons.download_rounded,
            onPressed: () {
              Navigator.pop(context);
              unawaited(widget.onDownload(entry));
            },
          ),
        ),
        if (canEdit) ...[
          const SizedBox(width: TermxSpacing.itemGap),
          Expanded(
            child: TermxSecondaryButton(
              label: l10n.edit,
              icon: Icons.edit_outlined,
              onPressed: () {
                _editor.text = _text!;
                setState(() => _editing = true);
              },
            ),
          ),
        ],
        if (canTail) ...[
          const SizedBox(width: TermxSpacing.itemGap),
          Expanded(
            child: TermxSecondaryButton(
              label: l10n.tailInTerminal,
              icon: Icons.terminal_rounded,
              onPressed: () {
                Navigator.pop(context);
                widget.onTailInTerminal!(entry);
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Container(
      padding: TermxSpacing.chipPadding,
      decoration: BoxDecoration(
        color: palette.chipBg,
        borderRadius: TermxRadius.brPill,
      ),
      child: Text(
        label,
        style: TermxTypography.mono(
          fontSize: TermxTypography.metaSize,
          color: palette.ink2,
        ),
      ),
    );
  }
}
