import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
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
    required this.lease,
    required this.onBackToTerminal,
    this.isConnecting = false,
    this.onReconnect,
    this.onTailInTerminal,
    this.backendOverride,
    this.pickLocalFileOverride,
    this.saveDownloadedFileOverride,
    this.requestedDirectory,
  });

  final HostProfile host;
  final SshClientLease? lease;
  final VoidCallback onBackToTerminal;
  final bool isConnecting;
  final VoidCallback? onReconnect;
  final void Function(String remotePath)? onTailInTerminal;
  final SftpBackend? backendOverride;
  final ({String path, Object requestId})? requestedDirectory;
  final Future<PickedLocalFile?> Function()? pickLocalFileOverride;
  final Future<String> Function(File tempFile, String fileName)?
  saveDownloadedFileOverride;

  @override
  State<SftpPane> createState() => SftpPaneState();
}

class SftpPaneState extends State<SftpPane> {
  SftpBackend? _backend;
  int _listGeneration = 0;
  final _breadcrumbScroll = ScrollController();

  String _currentPath = '/';
  List<SftpEntry> _entries = const [];
  bool _loading = true;
  bool _notConnected = false;
  bool _loadError = false;
  String? _resumePath;
  Object? _handledDirectoryRequest;

  bool _showHidden = false;
  SftpSortMode _sortMode = SftpSortMode.name;

  String? _xferLabel;
  double _xferProgress = 0;
  SftpCancelToken? _activeCancelToken;

  @override
  void initState() {
    super.initState();
    _bindBackend();
  }

  @override
  void didUpdateWidget(covariant SftpPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.lease, widget.lease) ||
        !identical(oldWidget.backendOverride, widget.backendOverride) ||
        oldWidget.host.id != widget.host.id ||
        !oldWidget.host.hasSameConnectionAs(widget.host)) {
      _bindBackend(previous: oldWidget);
    } else {
      final requestedPath = _takeRequestedDirectory();
      if (requestedPath != null) {
        unawaited(_loadDirectory(path: requestedPath, fallbackToInitial: true));
      }
    }
  }

  @override
  void dispose() {
    _activeCancelToken?.cancel();
    _breadcrumbScroll.dispose();
    if (widget.backendOverride == null) unawaited(_backend?.close());
    super.dispose();
  }

  void _scrollBreadcrumbsToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_breadcrumbScroll.hasClients) return;
      final max = _breadcrumbScroll.position.maxScrollExtent;
      if (max > 0) {
        _breadcrumbScroll.jumpTo(max);
      }
    });
  }

  SftpBackend? get _connectedBackend =>
      widget.backendOverride != null || widget.lease?.isAlive == true
      ? _backend
      : null;

  void _bindBackend({SftpPane? previous}) {
    _activeCancelToken?.cancel();
    _activeCancelToken = null;
    if (previous?.backendOverride == null) unawaited(_backend?.close());
    final lease = widget.lease;
    _backend = widget.backendOverride ??
        (lease != null && lease.isAlive ? SshSftpBackend(lease) : null);
    final sameHost = previous != null &&
        previous.host.id == widget.host.id &&
        previous.host.hasSameConnectionAs(widget.host);
    if (!sameHost) {
      _currentPath = '/';
      _resumePath = null;
    }
    _entries = const [];
    _xferLabel = null;
    final requestedPath = _takeRequestedDirectory();
    unawaited(
      _loadDirectory(
        path: requestedPath ?? _resumePath,
        initial: true,
        fallbackToInitial: requestedPath != null,
      ),
    );
  }

  String? _takeRequestedDirectory() {
    final request = widget.requestedDirectory;
    if (request == null ||
        identical(request.requestId, _handledDirectoryRequest) ||
        _connectedBackend == null) {
      return null;
    }
    _handledDirectoryRequest = request.requestId;
    return request.path;
  }

  Future<void> _loadDirectory({
    String? path,
    bool initial = false,
    bool fallbackToInitial = false,
  }) async {
    final generation = ++_listGeneration;
    final backend = _connectedBackend;
    setState(() {
      _loading = backend != null;
      _notConnected = backend == null;
      _loadError = false;
      if (backend == null) _entries = const [];
    });
    if (backend == null) return;
    bool isCurrent() =>
        mounted && generation == _listGeneration &&
        identical(backend, _connectedBackend);
    try {
      final target = path ?? await backend.resolveInitialPath();
      if (!isCurrent()) return;
      final entries = await backend.listDirectory(target);
      if (!isCurrent()) return;
      setState(() {
        _currentPath = normalizeRemotePath(target);
        _resumePath = _currentPath;
        _entries = entries;
        _loading = false;
      });
      _scrollBreadcrumbsToEnd();
    } catch (error) {
      if (!mounted || generation != _listGeneration) return;
      final disconnected = _connectedBackend == null;
      final isAccessError =
          error is SftpStatusError &&
          (error.code == SftpStatusCode.permissionDenied ||
              error.code == SftpStatusCode.noSuchFile);
      if (!disconnected && fallbackToInitial && isAccessError) {
        await _loadDirectory(initial: true);
        return;
      }
      final showCardError = !disconnected && (initial || _entries.isEmpty);
      setState(() {
        _loading = false;
        _notConnected = disconnected;
        _loadError = showCardError;
      });
      if (path != null && !initial && !disconnected) {
        showTermxToast(
          context,
          isAccessError
              ? context.l10n.sftpAccessDenied(path)
              : context.l10n.sftpNetworkError,
        );
      }
    }
  }

  Future<void> _navigateTo(String path) async {
    if (_connectedBackend == null) widget.onReconnect?.call();
    await _loadDirectory(path: path);
  }

  Future<void> _downloadEntry(SftpEntry entry) async {
    final backend = _connectedBackend;
    if (backend == null || !mounted || entry.isDirectory || entry.isSpecialFile) {
      return;
    }
    final l10n = context.l10n;
    if (_xferLabel != null) {
      showTermxToast(context, l10n.sftpTransferBusy);
      return;
    }
    final cancelToken = SftpCancelToken();
    setState(() {
      _activeCancelToken = cancelToken;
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
        cancelToken: cancelToken,
        onProgress: (p) {
          if (mounted &&
              identical(backend, _connectedBackend) &&
              identical(_activeCancelToken, cancelToken)) {
            setState(() => _xferProgress = p);
          }
        },
      );
      if (cancelToken.isCancelled) throw const SftpTransferCancelled();
      if (!mounted || !identical(backend, _connectedBackend)) {
        throw StateError('The SFTP connection changed');
      }
      final saver =
          widget.saveDownloadedFileOverride ??
          DeviceFileTransfer.saveDownloadedFile;
      final location = await saver(tempFile, entry.name);
      if (!mounted || !identical(backend, _connectedBackend)) return;
      setState(() {
        _xferLabel = null;
        if (identical(_activeCancelToken, cancelToken)) {
          _activeCancelToken = null;
        }
      });
      showTermxToast(context, l10n.downloaded(entry.name, location));
    } catch (error) {
      try {
        if (await tempFile.exists()) await tempFile.delete();
      } catch (_) {}
      if (!mounted || !identical(backend, _connectedBackend)) return;
      setState(() {
        _xferLabel = null;
        if (identical(_activeCancelToken, cancelToken)) {
          _activeCancelToken = null;
        }
      });
      showTermxToast(
        context,
        error is SftpTransferCancelled
            ? l10n.transferCancelled
            : l10n.downloadFailed(entry.name),
      );
    }
  }

  Future<void> _uploadLocalFile() async {
    final backend = _connectedBackend;
    if (backend == null || !mounted) return;
    final l10n = context.l10n;
    if (_xferLabel != null) {
      showTermxToast(context, l10n.sftpTransferBusy);
      return;
    }
    final picker =
        widget.pickLocalFileOverride ?? DeviceFileTransfer.pickLocalFile;
    final directory = _currentPath;
    PickedLocalFile? picked;
    SftpCancelToken? activeToken;
    Future<void> runUpload(PickedLocalFile file, String remotePath, {required bool allowOverwrite}) async {
      final cancelToken = SftpCancelToken();
      activeToken = cancelToken;
      setState(() {
        _activeCancelToken = cancelToken;
        _xferLabel = l10n.uploading(file.name);
        _xferProgress = 0.08;
      });
      await backend.uploadFromFile(
        file.file,
        remotePath,
        allowOverwrite: allowOverwrite,
        cancelToken: cancelToken,
        onProgress: (p) {
          if (mounted &&
              identical(backend, _connectedBackend) &&
              identical(_activeCancelToken, cancelToken)) {
            setState(() => _xferProgress = p);
          }
        },
      );
      if (cancelToken.isCancelled) throw const SftpTransferCancelled();
    }

    try {
      picked = await picker();
      if (picked == null || !mounted) return;
      if (!identical(backend, _connectedBackend)) {
        throw StateError('The SFTP connection changed');
      }
      if (!isRemoteFileName(picked.name)) {
        showTermxToast(context, l10n.invalidName);
        return;
      }
      final remotePath = joinRemotePath(directory, picked.name);
      try {
        await runUpload(picked, remotePath, allowOverwrite: false);
      } on SftpDestinationExists {
        if (!mounted || !identical(backend, _connectedBackend)) return;
        setState(() {
          _xferLabel = null;
          if (identical(_activeCancelToken, activeToken)) {
            _activeCancelToken = null;
          }
        });
        final confirmed = await showTermxConfirmSheet(
          context,
          title: l10n.sftpOverwriteTitle(picked.name),
          message: l10n.sftpOverwriteBody,
          confirmLabel: l10n.overwrite,
          destructive: true,
        );
        if (!confirmed || !mounted || !identical(backend, _connectedBackend)) {
          return;
        }
        await runUpload(picked, remotePath, allowOverwrite: true);
      }
      if (!mounted || !identical(backend, _connectedBackend)) return;
      setState(() {
        _xferLabel = null;
        if (identical(_activeCancelToken, activeToken)) {
          _activeCancelToken = null;
        }
      });
      showTermxToast(context, l10n.uploaded(picked.name));
      await _navigateTo(_currentPath);
    } catch (error) {
      if (!mounted || !identical(backend, _connectedBackend)) return;
      setState(() {
        _xferLabel = null;
        if (identical(_activeCancelToken, activeToken)) {
          _activeCancelToken = null;
        }
      });
      final name = picked?.name;
      showTermxToast(context, switch (error) {
        SftpTransferCancelled() => l10n.transferCancelled,
        SftpDestinationExists() when name != null => l10n.sftpNameExists(name),
        _ when name != null => l10n.uploadFailed(name),
        _ => l10n.sftpPickFailed,
      });
    } finally {
      if (picked != null && widget.pickLocalFileOverride == null) {
        try {
          if (await picked.file.exists()) await picked.file.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _saveEditedEntry(
    SftpBackend backend,
    SftpEntry entry,
    Uint8List bytes, {
    SftpFileVersion? expectedVersion,
  }) async {
    if (!mounted || !identical(backend, _connectedBackend)) {
      throw StateError('The SFTP connection changed');
    }
    final l10n = context.l10n;
    if (_xferLabel != null) {
      showTermxToast(context, l10n.sftpTransferBusy);
      throw StateError('Transfer busy');
    }
    setState(() {
      _xferLabel = l10n.uploading(entry.name);
      _xferProgress = 0.15;
    });
    try {
      await backend.writeFileBytes(
        entry.fullPath,
        bytes,
        expectedVersion: expectedVersion,
        onProgress: (p) {
          if (mounted && identical(backend, _connectedBackend)) {
            setState(() => _xferProgress = p);
          }
        },
      );
      if (!mounted || !identical(backend, _connectedBackend)) {
        throw StateError('The SFTP connection changed');
      }
      setState(() => _xferLabel = null);
      showTermxToast(context, l10n.savedAndUploaded(entry.name));
      unawaited(_navigateTo(_currentPath));
    } catch (_) {
      if (mounted && identical(backend, _connectedBackend)) {
        setState(() => _xferLabel = null);
      }
      rethrow;
    }
  }

  Future<void> _openCreateOrUploadMenu() async {
    final backend = _connectedBackend;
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
                Icons.create_new_folder_rounded,
                size: TermxSizes.iconMd,
                color: TermxPalette.of(sheetCtx).ink2,
              ),
              onTap: () => Navigator.pop(sheetCtx, _SftpCreateChoice.newFolder),
            ),
            TermxSettingsRow(
              label: l10n.newTextFile,
              leading: Icon(
                Icons.note_add_rounded,
                size: TermxSizes.iconMd,
                color: TermxPalette.of(sheetCtx).ink2,
              ),
              onTap: () => Navigator.pop(sheetCtx, _SftpCreateChoice.newFile),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted || !identical(backend, _connectedBackend)) {
      return;
    }
    if (choice == _SftpCreateChoice.uploadLocal) {
      await _uploadLocalFile();
      return;
    }
    await _promptCreateItem(isDir: choice == _SftpCreateChoice.newFolder);
  }

  Future<void> _promptCreateItem({required bool isDir}) async {
    final backend = _connectedBackend;
    if (backend == null || !mounted) return;
    final l10n = context.l10n;
    if (!isDir && _xferLabel != null) {
      showTermxToast(context, l10n.sftpTransferBusy);
      return;
    }
    final path = _currentPath;
    final result = await showTermxSheet<({String name, String content})>(
      context,
      builder: (_) =>
          _CreateRemoteItemSheet(currentPath: path, isDir: isDir),
    );
    if (result == null || !mounted || !identical(backend, _connectedBackend)) {
      return;
    }
    final targetPath = joinRemotePath(path, result.name);
    if (isDir) {
      try {
        await backend.makeDirectory(targetPath);
        if (!mounted || !identical(backend, _connectedBackend)) return;
        showTermxToast(context, l10n.folderCreated(result.name));
        await _navigateTo(_currentPath);
      } catch (error) {
        if (mounted && identical(backend, _connectedBackend)) {
          showTermxToast(
            context,
            error is SftpDestinationExists
                ? l10n.sftpNameExists(result.name)
                : l10n.folderCreateFailed(result.name),
          );
        }
      }
      return;
    }
    setState(() {
      _xferLabel = l10n.uploading(result.name);
      _xferProgress = 0.2;
    });
    try {
      await backend.createFileBytes(
        targetPath,
        Uint8List.fromList(utf8.encode(result.content)),
        onProgress: (p) {
          if (mounted && identical(backend, _connectedBackend)) {
            setState(() => _xferProgress = p);
          }
        },
      );
      if (!mounted || !identical(backend, _connectedBackend)) return;
      setState(() => _xferLabel = null);
      showTermxToast(context, l10n.uploaded(result.name));
      await _navigateTo(_currentPath);
    } catch (error) {
      if (!mounted || !identical(backend, _connectedBackend)) return;
      setState(() => _xferLabel = null);
      showTermxToast(context, error is SftpDestinationExists
          ? l10n.sftpNameExists(result.name)
          : l10n.uploadFailed(result.name));
    }
  }

  Future<void> _showEntryActions(SftpEntry entry) async {
    final backend = _connectedBackend;
    if (backend == null) return;
    final l10n = context.l10n;
    final action = await showTermxSheet<_SftpItemAction>(
      context,
      builder: (sheetCtx) {
        final sp = TermxPalette.of(sheetCtx);
        return TermxSheetFrame(
          title: entry.name,
          subtitle: entry.fullPath,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TermxSettingsGroup(
                children: [
                  if (!entry.isDirectory && !entry.isSpecialFile)
                    TermxSettingsRow(
                      label: l10n.download,
                      leading: Icon(
                        Icons.download_rounded,
                        size: TermxSizes.iconMd,
                        color: sp.accent,
                      ),
                      onTap: () =>
                          Navigator.pop(sheetCtx, _SftpItemAction.download),
                    ),
                  TermxSettingsRow(
                    label: l10n.renameItem,
                    leading: Icon(
                      Icons.edit_rounded,
                      size: TermxSizes.iconMd,
                      color: sp.ink2,
                    ),
                    onTap: () =>
                        Navigator.pop(sheetCtx, _SftpItemAction.rename),
                  ),
                  TermxSettingsRow(
                    label: l10n.copyPath,
                    leading: Icon(
                      Icons.content_copy_rounded,
                      size: TermxSizes.iconMd,
                      color: sp.ink2,
                    ),
                    onTap: () =>
                        Navigator.pop(sheetCtx, _SftpItemAction.copyPath),
                  ),
                ],
              ),
              const SizedBox(height: TermxSpacing.stackGap),
              TermxDangerSoftButton(
                label: l10n.delete,
                onPressed: () =>
                    Navigator.pop(sheetCtx, _SftpItemAction.delete),
              ),
            ],
          ),
        );
      },
    );
    if (action == null || !mounted || !identical(backend, _connectedBackend)) {
      return;
    }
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
    final backend = _connectedBackend;
    if (backend == null || !mounted) return;
    final l10n = context.l10n;
    final nextName = await showTermxSheet<String>(
      context,
      builder: (_) => _RenameItemSheet(initialName: entry.name),
    );
    if (nextName == null || nextName == entry.name || !mounted ||
        !identical(backend, _connectedBackend)) {
      return;
    }
    final target = joinRemotePath(parentRemotePath(entry.fullPath), nextName);
    try {
      await backend.rename(entry.fullPath, target);
      if (!mounted || !identical(backend, _connectedBackend)) return;
      showTermxToast(context, l10n.renamed(nextName));
      await _navigateTo(_currentPath);
    } catch (error) {
      if (!mounted || !identical(backend, _connectedBackend)) return;
      showTermxToast(
        context,
        error is SftpDestinationExists
            ? l10n.sftpNameExists(nextName)
            : l10n.renameFailed(entry.name),
      );
    }
  }

  Future<void> _deleteEntry(SftpEntry entry) async {
    final backend = _connectedBackend;
    if (backend == null || !mounted) return;
    final l10n = context.l10n;
    final ok = await showTermxConfirmSheet(
      context,
      title: l10n.confirmDeleteItem(entry.name),
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (!ok || !mounted || !identical(backend, _connectedBackend)) return;
    try {
      await backend.remove(
        entry.fullPath,
        isDirectory: entry.isDirectory,
        isSymlink: entry.isSymlink,
      );
      if (!mounted || !identical(backend, _connectedBackend)) return;
      showTermxToast(context, l10n.deleted(entry.name));
      await _navigateTo(_currentPath);
    } catch (error) {
      if (!mounted || !identical(backend, _connectedBackend)) return;
      showTermxToast(
        context,
        error is SftpDirectoryNotEmpty
            ? l10n.sftpDirNotEmpty(entry.name)
            : l10n.deleteFailed(entry.name),
      );
    }
  }

  void _openEntry(SftpEntry entry) {
    if (entry.isDirectory) {
      unawaited(_navigateTo(entry.fullPath));
      return;
    }
    final backend = _connectedBackend;
    if (backend == null) return;
    unawaited(
      showSftpFilePreviewSheet(
        context,
        entry: entry,
        backend: backend,
        onDownload: (entry) async {
          if (identical(backend, _connectedBackend)) await _downloadEntry(entry);
        },
        onSaveEdited: (entry, bytes, {expectedVersion}) => _saveEditedEntry(
          backend,
          entry,
          bytes,
          expectedVersion: expectedVersion,
        ),
        onTailInTerminal: widget.onTailInTerminal == null
            ? null
            : (e) {
                if (identical(backend, _connectedBackend)) {
                  widget.onTailInTerminal?.call(e.fullPath);
                }
              },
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

    final connecting = widget.isConnecting && _connectedBackend == null;
    final showUtility = !_loading && !connecting && !_notConnected && !_loadError;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final extraBottom = _xferLabel != null
        ? TermxSizes.cta + TermxSpacing.s8
        : 0.0;

    return TermxCanvasBackground(
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPad =
                ((constraints.maxWidth - TermxSizes.sftpMaxW) / 2).clamp(
                  0.0,
                  double.infinity,
                ) +
                TermxSpacing.pagePx;
            return Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: TermxSizes.sftpMaxW,
                        ),
                        child: _buildTopBar(palette, connecting: connecting),
                      ),
                    ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: () => _navigateTo(_currentPath),
                        color: palette.accent,
                        child: CustomScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            SliverPadding(
                              padding: EdgeInsets.fromLTRB(
                                horizontalPad,
                                TermxSpacing.s2,
                                horizontalPad,
                                0,
                              ),
                              sliver: SliverToBoxAdapter(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _buildPathBar(palette),
                                    if (showUtility) ...[
                                      const SizedBox(
                                        height: TermxSpacing.stackGap,
                                      ),
                                      _buildUtilityBar(palette, visible.length),
                                    ],
                                    const SizedBox(
                                      height: TermxSpacing.stackGap,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            SliverPadding(
                              padding: EdgeInsets.fromLTRB(
                                horizontalPad,
                                0,
                                horizontalPad,
                                TermxSpacing.s8 + bottomInset + extraBottom,
                              ),
                              sliver: _buildFileSliver(
                                palette,
                                visible,
                                connecting: connecting,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                Positioned(
                  left: horizontalPad,
                  right: horizontalPad,
                  bottom: bottomInset + TermxSpacing.s4,
                  child: AnimatedSwitcher(
                    duration: TermxMotion.of(context, TermxMotion.med),
                    reverseDuration: TermxMotion.of(context, TermxMotion.fast),
                    switchInCurve: TermxMotion.ease,
                    switchOutCurve: TermxMotion.ease,
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.35),
                          end: Offset.zero,
                        ).animate(
                          CurvedAnimation(
                            parent: anim,
                            curve: TermxMotion.spring,
                            reverseCurve: TermxMotion.ease,
                          ),
                        ),
                        child: child,
                      ),
                    ),
                    child: _xferLabel != null
                        ? _TransferPill(
                            key: const ValueKey('xfer'),
                            label: _xferLabel!,
                            progress: _xferProgress,
                            onCancel: _activeCancelToken == null
                                ? null
                                : () {
                                    TermxFeedback.tap(context);
                                    _activeCancelToken?.cancel();
                                  },
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopBar(TermxPalette palette, {required bool connecting}) {
    final l10n = context.l10n;
    final canCreate = !_notConnected && !connecting;
    return Container(
      height: TermxSizes.topBar,
      padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s2),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Row(
            children: [
              Tooltip(
                message: l10n.backToTerminal,
                child: TermxPressable(
                  pressedScale: 0.90,
                  child: Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        TermxFeedback.tap(context);
                        widget.onBackToTerminal();
                      },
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
                ),
              ),
              const Spacer(),
              Tooltip(
                message: l10n.sftpCreateOrUpload,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TermxSpacing.s075,
                  ),
                  child: TermxPressable(
                    enabled: canCreate,
                    pressedScale: 0.90,
                    child: Opacity(
                      opacity: canCreate ? 1.0 : TermxOpacity.disabled,
                      child: Material(
                        color: palette.accentSoft,
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: canCreate
                              ? () {
                                  TermxFeedback.tap(context);
                                  _openCreateOrUploadMenu();
                                }
                              : null,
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
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: TermxSizes.circleBtn + TermxSpacing.s2,
            ),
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
                    tone: _connectedBackend != null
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
                      color: palette.ink3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPathBar(TermxPalette palette) {
    final crumbs = buildBreadcrumbs(_currentPath);
    return TermxCard(
      radius: TermxRadius.brLg,
      padding: const EdgeInsets.symmetric(
        horizontal: TermxSpacing.s35,
        vertical: TermxSpacing.s2,
      ),
      child: Row(
        children: [
          Icon(
            Icons.folder_open_rounded,
            size: TermxSizes.iconSm,
            color: palette.accent,
          ),
          const SizedBox(width: TermxSpacing.s2),
          Expanded(
            child: SingleChildScrollView(
              controller: _breadcrumbScroll,
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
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
                            color: palette.ink3.withValues(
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
          ),
        ],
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
            child: TermxPressable(
              pressedScale: 0.92,
              child: AnimatedContainer(
                duration: TermxMotion.fast,
                curve: TermxMotion.ease,
                width: TermxSizes.compactBtn,
                height: TermxSizes.chip,
                decoration: BoxDecoration(
                  color: _showHidden ? palette.accentSoft : palette.card,
                  borderRadius: TermxRadius.brPill,
                  border: _showHidden ? null : palette.cardBorder,
                  boxShadow: _showHidden ? null : palette.cardShadow,
                ),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: TermxRadius.brPill,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      TermxFeedback.selection(context);
                      setState(() => _showHidden = !_showHidden);
                    },
                    child: Icon(
                      _showHidden
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                      size: TermxSizes.iconSm,
                      color: _showHidden ? palette.accent : palette.ink2,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: TermxSpacing.s15),
          TermxPressable(
            pressedScale: 0.94,
            child: Container(
              height: TermxSizes.chip,
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: TermxRadius.brPill,
                border: palette.cardBorder,
                boxShadow: palette.cardShadow,
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: TermxRadius.brPill,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    TermxFeedback.selection(context);
                    setState(() {
                      _sortMode = _sortMode == SftpSortMode.name
                          ? SftpSortMode.size
                          : SftpSortMode.name;
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: TermxSpacing.s25,
                    ),
                    child: Center(
                      child: Text(
                        _sortMode == SftpSortMode.name
                            ? l10n.sortByName
                            : l10n.sortBySize,
                        style: TermxTypography.caption(palette.ink2),
                      ),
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

  Widget _buildFileSliver(
    TermxPalette palette,
    List<SftpEntry> visible, {
    required bool connecting,
  }) {
    final l10n = context.l10n;
    if (_loading || connecting) {
      return SliverToBoxAdapter(
        child: TermxCard(
          child: SizedBox(
            height: TermxSizes.emptyBoxH,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: TermxSizes.spinnerSm,
                  height: TermxSizes.spinnerSm,
                  child: CircularProgressIndicator(
                    strokeWidth: TermxSizes.spinnerStroke,
                    color: palette.accent,
                  ),
                ),
                if (connecting) ...[
                  const SizedBox(height: TermxSpacing.s3),
                  Text(
                    l10n.sftpConnecting,
                    style: TermxTypography.sub(palette.ink2),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    if (_notConnected || _loadError) {
      return SliverToBoxAdapter(
        child: TermxCard(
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
                onPressed: () {
                  if (_notConnected && widget.onReconnect != null) {
                    widget.onReconnect!();
                  } else {
                    unawaited(_loadDirectory(path: _resumePath, initial: true));
                  }
                },
              ),
            ],
          ),
        ),
      );
    }

    final hasParent = _currentPath != '/';
    if (!hasParent && visible.isEmpty) {
      return SliverToBoxAdapter(
        child: TermxCard(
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
        ),
      );
    }

    final showEmptySubdirRow = hasParent && visible.isEmpty;
    final totalRows =
        (hasParent ? 1 : 0) + visible.length + (showEmptySubdirRow ? 1 : 0);

    return DecoratedSliver(
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: TermxRadius.brLg,
        border: palette.cardBorder,
        boxShadow: palette.cardShadow,
      ),
      sliver: SliverPadding(
        padding: const EdgeInsets.symmetric(
          horizontal: TermxSpacing.cardP,
          vertical: TermxSpacing.s1,
        ),
        sliver: SliverList.builder(
          itemCount: totalRows,
          itemBuilder: (context, index) {
            Widget row;
            if (hasParent && index == 0) {
              row = _FileRow(
                entry: SftpEntry(
                  name: '..',
                  fullPath: parentRemotePath(_currentPath),
                  kind: SftpEntryKind.dir,
                  sizeBytes: 0,
                  permissions: '',
                ),
                isParentRow: true,
                onTap: () => _navigateTo(parentRemotePath(_currentPath)),
              );
            } else if (showEmptySubdirRow && index == 1) {
              row = Padding(
                padding: const EdgeInsets.symmetric(vertical: TermxSpacing.s5),
                child: Center(
                  child: Text(
                    l10n.sftpEmptyDir,
                    style: TermxTypography.sub(palette.ink3),
                  ),
                ),
              );
            } else {
              final entry = visible[hasParent ? index - 1 : index];
              row = _FileRow(
                entry: entry,
                onTap: () => _openEntry(entry),
                onLongPress: () => _showEntryActions(entry),
                onDownload: entry.isDirectory || entry.isSpecialFile
                    ? null
                    : () => _downloadEntry(entry),
              );
            }

            final wrapped = Material(
              type: MaterialType.transparency,
              child: row,
            );
            if (index == 0) return wrapped;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(
                    left: TermxSizes.compactBtn + TermxSpacing.s3,
                  ),
                  child: Divider(
                    height: 1,
                    thickness: 1,
                    color: palette.hairline,
                  ),
                ),
                wrapped,
              ],
            );
          },
        ),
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
    return TermxPressable(
      pressedScale: 0.94,
      child: Material(
        color: isCurrent ? palette.accentSoft : Colors.transparent,
        borderRadius: TermxRadius.brPill,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            TermxFeedback.selection(context);
            onTap();
          },
          child: Container(
            height: TermxSizes.chip,
            padding: EdgeInsets.symmetric(
              horizontal: isCurrent ? TermxSpacing.s25 : TermxSpacing.s15,
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TermxTypography.mono(
                fontSize: TermxTypography.subSize,
                fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
                color: isCurrent ? palette.accent : palette.ink2,
              ),
            ),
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
  });

  final SftpEntry entry;
  final VoidCallback onTap;
  final bool isParentRow;
  final VoidCallback? onDownload;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final hidden = !isParentRow && entry.isHidden;
    final (icon, iconBg, iconFg) = _visualFor(entry.kind, palette, hidden);
    final mtime = entry.modifiedLabel(l10n);
    final metaLine = isParentRow
        ? null
        : [
            if (mtime.isNotEmpty) mtime,
            if (entry.permissions.isNotEmpty) entry.permissions,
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
                  border: hidden ? Border.all(color: palette.outline) : null,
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
                        fontWeight: hidden ? FontWeight.w500 : FontWeight.w600,
                        color: hidden ? palette.ink2 : palette.ink,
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
              if (entry.isDirectory) ...[
                if (!isParentRow)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: TermxSizes.iconMd,
                    color: palette.ink3.withValues(alpha: TermxOpacity.muted),
                  ),
              ] else ...[
                if (entry.sizeLabel.isNotEmpty)
                  Text(
                    entry.sizeLabel,
                    style: TermxTypography.mono(
                      fontSize: TermxTypography.metaSize,
                      color: palette.ink2,
                      tabular: true,
                    ),
                  ),
                if (onDownload != null) ...[
                  const SizedBox(width: TermxSpacing.s1),
                  Tooltip(
                    message: l10n.download,
                    child: InkWell(
                      onTap: onDownload,
                      borderRadius: TermxRadius.brPill,
                      child: SizedBox(
                        width: TermxSizes.touchMin,
                        height: TermxSizes.touchMin,
                        child: Icon(
                          Icons.download_rounded,
                          size: TermxSizes.iconSm,
                          color: palette.ink3,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  (IconData, Color, Color) _visualFor(
    SftpEntryKind kind,
    TermxPalette p,
    bool hidden,
  ) => switch (kind) {
    SftpEntryKind.dir => (
      isParentRow
          ? Icons.subdirectory_arrow_left_rounded
          : Icons.folder_rounded,
      hidden ? p.chipBg : p.accentSoft,
      p.accent,
    ),
    SftpEntryKind.code => (Icons.code_rounded, p.chipBg, p.ink2),
    SftpEntryKind.log => (Icons.description_rounded, p.chipBg, p.ink2),
    SftpEntryKind.image => (Icons.image_rounded, p.chipBg, p.ink2),
    SftpEntryKind.archive => (Icons.inventory_2_rounded, p.chipBg, p.ink2),
    SftpEntryKind.file => (Icons.insert_drive_file_rounded, p.chipBg, p.ink2),
  };
}

class _TransferPill extends StatelessWidget {
  const _TransferPill({
    super.key,
    required this.label,
    required this.progress,
    this.onCancel,
  });

  final String label;
  final double progress;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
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
              const SizedBox(width: TermxSpacing.s2),
              Text(
                '$pct%',
                style: TermxTypography.mono(
                  fontSize: TermxTypography.subSize,
                  fontWeight: FontWeight.w600,
                  color: palette.accent,
                  tabular: true,
                ),
              ),
              if (onCancel != null) ...[
                const SizedBox(width: TermxSpacing.s15),
                Tooltip(
                  message: l10n.cancel,
                  child: Material(
                    color: palette.btnBg,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onCancel,
                      child: SizedBox(
                        width: TermxSizes.compactBtn,
                        height: TermxSizes.compactBtn,
                        child: Icon(
                          Icons.close_rounded,
                          size: TermxSizes.iconSm,
                          color: palette.ink2,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: TermxSpacing.s2),
          ClipRRect(
            borderRadius: TermxRadius.brPill,
            child: Container(
              height: TermxSizes.progressTrackH,
              color: palette.chipBg,
              alignment: Alignment.centerLeft,
              child: AnimatedFractionallySizedBox(
                duration: TermxMotion.of(context, TermxMotion.med),
                curve: TermxMotion.ease,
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
  int _errorShake = 0;

  @override
  void dispose() {
    _name.dispose();
    _content.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text;
    if (!isRemoteFileName(name)) {
      TermxFeedback.destructive(context);
      setState(() {
        _error = context.l10n.invalidName;
        _errorShake++;
      });
      return;
    }
    Navigator.pop(context, (name: name, content: _content.text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TermxSheetFrame(
      title: widget.isDir ? l10n.newFolder : l10n.newTextFile,
      subtitle: widget.currentPath,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TermxSettingsGroup(
            children: [
              TermxShake(
                trigger: _errorShake,
                child: TermxFormField(
                  label: widget.isDir ? l10n.folderName : l10n.fileName,
                  controller: _name,
                  autofocus: true,
                  mono: true,
                  hero: true,
                  hintText: widget.isDir ? l10n.folderName : l10n.fileName,
                  errorText: _error,
                  textInputAction: widget.isDir
                      ? TextInputAction.done
                      : TextInputAction.next,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: widget.isDir ? (_) => _submit() : null,
                ),
              ),
              if (!widget.isDir)
                TermxFormField(
                  label: l10n.fileContent,
                  controller: _content,
                  mono: true,
                  minLines: 4,
                  maxLines: 8,
                  hintText: l10n.fileContent,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                ),
            ],
          ),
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
  int _errorShake = 0;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text;
    if (!isRemoteFileName(name)) {
      TermxFeedback.destructive(context);
      setState(() {
        _error = context.l10n.invalidName;
        _errorShake++;
      });
      return;
    }
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TermxSheetFrame(
      title: l10n.renameItem,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TermxSettingsGroup(
            children: [
              TermxShake(
                trigger: _errorShake,
                child: TermxFormField(
                  label: l10n.fileName,
                  controller: _name,
                  autofocus: true,
                  mono: true,
                  hero: true,
                  hintText: l10n.fileName,
                  errorText: _error,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => _submit(),
                ),
              ),
            ],
          ),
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
                child: TermxPrimaryButton(label: l10n.save, onPressed: _submit),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
