import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../host_store.dart';
import '../l10n/termx_l10n.dart';
import '../ssh_connection.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import 'file_preview_sheet.dart';
import 'sftp_service.dart';

enum _SftpCreateChoice { uploadLocal, newFolder, newFile }

enum _SftpItemAction { download, rename, copyPath, delete }

/// Full-Screen Depth-Slide SFTP Workspace: unified list (folders -> files),
/// hidden dotfiles toggle (default OFF), native upload/download, rename/delete.
class SftpPane extends StatefulWidget {
  const SftpPane({
    super.key,
    required this.host,
    required this.isConnected,
    required this.getLease,
    required this.onBackToTerminal,
    this.onReconnect,
    this.onTailInTerminal,
    this.backendOverride,
    this.pickLocalFileOverride,
    this.saveDownloadedFileOverride,
  });

  final HostProfile host;
  final bool isConnected;
  final SshClientLease? Function() getLease;
  final VoidCallback onBackToTerminal;
  final VoidCallback? onReconnect;
  final void Function(String remotePath)? onTailInTerminal;
  final SftpBackend? backendOverride;
  final Future<PickedLocalFile?> Function()? pickLocalFileOverride;
  final Future<String> Function(File tempFile, String fileName)?
  saveDownloadedFileOverride;

  @override
  State<SftpPane> createState() => SftpPaneState();
}

class SftpPaneState extends State<SftpPane> {
  SftpBackend? _backend;
  SshClientLease? _boundLease;

  String _currentPath = '/';
  List<SftpEntry> _entries = const [];
  bool _loading = true;
  bool _notConnected = false;
  bool _loadError = false;

  bool _showHidden = false;
  SftpSortMode _sortMode = SftpSortMode.name;

  String? _xferLabel;
  double _xferProgress = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_initAndLoad());
  }

  @override
  void didUpdateWidget(covariant SftpPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.host.id != widget.host.id ||
        (!oldWidget.isConnected && widget.isConnected)) {
      unawaited(_initAndLoad(resetPath: oldWidget.host.id != widget.host.id));
    }
  }

  @override
  void dispose() {
    if (widget.backendOverride == null) unawaited(_backend?.close());
    super.dispose();
  }

  Future<SftpBackend?> _ensureBackend() async {
    if (widget.backendOverride != null) {
      return _backend = widget.backendOverride;
    }
    final lease = widget.getLease();
    if (lease == null || !lease.isAlive) return null;
    if (!identical(_boundLease, lease) || _backend == null) {
      await _backend?.close();
      _boundLease = lease;
      _backend = SshSftpBackend(lease);
    }
    return _backend;
  }

  Future<void> _initAndLoad({bool resetPath = true}) async {
    setState(() {
      _loading = true;
      _notConnected = false;
      _loadError = false;
    });
    final backend = await _ensureBackend();
    if (backend == null) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _entries = const [];
        _notConnected = true;
      });
      return;
    }
    try {
      final path = resetPath
          ? await backend.resolveInitialPath()
          : _currentPath;
      final list = await backend.listDirectory(path);
      if (!mounted) return;
      setState(() {
        _currentPath = normalizeRemotePath(path);
        _entries = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = true;
      });
    }
  }

  Future<void> _navigateTo(String path) async {
    final backend = await _ensureBackend();
    if (backend == null) {
      widget.onReconnect?.call();
      return;
    }
    final target = normalizeRemotePath(path);
    setState(() {
      _loading = true;
      _notConnected = false;
      _loadError = false;
    });
    try {
      final list = await backend.listDirectory(target);
      if (!mounted) return;
      setState(() {
        _currentPath = target;
        _entries = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      showTermxToast(context, context.l10n.sftpAccessDenied(target));
    }
  }

  Future<void> _downloadEntry(SftpEntry entry) async {
    final backend = await _ensureBackend();
    if (backend == null || !mounted) return;
    final l10n = context.l10n;
    setState(() {
      _xferLabel = l10n.downloading(entry.name);
      _xferProgress = 0.08;
    });
    final safeName = entry.name.replaceAll(RegExp(r'[/\\]'), '_');
    final tempFile = File(
      '${Directory.systemTemp.path}/termx_dl_${DateTime.now().microsecondsSinceEpoch}_$safeName',
    );
    try {
      await backend.downloadToFile(
        entry.fullPath,
        tempFile,
        onProgress: (p) {
          if (mounted) setState(() => _xferProgress = p);
        },
      );
      final saver =
          widget.saveDownloadedFileOverride ??
          DeviceFileTransfer.saveDownloadedFile;
      final location = await saver(tempFile, entry.name);
      if (!mounted) return;
      setState(() => _xferLabel = null);
      showTermxToast(context, l10n.downloaded(entry.name, location));
    } catch (_) {
      try {
        if (await tempFile.exists()) await tempFile.delete();
      } catch (_) {}
      if (!mounted) return;
      setState(() => _xferLabel = null);
      showTermxToast(context, l10n.downloadFailed(entry.name));
    }
  }

  Future<void> _uploadLocalFile() async {
    final backend = await _ensureBackend();
    if (backend == null || !mounted) return;
    final l10n = context.l10n;
    final picker =
        widget.pickLocalFileOverride ?? DeviceFileTransfer.pickLocalFile;
    final picked = await picker();
    if (picked == null || !mounted) return;
    final remotePath = joinRemotePath(_currentPath, picked.name);
    setState(() {
      _xferLabel = l10n.uploading(picked.name);
      _xferProgress = 0.08;
    });
    try {
      await backend.uploadFromFile(
        picked.file,
        remotePath,
        onProgress: (p) {
          if (mounted) setState(() => _xferProgress = p);
        },
      );
      if (!mounted) return;
      setState(() => _xferLabel = null);
      showTermxToast(context, l10n.uploaded(picked.name));
      await _navigateTo(_currentPath);
    } catch (_) {
      if (!mounted) return;
      setState(() => _xferLabel = null);
      showTermxToast(context, l10n.uploadFailed(picked.name));
    } finally {
      if (widget.pickLocalFileOverride == null) {
        try {
          if (await picked.file.exists()) await picked.file.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _saveEditedEntry(SftpEntry entry, Uint8List bytes) async {
    final backend = await _ensureBackend();
    if (backend == null || !mounted) return;
    final l10n = context.l10n;
    setState(() {
      _xferLabel = l10n.uploading(entry.name);
      _xferProgress = 0.15;
    });
    try {
      await backend.writeFileBytes(
        entry.fullPath,
        bytes,
        onProgress: (p) {
          if (mounted) setState(() => _xferProgress = p);
        },
      );
      if (!mounted) return;
      setState(() => _xferLabel = null);
      showTermxToast(context, l10n.savedAndUploaded(entry.name));
      unawaited(_navigateTo(_currentPath));
    } catch (_) {
      if (mounted) setState(() => _xferLabel = null);
      rethrow;
    }
  }

  Future<void> _openCreateOrUploadMenu() async {
    final backend = await _ensureBackend();
    if (backend == null || !mounted) return;
    final l10n = context.l10n;
    final choice = await showTermxSheet<_SftpCreateChoice>(
      context,
      builder: (sheetCtx) => TermxSheetFrame(
        title: l10n.sftpCreateOrUpload,
        subtitle: _currentPath,
        child: TermxSettingsGroup(
          children: [
            TermxSettingsRow(
              label: l10n.uploadLocalFile,
              leading: Icon(
                Icons.upload_file_rounded,
                size: TermxSizes.iconMd,
                color: TermxPalette.of(sheetCtx).accent,
              ),
              onTap: () =>
                  Navigator.pop(sheetCtx, _SftpCreateChoice.uploadLocal),
            ),
            TermxSettingsRow(
              label: l10n.newFolder,
              leading: Icon(
                Icons.create_new_folder_outlined,
                size: TermxSizes.iconMd,
                color: TermxPalette.of(sheetCtx).ink2,
              ),
              onTap: () => Navigator.pop(sheetCtx, _SftpCreateChoice.newFolder),
            ),
            TermxSettingsRow(
              label: l10n.newTextFile,
              leading: Icon(
                Icons.note_add_outlined,
                size: TermxSizes.iconMd,
                color: TermxPalette.of(sheetCtx).ink2,
              ),
              onTap: () => Navigator.pop(sheetCtx, _SftpCreateChoice.newFile),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == _SftpCreateChoice.uploadLocal) {
      await _uploadLocalFile();
      return;
    }
    await _promptCreateItem(isDir: choice == _SftpCreateChoice.newFolder);
  }

  Future<void> _promptCreateItem({required bool isDir}) async {
    final backend = await _ensureBackend();
    if (backend == null || !mounted) return;
    final l10n = context.l10n;
    final result = await showTermxSheet<({String name, String content})>(
      context,
      builder: (_) =>
          _CreateRemoteItemSheet(currentPath: _currentPath, isDir: isDir),
    );
    if (result == null || !mounted) return;
    final targetPath = joinRemotePath(_currentPath, result.name);
    if (isDir) {
      try {
        await backend.makeDirectory(targetPath);
        if (!mounted) return;
        showTermxToast(context, l10n.folderCreated(result.name));
        await _navigateTo(_currentPath);
      } catch (_) {
        if (mounted) {
          showTermxToast(context, l10n.folderCreateFailed(result.name));
        }
      }
      return;
    }
    setState(() {
      _xferLabel = l10n.uploading(result.name);
      _xferProgress = 0.2;
    });
    try {
      await backend.writeFileBytes(
        targetPath,
        Uint8List.fromList(utf8.encode(result.content)),
        onProgress: (p) {
          if (mounted) setState(() => _xferProgress = p);
        },
      );
      if (!mounted) return;
      setState(() => _xferLabel = null);
      showTermxToast(context, l10n.uploaded(result.name));
      await _navigateTo(_currentPath);
    } catch (_) {
      if (!mounted) return;
      setState(() => _xferLabel = null);
      showTermxToast(context, l10n.uploadFailed(result.name));
    }
  }

  Future<void> _showEntryActions(SftpEntry entry) async {
    final l10n = context.l10n;
    final action = await showTermxSheet<_SftpItemAction>(
      context,
      builder: (sheetCtx) => TermxSheetFrame(
        title: entry.name,
        subtitle: entry.fullPath,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TermxSettingsGroup(
              children: [
                if (!entry.isDirectory)
                  TermxSettingsRow(
                    label: l10n.download,
                    onTap: () =>
                        Navigator.pop(sheetCtx, _SftpItemAction.download),
                  ),
                TermxSettingsRow(
                  label: l10n.renameItem,
                  onTap: () => Navigator.pop(sheetCtx, _SftpItemAction.rename),
                ),
                TermxSettingsRow(
                  label: l10n.copyPath,
                  onTap: () =>
                      Navigator.pop(sheetCtx, _SftpItemAction.copyPath),
                ),
              ],
            ),
            const SizedBox(height: TermxSpacing.stackGap),
            TermxDangerSoftButton(
              label: l10n.delete,
              onPressed: () => Navigator.pop(sheetCtx, _SftpItemAction.delete),
            ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case _SftpItemAction.download:
        await _downloadEntry(entry);
      case _SftpItemAction.copyPath:
        await Clipboard.setData(ClipboardData(text: entry.fullPath));
        if (mounted) showTermxToast(context, l10n.pathCopied);
      case _SftpItemAction.rename:
        await _renameEntry(entry);
      case _SftpItemAction.delete:
        await _deleteEntry(entry);
    }
  }

  Future<void> _renameEntry(SftpEntry entry) async {
    final backend = await _ensureBackend();
    if (backend == null || !mounted) return;
    final l10n = context.l10n;
    final nextName = await showTermxSheet<String>(
      context,
      builder: (_) => _RenameItemSheet(initialName: entry.name),
    );
    if (nextName == null || nextName == entry.name || !mounted) return;
    final target = joinRemotePath(parentRemotePath(entry.fullPath), nextName);
    try {
      await backend.rename(entry.fullPath, target);
      if (!mounted) return;
      showTermxToast(context, l10n.renamed(nextName));
      await _navigateTo(_currentPath);
    } catch (_) {
      if (mounted) showTermxToast(context, l10n.renameFailed(entry.name));
    }
  }

  Future<void> _deleteEntry(SftpEntry entry) async {
    final backend = await _ensureBackend();
    if (backend == null || !mounted) return;
    final l10n = context.l10n;
    final ok = await showTermxConfirmSheet(
      context,
      title: l10n.confirmDeleteItem(entry.name),
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await backend.remove(entry.fullPath, isDirectory: entry.isDirectory);
      if (!mounted) return;
      showTermxToast(context, l10n.deleted(entry.name));
      await _navigateTo(_currentPath);
    } catch (_) {
      if (mounted) showTermxToast(context, l10n.deleteFailed(entry.name));
    }
  }

  void _openEntry(SftpEntry entry) {
    if (entry.isDirectory) {
      unawaited(_navigateTo(entry.fullPath));
      return;
    }
    final backend = _backend;
    if (backend == null) return;
    unawaited(
      showSftpFilePreviewSheet(
        context,
        entry: entry,
        backend: backend,
        onDownload: _downloadEntry,
        onSaveEdited: _saveEditedEntry,
        onTailInTerminal: widget.onTailInTerminal == null
            ? null
            : (e) => widget.onTailInTerminal!(e.fullPath),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final visible = sortAndFilterSftpEntries(
      _entries,
      showHidden: _showHidden,
      sortMode: _sortMode,
    );

    return TermxCanvasBackground(
      child: SafeArea(
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildTopBar(palette),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () => _navigateTo(_currentPath),
                    color: palette.accent,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: TermxSpacing.paneScrollPadding,
                      children: [
                        _buildPathBar(palette),
                        const SizedBox(height: TermxSpacing.stackGap),
                        _buildUtilityBar(palette, visible.length),
                        const SizedBox(height: TermxSpacing.stackGap),
                        _buildFileSheet(palette, visible),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_xferLabel != null)
              Positioned(
                left: TermxSpacing.pagePx,
                right: TermxSpacing.pagePx,
                bottom: TermxSpacing.s4,
                child: _TransferPill(
                  label: _xferLabel!,
                  progress: _xferProgress,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(TermxPalette palette) {
    final l10n = context.l10n;
    return Container(
      height: TermxSizes.topBar,
      padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s2),
      child: Row(
        children: [
          Tooltip(
            message: l10n.backToTerminal,
            child: InkWell(
              onTap: widget.onBackToTerminal,
              borderRadius: TermxRadius.brPill,
              child: SizedBox(
                width: TermxSizes.circleBtn,
                height: TermxSizes.circleBtn,
                child: Icon(
                  Icons.chevron_left_rounded,
                  size: TermxSizes.iconLg,
                  color: palette.ink,
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Container(
                height: TermxSizes.ctrl,
                padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s3),
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: TermxRadius.brPill,
                  border: palette.cardBorder,
                  boxShadow: palette.cardShadow,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TermxLiveDot(
                      tone: widget.isConnected
                          ? TermxDotTone.live
                          : TermxDotTone.warn,
                      size: TermxSizes.dotSm,
                    ),
                    const SizedBox(width: TermxSpacing.s15),
                    Flexible(
                      child: Text(
                        widget.host.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.sub(
                          palette.ink,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: TermxSpacing.s15,
                      ),
                      child: Text(
                        '/',
                        style: TermxTypography.meta(
                          palette.ink3.withValues(alpha: TermxOpacity.subtle),
                        ),
                      ),
                    ),
                    Text(
                      'sftp',
                      style: TermxTypography.mono(
                        fontWeight: FontWeight.w600,
                        color: palette.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Tooltip(
            message: l10n.sftpCreateOrUpload,
            child: Material(
              color: palette.accentSoft,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _notConnected ? null : _openCreateOrUploadMenu,
                child: SizedBox(
                  width: TermxSizes.compactBtn,
                  height: TermxSizes.compactBtn,
                  child: Icon(
                    Icons.add_rounded,
                    size: TermxSizes.iconMd,
                    color: palette.accent,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPathBar(TermxPalette palette) {
    final crumbs = buildBreadcrumbs(_currentPath);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: TermxSpacing.s35,
        vertical: TermxSpacing.s25,
      ),
      decoration: BoxDecoration(
        gradient: palette.heroGradient,
        borderRadius: TermxRadius.brLg,
        border: Border.all(color: palette.heroRing),
        boxShadow: palette.heroShadow,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        reverse: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${widget.host.username}@${widget.host.name}',
              style: TermxTypography.mono(
                fontWeight: FontWeight.w500,
                color: palette.heroUser,
              ),
            ),
            Text(':', style: TermxTypography.mono(color: palette.heroMuted)),
            for (var i = 0; i < crumbs.length; i++) ...[
              if (i > 1)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TermxSpacing.s05,
                  ),
                  child: Text(
                    '/',
                    style: TermxTypography.mono(
                      fontSize: TermxTypography.metaSize,
                      color: palette.heroMuted.withValues(
                        alpha: TermxOpacity.disabled,
                      ),
                    ),
                  ),
                ),
              _PathCrumb(
                label: crumbs[i].label,
                isCurrent: i == crumbs.length - 1,
                onTap: () => _navigateTo(crumbs[i].path),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUtilityBar(TermxPalette palette, int visibleCount) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s1),
      child: Row(
        children: [
          Text(
            l10n.sftpItemCount(visibleCount),
            style: TermxTypography.caption(palette.ink3),
          ),
          const Spacer(),
          Tooltip(
            message: l10n.toggleHiddenFiles,
            child: Material(
              color: _showHidden ? palette.accentSoft : palette.chipBg,
              borderRadius: TermxRadius.brPill,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => setState(() => _showHidden = !_showHidden),
                child: SizedBox(
                  width: TermxSizes.compactBtn,
                  height: TermxSizes.chip,
                  child: Icon(
                    _showHidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: TermxSizes.iconSm,
                    color: _showHidden ? palette.accent : palette.ink2,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: TermxSpacing.s15),
          Material(
            color: palette.chipBg,
            borderRadius: TermxRadius.brPill,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => setState(() {
                _sortMode = _sortMode == SftpSortMode.name
                    ? SftpSortMode.size
                    : SftpSortMode.name;
              }),
              child: Container(
                height: TermxSizes.chip,
                padding: const EdgeInsets.symmetric(
                  horizontal: TermxSpacing.s25,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.swap_vert_rounded,
                      size: TermxSizes.iconXs,
                      color: palette.ink2,
                    ),
                    const SizedBox(width: TermxSpacing.s1),
                    Text(
                      _sortMode == SftpSortMode.name
                          ? l10n.sortByName
                          : l10n.sortBySize,
                      style: TermxTypography.caption(palette.ink2),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFileSheet(TermxPalette palette, List<SftpEntry> visible) {
    final l10n = context.l10n;
    if (_loading) {
      return TermxCard(
        child: SizedBox(
          height: TermxSizes.emptyBoxH,
          child: Center(
            child: SizedBox(
              width: TermxSizes.spinnerSm,
              height: TermxSizes.spinnerSm,
              child: CircularProgressIndicator(
                strokeWidth: TermxSizes.spinnerStroke,
                color: palette.accent,
              ),
            ),
          ),
        ),
      );
    }

    if (_notConnected || _loadError) {
      return TermxCard(
        padding: TermxSpacing.cardPadding,
        child: Column(
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: TermxSizes.iconLg,
              color: palette.ink3,
            ),
            const SizedBox(height: TermxSpacing.s2),
            Text(
              _notConnected ? l10n.sftpNotConnected : l10n.sftpLoadFailed,
              textAlign: TextAlign.center,
              style: TermxTypography.sub(palette.ink2),
            ),
            const SizedBox(height: TermxSpacing.s3),
            TermxSecondaryButton(
              label: _notConnected && widget.onReconnect != null
                  ? l10n.reconnect
                  : l10n.retry,
              height: TermxSizes.circleBtn,
              onPressed: () {
                if (_notConnected && widget.onReconnect != null) {
                  widget.onReconnect!();
                } else {
                  unawaited(_initAndLoad(resetPath: false));
                }
              },
            ),
          ],
        ),
      );
    }

    final rows = <Widget>[];
    if (_currentPath != '/') {
      rows.add(
        _FileRow(
          entry: SftpEntry(
            name: '..',
            fullPath: parentRemotePath(_currentPath),
            kind: SftpEntryKind.dir,
            sizeBytes: 0,
            permissions: '',
          ),
          isParentRow: true,
          onTap: () => _navigateTo(parentRemotePath(_currentPath)),
        ),
      );
    }

    for (final entry in visible) {
      rows.add(
        _FileRow(
          entry: entry,
          onTap: () => _openEntry(entry),
          onLongPress: () => _showEntryActions(entry),
          onMore: () => _showEntryActions(entry),
          onDownload: entry.isDirectory ? null : () => _downloadEntry(entry),
        ),
      );
    }

    if (rows.isEmpty) {
      return TermxCard(
        padding: const EdgeInsets.symmetric(
          horizontal: TermxSpacing.cardP,
          vertical: TermxSpacing.s6,
        ),
        child: Center(
          child: Text(
            l10n.sftpEmptyDir,
            style: TermxTypography.sub(palette.ink3),
          ),
        ),
      );
    }

    return TermxCard(
      padding: const EdgeInsets.symmetric(
        horizontal: TermxSpacing.cardP,
        vertical: TermxSpacing.s1,
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.only(
                  left: TermxSizes.compactBtn + TermxSpacing.s3,
                ),
                child: Divider(height: 1, thickness: 1, color: palette.hairline),
              ),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _PathCrumb extends StatelessWidget {
  const _PathCrumb({
    required this.label,
    required this.isCurrent,
    required this.onTap,
  });

  final String label;
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: TermxRadius.brPill,
      child: Container(
        height: TermxSpacing.s6,
        padding: EdgeInsets.symmetric(
          horizontal: isCurrent ? TermxSpacing.s25 : TermxSpacing.s15,
        ),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isCurrent ? palette.heroGlassPill : Colors.transparent,
          borderRadius: TermxRadius.brPill,
        ),
        child: Text(
          label,
          style: TermxTypography.mono(
            fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w400,
            color: isCurrent ? palette.heroInk : palette.heroMuted,
          ),
        ),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.entry,
    required this.onTap,
    this.isParentRow = false,
    this.onDownload,
    this.onLongPress,
    this.onMore,
  });

  final SftpEntry entry;
  final VoidCallback onTap;
  final bool isParentRow;
  final VoidCallback? onDownload;
  final VoidCallback? onLongPress;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final (icon, iconBg, iconFg) = _visualFor(entry.kind, palette);
    final mtime = entry.modifiedLabel(l10n);
    final metaLine = isParentRow
        ? null
        : [
            if (entry.permissions.isNotEmpty) entry.permissions,
            if (mtime.isNotEmpty) mtime,
          ].join(' · ');

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: TermxSizes.fileRow),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: TermxSpacing.s2),
          child: Row(
            children: [
              Container(
                width: TermxSizes.compactBtn,
                height: TermxSizes.compactBtn,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: TermxRadius.brXs,
                ),
                child: Icon(icon, size: TermxSizes.iconSm, color: iconFg),
              ),
              const SizedBox(width: TermxSpacing.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      entry.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TermxTypography.mono(
                        fontSize: TermxTypography.subSize,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                    if (metaLine != null && metaLine.isNotEmpty) ...[
                      const SizedBox(height: TermxSpacing.s05),
                      Text(
                        metaLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.mono(
                          fontSize: TermxTypography.metaSize,
                          color: palette.ink3,
                          tabular: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: TermxSpacing.s15),
              if (entry.isDirectory)
                Icon(
                  Icons.chevron_right_rounded,
                  size: TermxSizes.iconMd,
                  color: palette.ink3.withValues(alpha: TermxOpacity.muted),
                )
              else ...[
                Text(
                  entry.sizeLabel,
                  style: TermxTypography.mono(
                    fontSize: TermxTypography.metaSize,
                    color: palette.ink3,
                    tabular: true,
                  ),
                ),
                if (onDownload != null) ...[
                  const SizedBox(width: TermxSpacing.s1),
                  InkWell(
                    onTap: onDownload,
                    borderRadius: TermxRadius.brPill,
                    child: SizedBox(
                      width: TermxSizes.chip,
                      height: TermxSizes.chip,
                      child: Icon(
                        Icons.download_rounded,
                        size: TermxSizes.iconSm,
                        color: palette.ink2,
                      ),
                    ),
                  ),
                ],
              ],
              if (onMore != null)
                InkWell(
                  onTap: onMore,
                  borderRadius: TermxRadius.brPill,
                  child: SizedBox(
                    width: TermxSizes.chip,
                    height: TermxSizes.chip,
                    child: Icon(
                      Icons.more_horiz_rounded,
                      size: TermxSizes.iconMd,
                      color: palette.ink3,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  (IconData, Color, Color) _visualFor(SftpEntryKind kind, TermxPalette p) =>
      switch (kind) {
        SftpEntryKind.dir => (
          isParentRow
              ? Icons.subdirectory_arrow_left_rounded
              : Icons.folder_outlined,
          p.accentSoft,
          p.accent,
        ),
        SftpEntryKind.code => (Icons.code_rounded, p.accentSoft, p.accent),
        SftpEntryKind.log => (Icons.description_outlined, p.liveSoft, p.okInk),
        SftpEntryKind.image => (Icons.image_outlined, p.warnSoft, p.warn),
        SftpEntryKind.archive => (
          Icons.inventory_2_outlined,
          p.chipBg,
          p.ink2,
        ),
        SftpEntryKind.file => (
          Icons.insert_drive_file_outlined,
          p.chipBg,
          p.ink2,
        ),
      };
}

class _TransferPill extends StatelessWidget {
  const _TransferPill({required this.label, required this.progress});

  final String label;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final pct = (progress.clamp(0.0, 1.0) * 100).round();
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: TermxSpacing.s4,
        vertical: TermxSpacing.s3,
      ),
      decoration: BoxDecoration(
        color: palette.sheetGroup,
        borderRadius: TermxRadius.brLg,
        border: palette.cardBorder,
        boxShadow: palette.floatShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TermxTypography.mono(
                    fontSize: TermxTypography.subSize,
                    fontWeight: FontWeight.w600,
                    color: palette.ink,
                  ),
                ),
              ),
              Text(
                '$pct%',
                style: TermxTypography.mono(
                  fontSize: TermxTypography.subSize,
                  fontWeight: FontWeight.w600,
                  color: palette.accent,
                  tabular: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: TermxSpacing.s2),
          ClipRRect(
            borderRadius: TermxRadius.brPill,
            child: Container(
              height: TermxSizes.progressTrackH,
              color: palette.chipBg,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: progress.clamp(0.04, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: palette.accentGradient,
                    borderRadius: TermxRadius.brPill,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CreateRemoteItemSheet extends StatefulWidget {
  const _CreateRemoteItemSheet({
    required this.currentPath,
    required this.isDir,
  });

  final String currentPath;
  final bool isDir;

  @override
  State<_CreateRemoteItemSheet> createState() => _CreateRemoteItemSheetState();
}

class _CreateRemoteItemSheetState extends State<_CreateRemoteItemSheet> {
  final _name = TextEditingController();
  final _content = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _content.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty || name.contains('/') || name == '.' || name == '..') {
      setState(() => _error = context.l10n.invalidName);
      return;
    }
    Navigator.pop(context, (name: name, content: _content.text));
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    return TermxSheetFrame(
      title: widget.isDir ? l10n.newFolder : l10n.newTextFile,
      subtitle: widget.currentPath,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            style: TermxTypography.mono(
              fontSize: TermxTypography.bodySize,
              color: palette.ink,
            ),
            decoration: InputDecoration(
              labelText: widget.isDir ? l10n.folderName : l10n.fileName,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          if (!widget.isDir) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            TextField(
              controller: _content,
              minLines: 4,
              maxLines: 8,
              style: TermxTypography.mono(color: palette.ink),
              decoration: InputDecoration(
                labelText: l10n.fileContent,
                alignLabelWithHint: true,
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: TermxSpacing.s2),
            Text(_error!, style: TermxTypography.sub(palette.danger)),
          ],
          const SizedBox(height: TermxSpacing.s4),
          TermxPrimaryButton(label: l10n.create, onPressed: _submit),
        ],
      ),
    );
  }
}

class _RenameItemSheet extends StatefulWidget {
  const _RenameItemSheet({required this.initialName});

  final String initialName;

  @override
  State<_RenameItemSheet> createState() => _RenameItemSheetState();
}

class _RenameItemSheetState extends State<_RenameItemSheet> {
  late final _name = TextEditingController(text: widget.initialName);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty || name.contains('/') || name == '.' || name == '..') {
      setState(() => _error = context.l10n.invalidName);
      return;
    }
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    return TermxSheetFrame(
      title: l10n.renameItem,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            style: TermxTypography.mono(
              fontSize: TermxTypography.bodySize,
              color: palette.ink,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: TermxSpacing.s2),
            Text(_error!, style: TermxTypography.sub(palette.danger)),
          ],
          const SizedBox(height: TermxSpacing.s4),
          Row(
            children: [
              Expanded(
                child: TermxSecondaryButton(
                  label: l10n.cancel,
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: TermxSpacing.itemGap),
              Expanded(
                flex: 2,
                child: TermxPrimaryButton(label: l10n.save, onPressed: _submit),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
