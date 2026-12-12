import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/termx_l10n.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import 'file_glyph.dart';
import 'sftp_service.dart';

Future<void> showSftpFilePreviewSheet(
  BuildContext context, {
  required SftpEntry entry,
  required SftpBackend backend,
  required Future<void> Function(SftpEntry entry) onDownload,
  required Future<void> Function(
    SftpEntry entry,
    Uint8List bytes, {
    SftpFileVersion? expectedVersion,
  })
  onSaveEdited,
  void Function(SftpEntry entry)? onTailInTerminal,
}) => showTermxSheet<void>(
  context,
  enableDrag: false,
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
  final Future<void> Function(
    SftpEntry entry,
    Uint8List bytes, {
    SftpFileVersion? expectedVersion,
  })
  onSaveEdited;
  final void Function(SftpEntry entry)? onTailInTerminal;

  @override
  State<_FilePreviewSheet> createState() => _FilePreviewSheetState();
}

class _FilePreviewSheetState extends State<_FilePreviewSheet> {
  static const int _textPreviewLimit = 512 * 1024;
  static const int _imagePreviewLimit = 8 * 1024 * 1024;
  static const int _maxPreviewLines = 200;

  bool _loading = true;
  bool _loadFailed = false;
  bool _truncated = false;
  bool _imageTooLarge = false;
  bool _nonUtf8ReadOnly = false;
  bool _isBinary = false;
  Uint8List? _bytes;
  String? _text;
  SftpFileVersion? _version;
  bool _editing = false;
  bool _saving = false;
  late int _currentSizeBytes = widget.entry.sizeBytes;
  final _editor = TextEditingController();

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    if (entry.isSpecialFile || entry.kind == SftpEntryKind.archive) {
      _loading = false;
    } else if (entry.kind == SftpEntryKind.image &&
        entry.sizeBytes > _imagePreviewLimit) {
      _loading = false;
      _imageTooLarge = true;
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
      var nonUtf8 = false;
      var binary = false;
      if (widget.entry.kind != SftpEntryKind.image) {
        if (_containsNullByte(res.bytes)) {
          binary = true;
        } else {
          try {
            text = utf8.decode(res.bytes, allowMalformed: false);
          } on FormatException {
            // Non-UTF-8 text (e.g., GBK/Latin-1): show lossy read-only preview
            // and block editing so saving never corrupts remote bytes.
            text = utf8.decode(res.bytes, allowMalformed: true);
            nonUtf8 = true;
          }
        }
      }
      setState(() {
        _bytes = res.bytes;
        _text = text;
        _version = res.version;
        _truncated = res.truncated;
        _nonUtf8ReadOnly = nonUtf8;
        _isBinary = binary;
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

  bool _containsNullByte(Uint8List bytes) {
    for (var i = 0; i < bytes.length; i++) {
      if (bytes[i] == 0) return true;
    }
    return false;
  }

  bool get _hasUnsavedChanges => _editing && _editor.text != (_text ?? '');

  Future<void> _requestClose() async {
    if (_saving) return;
    if (_hasUnsavedChanges) {
      final ok = await showTermxConfirmSheet(
        context,
        title: context.l10n.confirmDiscardEditTitle,
        confirmLabel: context.l10n.discard,
        destructive: true,
      );
      if (!ok || !mounted) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _discardEdit() async {
    if (_saving) return;
    if (_hasUnsavedChanges) {
      final ok = await showTermxConfirmSheet(
        context,
        title: context.l10n.confirmDiscardEditTitle,
        confirmLabel: context.l10n.discard,
        destructive: true,
      );
      if (!ok || !mounted) return;
    }
    if (mounted) setState(() => _editing = false);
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
    if (_saving || _truncated || _nonUtf8ReadOnly) return;
    if (!_hasUnsavedChanges) {
      setState(() => _editing = false);
      return;
    }
    setState(() => _saving = true);
    try {
      final text = _editor.text;
      final original = _bytes;
      final hadBom =
          original != null &&
          original.length >= 3 &&
          original[0] == 0xef &&
          original[1] == 0xbb &&
          original[2] == 0xbf;
      final bytes = Uint8List.fromList([
        if (hadBom) ...[0xef, 0xbb, 0xbf],
        ...utf8.encode(text),
      ]);
      await widget.onSaveEdited(widget.entry, bytes, expectedVersion: _version);
      if (!mounted) return;
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      final l10n = context.l10n;
      showTermxToast(
        context,
        error is SftpSafeReplaceUnavailable
            ? l10n.sftpSafeReplaceUnavailable
            : l10n.uploadFailed(widget.entry.name),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final entry = widget.entry;
    final mtime = entry.modifiedLabel(l10n);

    return PopScope(
      canPop: !_saving && !_editing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_requestClose());
      },
      child: TermxSheetFrame(
        title: entry.name,
        footer: _buildActions(l10n),
        titleLeading: FileGlyph(entry, size: 28),
        subtitle: entry.fullPath,
        closeEnabled: !_saving,
        onClose: () => unawaited(_requestClose()),
        trailing: _text != null && !_editing
            ? Tooltip(
                message: l10n.copy,
                child: TermxPressable(
                  pressedScale: 0.90,
                  child: Material(
                    color: palette.btnBg,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        TermxFeedback.tap(context);
                        Clipboard.setData(ClipboardData(text: _text!));
                        showTermxToast(context, l10n.copied);
                      },
                      child: SizedBox(
                        width: TermxSizes.touchMin,
                        height: TermxSizes.touchMin,
                        child: Icon(
                          Icons.content_copy_rounded,
                          size: TermxSizes.iconSm,
                          color: palette.ink2,
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: TermxSpacing.s15,
              runSpacing: TermxSpacing.s15,
              children: [
                _MetaChip(label: _kindLabel(entry.kind, l10n), mono: false),
                if (_currentSizeBytes > 0)
                  _MetaChip(label: formatFileSize(_currentSizeBytes)),
                if (entry.permissions.isNotEmpty)
                  _MetaChip(label: entry.permissions),
                if (mtime.isNotEmpty) _MetaChip(label: mtime),
                if (_nonUtf8ReadOnly)
                  _MetaChip(
                    label: l10n.previewNonUtf8ReadOnly,
                    mono: false,
                    warn: true,
                  ),
                if (_truncated)
                  _MetaChip(
                    label: l10n.previewTruncated(
                      formatFileSize(_bytes?.length ?? _textPreviewLimit),
                    ),
                    mono: false,
                  ),
              ],
            ),
            if (entry.kind != SftpEntryKind.archive) ...[
              const SizedBox(height: TermxSpacing.stackGap),
              AnimatedSwitcher(
                duration: TermxMotion.fast,
                switchInCurve: TermxMotion.ease,
                switchOutCurve: TermxMotion.ease,
                child: KeyedSubtree(
                  key: ValueKey('${_loading}_${_loadFailed}_$_editing'),
                  child: _buildPreviewBody(palette, l10n),
                ),
              ),
            ],
            if (_saving) ...[
              ClipRRect(
                borderRadius: TermxRadius.brPill,
                child: LinearProgressIndicator(
                  color: palette.accent,
                  backgroundColor: palette.chipBg,
                ),
              ),
              const SizedBox(height: TermxSpacing.stackGap),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewBody(TermxPalette palette, TermxL10n l10n) {
    if (widget.entry.isSpecialFile) {
      return _buildNoticeBox(palette, l10n.previewSpecialFileHint);
    }
    if (_loading) {
      return Container(
        height: TermxSizes.emptyBoxH,
        decoration: BoxDecoration(
          color: palette.sheetInput,
          borderRadius: TermxRadius.brMd,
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
          borderRadius: TermxRadius.brMd,
          border: palette.hairlineBorder,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                l10n.previewLoadFailed,
                style: TermxTypography.sub(palette.danger),
              ),
            ),
            const SizedBox(width: TermxSpacing.s2),
            TermxPressable(
              pressedScale: 0.93,
              child: Material(
                color: palette.accentSoft,
                borderRadius: TermxRadius.brPill,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    TermxFeedback.tap(context);
                    _loadContent();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: TermxSpacing.s3,
                      vertical: TermxSpacing.s15,
                    ),
                    child: Text(
                      l10n.retry,
                      style: TermxTypography.sub(
                        palette.accent,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (widget.entry.kind == SftpEntryKind.image) {
      if (_imageTooLarge || _truncated) {
        return _buildNoticeBox(palette, l10n.previewImageTooLarge);
      }
      final bytes = _bytes;
      final dpr = MediaQuery.devicePixelRatioOf(context);
      return Container(
        padding: TermxSpacing.cardPadding,
        decoration: BoxDecoration(
          color: palette.sheetInput,
          borderRadius: TermxRadius.brMd,
          border: palette.hairlineBorder,
        ),
        child: bytes == null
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
                  cacheHeight: (TermxSizes.imagePreviewH * dpr).round(),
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

    if (_isBinary) {
      return _buildNoticeBox(palette, l10n.previewBinaryHint);
    }

    if (_text != null) {
      if (_editing) {
        return Container(
          padding: TermxSpacing.compactCardPadding,
          decoration: BoxDecoration(
            color: palette.sheetInput,
            borderRadius: TermxRadius.brMd,
            border: Border.all(color: palette.hairline),
          ),
          child: TextField(
            controller: _editor,
            readOnly: _saving,
            maxLines: 14,
            minLines: 8,
            autocorrect: false,
            enableSuggestions: false,
            smartQuotesType: SmartQuotesType.disabled,
            smartDashesType: SmartDashesType.disabled,
            keyboardAppearance: palette.brightness,
            cursorColor: palette.accent,
            style: TermxTypography.mono(
              fontSize: 13,
              height: TermxTypography.lhProse,
              color: palette.ink,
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
      final clipped = lines.length > _maxPreviewLines;
      final previewLines = clipped ? lines.sublist(0, _maxPreviewLines) : lines;
      final gutterWidth = previewLines.length.toString().length.clamp(2, 5);
      final gutterText = [
        for (var i = 0; i < previewLines.length; i++)
          (i + 1).toString().padLeft(gutterWidth),
      ].join('\n');
      final codeText = previewLines.join('\n');

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            constraints: const BoxConstraints(
              maxHeight: TermxSizes.previewMaxH,
            ),
            decoration: BoxDecoration(
              color: palette.sheetInput,
              borderRadius: TermxRadius.brMd,
              border: Border.all(color: palette.hairline),
            ),
            child: SingleChildScrollView(
              padding: TermxSpacing.compactCardPadding,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Text(
                      gutterText,
                      style: TermxTypography.mono(
                        fontSize: 13,
                        height: TermxTypography.lhProse,
                        color: palette.ink3,
                        tabular: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: TermxSpacing.s3),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SelectableText(
                        codeText,
                        style: TermxTypography.mono(
                          fontSize: 13,
                          height: TermxTypography.lhProse,
                          color: palette.ink,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (clipped) ...[
            const SizedBox(height: TermxSpacing.s15),
            Text(
              l10n.previewLinesTruncated(previewLines.length, lines.length),
              style: TermxTypography.meta(palette.ink3),
            ),
          ],
        ],
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildNoticeBox(TermxPalette palette, String text) => Container(
    padding: TermxSpacing.cardPadding,
    decoration: BoxDecoration(
      color: palette.sheetInput,
      borderRadius: TermxRadius.brMd,
      border: palette.hairlineBorder,
    ),
    child: Text(text, style: TermxTypography.sub(palette.ink2)),
  );

  Widget _buildActions(TermxL10n l10n) {
    final entry = widget.entry;
    if (entry.isSpecialFile) {
      return TermxSecondaryButton(
        label: l10n.close,
        onPressed: () => Navigator.pop(context),
      );
    }
    if (_editing) {
      return Row(
        children: [
          Expanded(
            child: TermxSecondaryButton(
              label: l10n.discard,
              onPressed: _saving ? null : () => unawaited(_discardEdit()),
            ),
          ),
          const SizedBox(width: TermxSpacing.itemGap),
          Expanded(
            child: TermxPrimaryButton(
              label: l10n.saveAndUpload,
              onPressed: _saving ? null : _saveEdit,
            ),
          ),
        ],
      );
    }

    final canEdit =
        !_truncated &&
        !_nonUtf8ReadOnly &&
        !entry.isSymlink &&
        _text != null &&
        (entry.kind == SftpEntryKind.code || entry.kind == SftpEntryKind.file);
    final canTail =
        entry.kind == SftpEntryKind.log &&
        !_isBinary &&
        widget.onTailInTerminal != null;

    if (!canEdit && !canTail) {
      return TermxPrimaryButton(
        label: l10n.downloadLocal,
        onPressed: () {
          Navigator.pop(context);
          unawaited(widget.onDownload(entry));
        },
      );
    }

    return Row(
      children: [
        Expanded(
          child: TermxSecondaryButton(
            label: l10n.downloadLocal,
            onPressed: () {
              Navigator.pop(context);
              unawaited(widget.onDownload(entry));
            },
          ),
        ),
        const SizedBox(width: TermxSpacing.itemGap),
        Expanded(
          child: TermxPrimaryButton(
            label: canEdit ? l10n.edit : l10n.tailInTerminal,
            onPressed: () {
              if (canEdit) {
                _editor.text = _text!;
                setState(() => _editing = true);
              } else {
                Navigator.pop(context);
                widget.onTailInTerminal!(entry);
              }
            },
          ),
        ),
      ],
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label, this.mono = true, this.warn = false});

  final String label;
  final bool mono;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final fg = warn ? palette.warn : palette.ink2;
    return Container(
      padding: TermxSpacing.chipPadding,
      decoration: BoxDecoration(
        color: warn ? palette.warnSoft : palette.card,
        borderRadius: TermxRadius.brXs,
      ),
      child: Text(
        label,
        style: mono
            ? TermxTypography.mono(
                fontSize: TermxTypography.metaSize,
                color: fg,
              )
            : TermxTypography.meta(
                fg,
                weight: warn ? FontWeight.w600 : FontWeight.w500,
              ),
      ),
    );
  }
}
