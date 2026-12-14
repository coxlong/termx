import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/termx_l10n.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import 'document_editor.dart';
import 'file_scaffold.dart';
import 'sftp_service.dart';

Future<void> openSftpFile(
  BuildContext context, {
  required SftpEntry entry,
  required String hostName,
  required SftpBackend backend,
  required Future<void> Function(SftpEntry entry) onDownload,
  required Future<void> Function(
    SftpEntry entry,
    Uint8List bytes, {
    SftpFileVersion? expectedVersion,
  })
  onSaveEdited,
  void Function(SftpEntry entry)? onFollowLog,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    builder: (_) => _FilePage(
      entry: entry,
      hostName: hostName,
      backend: backend,
      onDownload: onDownload,
      onSaveEdited: onSaveEdited,
      onFollowLog: onFollowLog,
    ),
  ),
);

enum _Action { download, copy, path }

class _FilePage extends StatefulWidget {
  const _FilePage({
    required this.entry,
    required this.hostName,
    required this.backend,
    required this.onDownload,
    required this.onSaveEdited,
    this.onFollowLog,
  });

  final SftpEntry entry;
  final String hostName;
  final SftpBackend backend;
  final Future<void> Function(SftpEntry entry) onDownload;
  final Future<void> Function(
    SftpEntry entry,
    Uint8List bytes, {
    SftpFileVersion? expectedVersion,
  })
  onSaveEdited;
  final void Function(SftpEntry entry)? onFollowLog;

  @override
  State<_FilePage> createState() => _FilePageState();
}

class _FilePageState extends State<_FilePage> {
  static const int _textPreviewLimit = 512 * 1024;
  static const int _imagePreviewLimit = 8 * 1024 * 1024;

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
  final _editor = DocumentController();
  bool _searching = false;
  bool _hasQuery = false;
  List<TextRange> _matches = const [];
  int _current = 0;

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
        if (res.bytes.contains(0)) {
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
        if (text != null) _editor.text = text;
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

  bool get _hasUnsavedChanges => _editing && _editor.text != (_text ?? '');

  Future<void> _back() async {
    if (_saving) return;
    if (_searching) {
      _editor.highlight(null);
      setState(() {
        _searching = false;
        _hasQuery = false;
        _matches = const [];
      });
      return;
    }
    if (!_editing) {
      Navigator.pop(context);
      return;
    }
    if (_hasUnsavedChanges) {
      final ok = await showTermxConfirmSheet(
        context,
        title: context.l10n.confirmDiscardEditTitle,
        confirmLabel: context.l10n.discard,
        destructive: true,
      );
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    if (_hasUnsavedChanges) _editor.text = _text!;
    setState(() => _editing = false);
  }

  void _find(String query) {
    _hasQuery = query.isNotEmpty;
    _matches = query.isEmpty
        ? const []
        : RegExp(RegExp.escape(query), caseSensitive: false)
              .allMatches(_text!)
              .map((m) => TextRange(start: m.start, end: m.end))
              .toList();
    _move(0);
  }

  void _move(int step) {
    setState(
      () => _current = step == 0 || _matches.isEmpty
          ? 0
          : (_current + step) % _matches.length,
    );
    _editor.highlight(_matches.isEmpty ? null : _matches[_current]);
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
    if (_saving || !_canEdit || !_editing) return;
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

  bool get _canEdit =>
      !_truncated &&
      !_nonUtf8ReadOnly &&
      !widget.entry.isSymlink &&
      _text != null &&
      (widget.entry.kind == SftpEntryKind.code ||
          widget.entry.kind == SftpEntryKind.file);

  bool get _canFollow =>
      widget.entry.kind == SftpEntryKind.log &&
      !_isBinary &&
      !widget.entry.isSpecialFile &&
      widget.onFollowLog != null;

  void _download() {
    Navigator.pop(context);
    unawaited(widget.onDownload(widget.entry));
  }

  Future<void> _select(_Action action) async {
    if (action == _Action.download) {
      _download();
      return;
    }
    final path = action == _Action.path;
    await copyTermxText(
      context,
      path ? widget.entry.fullPath : _text!,
      success: path ? context.l10n.pathCopied : null,
    );
  }

  Widget _menu(TermxPalette p, TermxL10n l10n, bool directDownload) {
    final entry = widget.entry;
    final details = [
      _kindLabel(entry.kind, l10n),
      if (!entry.isSpecialFile) formatFileSize(_currentSizeBytes),
      entry.modifiedLabel(l10n),
    ].where((s) => s.isNotEmpty).join(' · ');
    PopupMenuItem<_Action> item(_Action action, IconData icon, String label) =>
        PopupMenuItem(
          value: action,
          child: Row(
            children: [
              Icon(icon, color: p.ink2, size: 19),
              const SizedBox(width: 12),
              Flexible(child: Text(label)),
            ],
          ),
        );
    return PopupMenuButton<_Action>(
      tooltip: l10n.swipeMore,
      icon: const Icon(Icons.more_horiz_rounded),
      onSelected: _select,
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.fullPath, style: TermxTypography.mono(color: p.ink)),
                const SizedBox(height: 5),
                Text(details, style: TermxTypography.caption(p.ink3)),
                if (entry.permissions.isNotEmpty)
                  Text(
                    entry.permissions,
                    style: TermxTypography.mono(color: p.ink3),
                  ),
              ],
            ),
          ),
        ),
        const PopupMenuDivider(),
        if (!entry.isSpecialFile && !directDownload)
          item(_Action.download, Icons.download_rounded, l10n.downloadLocal),
        if (_text != null && _text!.isNotEmpty)
          item(_Action.copy, Icons.content_copy_rounded, l10n.copyContent),
        item(_Action.path, Icons.link_rounded, l10n.copyPath),
      ],
    );
  }

  Widget _search(TermxPalette p, TermxL10n l10n) {
    final found = _matches.isNotEmpty;
    return Row(
      children: [
        Expanded(
          child: TextField(
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            smartQuotesType: SmartQuotesType.disabled,
            smartDashesType: SmartDashesType.disabled,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: l10n.findInFile,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.only(right: 10),
            ),
            onChanged: _find,
            onSubmitted: (_) {
              if (found) _move(1);
            },
          ),
        ),
        if (_hasQuery)
          Semantics(
            liveRegion: true,
            child: Text(
              '${found ? _current + 1 : 0}/${_matches.length}',
              style: TermxTypography.mono(color: found ? p.ink2 : p.danger),
            ),
          ),
        IconButton(
          tooltip: l10n.previousMatch,
          icon: const Icon(Icons.keyboard_arrow_up_rounded),
          onPressed: found ? () => _move(-1) : null,
        ),
        IconButton(
          tooltip: l10n.nextMatch,
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          onPressed: found ? () => _move(1) : null,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = TermxPalette.of(context);
    final l10n = context.l10n;
    final entry = widget.entry;
    final image = entry.kind == SftpEntryKind.image;
    final unavailable =
        _isBinary ||
        entry.kind == SftpEntryKind.archive ||
        (image && (_imageTooLarge || _truncated));
    final readOnlyMessage = [
      if (_truncated && !image)
        l10n.previewTruncated(
          formatFileSize(_bytes?.length ?? _textPreviewLimit),
        ),
      if (_nonUtf8ReadOnly) l10n.previewNonUtf8ReadOnly,
      if (entry.isSymlink && _text != null) l10n.previewSymlinkReadOnly,
    ].join(' · ');
    final compact =
        MediaQuery.sizeOf(context).width < 350 ||
        MediaQuery.textScalerOf(context).scale(14) > 17;
    final actionLabel = _canEdit ? l10n.edit : l10n.tailInTerminal;
    void primaryAction() {
      if (_canEdit) {
        setState(() => _editing = true);
        _editor.startEditing();
      } else {
        widget.onFollowLog!(entry);
      }
    }

    final subtitle = [
      if (_editing) l10n.editing,
      widget.hostName,
      parentRemotePath(entry.fullPath),
    ].join(' · ');
    return PopScope(
      canPop: !_editing && !_searching && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_back());
      },
      child: FileScaffold(
        title: entry.name,
        hasDraft: () => _hasUnsavedChanges,
        saving: () => _saving,
        subtitle: subtitle,
        onBack: _back,
        search: _searching ? _search(p, l10n) : null,
        actions: [
          if (_editing)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ListenableBuilder(
                listenable: _editor,
                builder: (context, _) => TextButton(
                  onPressed: _saving || !_hasUnsavedChanges ? null : _saveEdit,
                  child: Text(
                    compact && l10n.isEnglish ? l10n.save : l10n.saveAndUpload,
                    style: TermxTypography.body(
                      _saving || !_hasUnsavedChanges ? p.ink3 : p.accent,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            )
          else ...[
            if (_text != null && _text!.isNotEmpty)
              IconButton(
                tooltip: l10n.findInFile,
                icon: const Icon(Icons.search_rounded),
                onPressed: () => setState(() => _searching = true),
              ),
            if (_canEdit || _canFollow)
              compact
                  ? IconButton(
                      tooltip: actionLabel,
                      icon: Icon(
                        _canEdit
                            ? Icons.edit_outlined
                            : Icons.play_circle_outline_rounded,
                        color: p.accent,
                      ),
                      onPressed: primaryAction,
                    )
                  : TextButton(
                      onPressed: primaryAction,
                      child: Text(
                        actionLabel,
                        style: TermxTypography.body(
                          p.accent,
                          weight: FontWeight.w600,
                        ),
                      ),
                    )
            else if (image && !unavailable && !entry.isSpecialFile)
              IconButton(
                tooltip: l10n.downloadLocal,
                icon: const Icon(Icons.download_rounded),
                onPressed: _download,
              ),
            _menu(p, l10n, unavailable || image),
          ],
        ],
        notice: readOnlyMessage,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_saving) const LinearProgressIndicator(minHeight: 2),
            Expanded(child: _content(p, l10n)),
          ],
        ),
      ),
    );
  }

  Widget _content(TermxPalette p, TermxL10n l10n) {
    Widget centered(Widget child) => Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: child,
      ),
    );
    Widget notice(String message, IconData icon, {bool download = true}) =>
        centered(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 38, color: p.ink3),
              const SizedBox(height: 14),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TermxTypography.body(p.ink2),
              ),
              if (download) ...[
                const SizedBox(height: 18),
                SizedBox(
                  width: 180,
                  child: TermxPrimaryButton(
                    label: l10n.downloadLocal,
                    icon: Icons.download_rounded,
                    onPressed: _download,
                  ),
                ),
              ],
            ],
          ),
        );
    if (_loading) return centered(TermxListState(message: l10n.loading));
    if (_loadFailed) {
      return centered(
        TermxListState(
          icon: Icons.insert_drive_file_outlined,
          message: l10n.previewLoadFailed,
          onRetry: _loadContent,
        ),
      );
    }
    if (widget.entry.isSpecialFile) {
      return notice(
        l10n.previewSpecialFileHint,
        Icons.block_rounded,
        download: false,
      );
    }
    if (widget.entry.kind == SftpEntryKind.archive) {
      return notice(l10n.previewArchive, Icons.inventory_2_outlined);
    }
    if (_isBinary) return notice(l10n.previewBinaryHint, Icons.memory_rounded);
    if (widget.entry.kind == SftpEntryKind.image) {
      if (_imageTooLarge || _truncated) {
        return notice(l10n.previewImageTooLarge, Icons.image_outlined);
      }
      return ColoredBox(
        color: p.bg,
        child: InteractiveViewer(
          maxScale: 6,
          child: Image(
            image: previewImage(_bytes!),
            fit: BoxFit.scaleDown,
            errorBuilder: (_, _, _) => centered(
              Text(
                l10n.previewImageFailed,
                style: TermxTypography.body(p.ink3),
              ),
            ),
          ),
        ),
      );
    }
    if (_text == '' && !_editing) {
      return centered(
        Text(l10n.previewEmpty, style: TermxTypography.body(p.ink3)),
      );
    }
    return DocumentEditor(controller: _editor, editable: _editing && !_saving);
  }
}

ImageProvider previewImage(Uint8List bytes) => ResizeImage(
  MemoryImage(bytes),
  width: 2048,
  height: 2048,
  policy: ResizeImagePolicy.fit,
);
