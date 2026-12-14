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
import '../ui/line_icon.dart';
import '../ui/session_header.dart';
import 'document_editor.dart';
import 'file_glyph.dart';
import 'file_scaffold.dart';
import 'file_session_scope.dart';
import 'file_page.dart';
import 'sftp_service.dart';

enum _RemoteItemAction { folder, file, rename }

enum _SftpItemAction { follow, download, rename, copyPath, delete }

/// Browser for one SFTP session with its own history,
/// hidden dotfiles toggle (default OFF), native upload/download, rename/delete.
class SftpPane extends StatefulWidget {
  const SftpPane({
    super.key,
    required this.host,
    required this.lease,
    this.label = 'SFTP',
    required this.onBack,
    this.isConnecting = false,
    this.onDirectory,
    this.onUnavailable,
    this.errorMessage,
    this.onReconnect,
    this.onFollowLog,
    this.backendOverride,
    this.pickLocalFileOverride,
    this.saveDownloadedFileOverride,
    this.requestedDirectory,
  });

  final HostProfile host;
  final SshClientLease? lease;
  final String label;
  final VoidCallback onBack;
  final bool isConnecting;
  final ValueChanged<String>? onDirectory;
  final VoidCallback? onUnavailable;
  final String? errorMessage;
  final VoidCallback? onReconnect;
  final void Function(String remotePath)? onFollowLog;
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

  final _history = <({String path, double offset})>[];
  final _directoryScroll = ScrollController();
  bool _editingPath = false;
  bool _invalidPath = false;
  final _pathFocus = FocusNode();
  bool _hasListing = false;
  final _pathInput = TextEditingController();
  List<SftpEntry>? _visibleEntries;

  bool backInDirectoryHistory() {
    if (_editingPath) {
      setState(() => _editingPath = false);
      return true;
    }
    if (_history.isEmpty || _connectedBackend == null) return false;
    unawaited(_loadDirectory(path: _history.last.path, back: true));
    return true;
  }

  bool _showHidden = false;
  SftpSortMode _sortMode = SftpSortMode.name;

  bool get transferring => _xferLabel != null;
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
    _pathInput.dispose();
    _pathFocus.dispose();
    _directoryScroll.dispose();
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
    _backend =
        widget.backendOverride ??
        (lease != null && lease.isAlive ? SshSftpBackend(lease) : null);
    final sameHost =
        previous != null &&
        previous.host.id == widget.host.id &&
        previous.host.hasSameConnectionAs(widget.host);
    if (!sameHost) {
      _currentPath = '/';
      _resumePath = null;
      _history.clear();
    }
    _entries = const [];
    _visibleEntries = null;
    _hasListing = false;
    _editingPath = false;
    _xferLabel = null;
    final requestedPath = _takeRequestedDirectory();
    unawaited(
      _loadDirectory(
        path: requestedPath ?? _resumePath,
        initial: true,
        fallbackToInitial: requestedPath != null || _resumePath != null,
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
    bool remember = false,
    bool back = false,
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
        mounted &&
        generation == _listGeneration &&
        identical(backend, _connectedBackend);
    try {
      final target = path ?? await backend.resolveInitialPath();
      if (!isCurrent()) return;
      final entries = await backend.listDirectory(target);
      if (!isCurrent()) return;
      final changedDirectory = _currentPath != target;
      var scrollOffset = 0.0;
      setState(() {
        if (back && _history.isNotEmpty && target == _history.last.path) {
          scrollOffset = _history.removeLast().offset;
        } else if (remember && _hasListing && target != _currentPath) {
          _history.add((
            path: _currentPath,
            offset: _directoryScroll.hasClients ? _directoryScroll.offset : 0.0,
          ));
        } else if (fallbackToInitial) {
          _history.clear();
        }
        _currentPath = normalizeRemotePath(target);
        _hasListing = true;
        _visibleEntries = null;
        _editingPath = false;
        _resumePath = _currentPath;
        _entries = entries;
        _loading = false;
      });
      widget.onDirectory?.call(_currentPath);
      _scrollBreadcrumbsToEnd();
      if (changedDirectory) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (isCurrent() && _directoryScroll.hasClients) {
            _directoryScroll.jumpTo(
              scrollOffset.clamp(
                0.0,
                _directoryScroll.position.maxScrollExtent,
              ),
            );
          }
        });
      }
    } catch (error) {
      if (!mounted || generation != _listGeneration) return;
      final disconnected = _connectedBackend == null;
      final isAccessError =
          error is SftpStatusError &&
          (error.code == SftpStatusCode.permissionDenied ||
              error.code == SftpStatusCode.noSuchFile);
      if (back &&
          isAccessError &&
          _history.isNotEmpty &&
          _history.last.path == path) {
        _history.removeLast();
      }
      if (!disconnected && fallbackToInitial && isAccessError) {
        _history.clear();
        await _loadDirectory(initial: true);
        return;
      }
      final showCardError = !disconnected && !_hasListing;
      setState(() {
        _loading = false;
        _notConnected = disconnected;
        _loadError = showCardError;
      });
      if (showCardError || disconnected) widget.onUnavailable?.call();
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
    if (_connectedBackend == null) {
      widget.onReconnect?.call();
      return;
    }
    await _loadDirectory(path: path, remember: true);
  }

  void _reportProgress(double progress) {
    if ((progress * 100).floor() != (_xferProgress * 100).floor()) {
      setState(() => _xferProgress = progress);
    }
  }

  Future<void> _refreshIfViewing(String directory) async {
    if (!_loading && _currentPath == directory) {
      await _loadDirectory(path: directory);
    }
  }

  Future<void> _downloadEntry(SftpEntry entry) async {
    final backend = _connectedBackend;
    if (backend == null ||
        !mounted ||
        entry.isDirectory ||
        entry.isSpecialFile) {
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
      _xferProgress = 0;
    });
    Directory? staging;
    try {
      staging = Directory.systemTemp.createTempSync('termx_dl_');
      final tempFile = File('${staging.path}/content');
      await backend.downloadToFile(
        entry.fullPath,
        tempFile,
        cancelToken: cancelToken,
        onProgress: (p) {
          if (mounted &&
              identical(backend, _connectedBackend) &&
              identical(_activeCancelToken, cancelToken)) {
            _reportProgress(p);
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
      setState(() => _activeCancelToken = null);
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
    } finally {
      try {
        await staging?.delete(recursive: true);
      } on FileSystemException {
        // A platform cleanup may already have removed the staging directory.
      }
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
    final ownsPickedFile = widget.pickLocalFileOverride == null;
    setState(() {
      _xferLabel = l10n.uploadLocalFile;
      _xferProgress = 0;
    });
    PickedLocalFile? picked;
    final token = SftpCancelToken();
    Future<void> upload(
      PickedLocalFile file,
      String target, {
      bool overwrite = false,
    }) async {
      setState(() {
        _activeCancelToken = token;
        _xferLabel = l10n.uploading(file.name);
        _xferProgress = 0;
      });
      await backend.uploadFromFile(
        file.file,
        target,
        allowOverwrite: overwrite,
        cancelToken: token,
        onProgress: (value) {
          if (mounted && identical(token, _activeCancelToken)) {
            _reportProgress(value);
          }
        },
      );
    }

    try {
      picked = await picker();
      if (picked == null || !mounted) return;
      if (!identical(backend, _connectedBackend)) {
        throw StateError('The SFTP connection changed');
      }
      if (!isRemoteFileName(picked.name)) {
        showTermxToast(context, l10n.invalidName(picked.name));
        return;
      }
      final remotePath = joinRemotePath(directory, picked.name);
      try {
        await upload(picked, remotePath);
      } on SftpDestinationExists {
        if (!mounted || !identical(backend, _connectedBackend)) return;
        if (token.isCancelled) throw const SftpTransferCancelled();
        setState(() => _activeCancelToken = null);
        final confirmed = await showTermxConfirmSheet(
          context,
          title: l10n.sftpOverwriteTitle,
          subtitle: '${widget.host.name} · $remotePath',
          message: l10n.sftpOverwriteBody,
          confirmLabel: l10n.overwrite,
          destructive: true,
        );
        if (!confirmed || !mounted || !identical(backend, _connectedBackend)) {
          return;
        }
        await upload(picked, remotePath, overwrite: true);
      }
      if (!mounted || !identical(backend, _connectedBackend)) return;
      showTermxToast(context, l10n.uploaded(picked.name));
      unawaited(_refreshIfViewing(directory));
    } catch (error) {
      if (!mounted || !identical(backend, _connectedBackend)) return;
      final name = picked?.name;
      showTermxToast(context, switch (error) {
        SftpTransferCancelled() => l10n.transferCancelled,
        SftpSafeReplaceUnavailable() => l10n.sftpSafeReplaceUnavailable,
        SftpDestinationExists() when name != null => l10n.sftpNameExists(name),
        _ when name != null => l10n.uploadFailed(name),
        _ => l10n.sftpPickFailed,
      });
    } finally {
      if (mounted && identical(backend, _connectedBackend)) {
        setState(() {
          _xferLabel = null;
          _activeCancelToken = null;
        });
      }
      if (picked != null && ownsPickedFile) {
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
      _xferProgress = 0;
    });
    try {
      await backend.writeFileBytes(
        entry.fullPath,
        bytes,
        expectedVersion: expectedVersion,
        onProgress: (p) {
          if (mounted && identical(backend, _connectedBackend)) {
            _reportProgress(p);
          }
        },
      );
      if (!mounted || !identical(backend, _connectedBackend)) {
        throw StateError('The SFTP connection changed');
      }
      setState(() => _xferLabel = null);
      showTermxToast(context, l10n.savedAndUploaded(entry.name));
      unawaited(_refreshIfViewing(parentRemotePath(entry.fullPath)));
    } catch (_) {
      if (mounted && identical(backend, _connectedBackend)) {
        setState(() => _xferLabel = null);
      }
      rethrow;
    }
  }

  Future<void> _editRemoteItem(
    _RemoteItemAction action, {
    SftpEntry? entry,
  }) async {
    final backend = _connectedBackend;
    if (backend == null) return;
    final directory = entry == null
        ? _currentPath
        : parentRemotePath(entry.fullPath);
    final l10n = context.l10n;
    Widget builder(BuildContext _) => _RemoteItemEditor(
      action: action,
      hostName: widget.host.name,
      directory: directory,
      initialName: entry?.name,
      isDirectory: entry?.isDirectory ?? false,
      submit: (name, content) async {
        if (!mounted || !identical(backend, _connectedBackend)) {
          throw StateError('SFTP session changed');
        }
        final target = joinRemotePath(directory, name);
        switch (action) {
          case _RemoteItemAction.file:
            await backend.createFileBytes(
              target,
              Uint8List.fromList(utf8.encode(content)),
            );
          case _RemoteItemAction.folder:
            await backend.makeDirectory(target);
          case _RemoteItemAction.rename:
            if (entry!.fullPath != target) {
              await backend.rename(entry.fullPath, target);
            }
        }
      },
    );
    final result = action == _RemoteItemAction.file
        ? await Navigator.of(context)
              .push<String>(MaterialPageRoute<String>(builder: builder))
        : await showTermxSheet<String>(
            context,
            enableDrag: false,
            builder: builder,
          );
    if (result == null || !mounted || !identical(backend, _connectedBackend)) {
      return;
    }
    showTermxToast(
      context,
      action == _RemoteItemAction.rename
          ? l10n.renamed(result)
          : l10n.itemCreated(result),
    );
    await _refreshIfViewing(directory);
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
          titleLeading: FileGlyph(entry, size: 28),
          subtitle: [
            entry.permissions,
            entry.modifiedLabel(l10n),
            parentRemotePath(entry.fullPath),
          ].where((v) => v.isNotEmpty).join(' · '),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TermxSettingsGroup(
                children: [
                  if (entry.kind == SftpEntryKind.log &&
                      !entry.isSpecialFile &&
                      widget.onFollowLog != null)
                    TermxSettingsRow(
                      label: l10n.tailInTerminal,
                      leading: Icon(
                        Icons.play_arrow_rounded,
                        size: TermxSizes.iconBar,
                        color: sp.accent,
                      ),
                      onTap: () =>
                          Navigator.pop(sheetCtx, _SftpItemAction.follow),
                    ),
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
      case _SftpItemAction.follow:
        widget.onFollowLog?.call(entry.fullPath);
      case _SftpItemAction.download:
        await _downloadEntry(entry);
      case _SftpItemAction.copyPath:
        await copyTermxText(context, entry.fullPath, success: l10n.pathCopied);
      case _SftpItemAction.rename:
        await _editRemoteItem(_RemoteItemAction.rename, entry: entry);
      case _SftpItemAction.delete:
        await _deleteEntry(entry);
    }
  }

  Future<void> _deleteEntry(SftpEntry entry) async {
    final backend = _connectedBackend;
    if (backend == null || !mounted) return;
    final l10n = context.l10n;
    final ok = await showTermxConfirmSheet(
      context,
      title: entry.isSymlink
          ? l10n.confirmDeleteLink
          : entry.isDirectory
          ? l10n.confirmDeleteFolder
          : l10n.confirmDeleteFile,
      subtitle: '${widget.host.name} · ${entry.fullPath}',
      confirmLabel: l10n.delete,
      destructiveIcon: Icons.delete_outline_rounded,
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
      await _refreshIfViewing(parentRemotePath(entry.fullPath));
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
      openSftpFile(
        context,
        hostName: widget.host.name,
        entry: entry,
        backend: backend,
        onDownload: (entry) async {
          if (!mounted) return;
          if (!identical(backend, _connectedBackend)) {
            showTermxToast(context, context.l10n.sftpNotConnected);
            return;
          }
          await _downloadEntry(entry);
        },
        onSaveEdited: (entry, bytes, {expectedVersion}) => _saveEditedEntry(
          backend,
          entry,
          bytes,
          expectedVersion: expectedVersion,
        ),
        onFollowLog: widget.onFollowLog == null
            ? null
            : (e) {
                if (!mounted) return;
                if (!identical(backend, _connectedBackend)) {
                  showTermxToast(context, context.l10n.sftpOfflineCannotTail);
                  return;
                }
                widget.onFollowLog?.call(e.fullPath);
              },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final visible = _visibleEntries ??= sortAndFilterSftpEntries(
      _entries,
      showHidden: _showHidden,
      sortMode: _sortMode,
    );

    final connecting = widget.isConnecting && _connectedBackend == null;
    final showUtility =
        _hasListing && !connecting && !_notConnected && !_loadError;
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
                        child: _buildTopBar(
                          palette,
                          connecting: connecting,
                          count: showUtility ? visible.length : null,
                        ),
                      ),
                    ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: () => _navigateTo(_currentPath),
                        color: palette.accent,
                        child: CustomScrollView(
                          controller: _directoryScroll,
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
                                    if (_hasListing) ...[
                                      _buildPathBar(palette),
                                      if (showUtility && !_editingPath)
                                        _buildDirectoryTools(
                                          palette,
                                          visible.length,
                                        ),
                                      if (_loading)
                                        const LinearProgressIndicator(
                                          minHeight: 2,
                                        ),
                                    ],
                                    const SizedBox(height: 2),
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
                        position:
                            Tween<Offset>(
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

  Widget _buildTopBar(
    TermxPalette palette, {
    required bool connecting,
    required int? count,
  }) {
    final l10n = context.l10n;
    final ready = _hasListing && !connecting && !_notConnected && !_loading;
    final title = SessionTitle(
      host: widget.host.name,
      session: widget.label,
      foreground: palette.ink,
      muted: palette.ink3,
    );
    final scope = FileSessionScope.of(context);
    return SizedBox(
      height: TermxSizes.topBar,
      child: Row(
        children: [
          IconButton(
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: const LineIcon(Glyph.back),
            onPressed: widget.onBack,
          ),
          Expanded(child: scope?.title(title, palette.ink2) ?? title),
          IconButton(
            tooltip: l10n.toggleHiddenFiles,
            icon: LineIcon(
              _showHidden ? Glyph.eyeOff : Glyph.eye,
              size: 19,
              color: _showHidden ? palette.accent : palette.ink2,
            ),
            onPressed: count == null
                ? null
                : () => setState(() {
                    _showHidden = !_showHidden;
                    _visibleEntries = null;
                  }),
          ),
          PopupMenuButton<_RemoteItemAction>(
            enabled: ready && _xferLabel == null,
            tooltip: l10n.newItem,
            icon: const LineIcon(Glyph.filePlus),
            onSelected: _editRemoteItem,
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _RemoteItemAction.folder,
                child: Row(
                  children: [
                    Icon(
                      Icons.create_new_folder_outlined,
                      color: palette.accent,
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Flexible(child: Text(l10n.newFolder)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: _RemoteItemAction.file,
                child: Row(
                  children: [
                    Icon(
                      Icons.note_add_outlined,
                      color: palette.accent,
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Flexible(child: Text(l10n.newTextFile)),
                  ],
                ),
              ),
            ],
          ),
          if (scope != null)
            IconButton(
              tooltip: l10n.terminalMenu,
              icon: const LineIcon(Glyph.dots, size: 18),
              onPressed: scope.onMenu,
            ),
        ],
      ),
    );
  }

  Widget _buildPathBar(TermxPalette palette) {
    final l10n = context.l10n;
    if (_editingPath) {
      void go() {
        if (_loading) return;
        final value = _pathInput.text;
        if (value.isEmpty || value.contains('\x00')) {
          setState(() => _invalidPath = true);
          _pathFocus.requestFocus();
          return;
        }
        final target = value.startsWith('/')
            ? value
            : joinRemotePath(_currentPath, value);
        unawaited(_navigateTo(normalizeRemotePath(target)));
      }

      return TermxFormField(
        label: l10n.goToDirectory,
        showLabel: false,
        hintText: l10n.goToDirectory,
        controller: _pathInput,
        focusNode: _pathFocus,
        mono: true,
        autofocus: true,
        errorText: _invalidPath ? l10n.invalidPath : null,
        onChanged: (_) {
          if (_invalidPath) setState(() => _invalidPath = false);
        },
        textInputAction: TextInputAction.go,
        onSubmitted: (_) => go(),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: l10n.cancel,
              icon: LineIcon(Glyph.close, size: 16, color: palette.ink2),
              onPressed: () => setState(() => _editingPath = false),
            ),
            IconButton(
              tooltip: l10n.goToDirectory,
              icon: const Icon(Icons.arrow_forward_rounded, size: 20),
              onPressed: _loading ? null : go,
            ),
          ],
        ),
      );
    }
    final crumbs = buildBreadcrumbs(_currentPath);
    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            controller: _breadcrumbScroll,
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < crumbs.length; i++) ...[
                  if (i > 0)
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: palette.ink3,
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
        IconButton(
          tooltip: l10n.goToDirectory,
          icon: LineIcon(Glyph.pencil, size: 17, color: palette.ink2),
          onPressed: _hasListing
              ? () {
                  _pathInput.value = TextEditingValue(
                    text: _currentPath,
                    selection: TextSelection(
                      baseOffset: 0,
                      extentOffset: _currentPath.length,
                    ),
                  );
                  setState(() {
                    _editingPath = true;
                    _invalidPath = false;
                  });
                }
              : null,
        ),
      ],
    );
  }

  Widget _buildDirectoryTools(TermxPalette palette, int count) {
    final l = context.l10n;
    final byName = _sortMode == SftpSortMode.name;
    return Row(
      children: [
        Tooltip(
          message: byName ? l.sortBySize : l.sortByName,
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: palette.ink3,
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            onPressed: () => setState(() {
              _sortMode = byName ? SftpSortMode.size : SftpSortMode.name;
              _visibleEntries = null;
            }),
            iconAlignment: IconAlignment.end,
            icon: Icon(
              byName
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              size: 13,
            ),
            label: Text(
              byName ? l.fieldName : l.sizeLabel,
              style: TermxTypography.caption(palette.ink3),
            ),
          ),
        ),
        const Spacer(),
        Text(
          l.sftpItemCount(count),
          style: TermxTypography.caption(palette.ink3),
        ),
        IconButton(
          tooltip: l.uploadLocalFile,
          icon: const Icon(Icons.file_upload_outlined, size: 19),
          onPressed: !_loading && _xferLabel == null ? _uploadLocalFile : null,
        ),
      ],
    );
  }

  Widget _buildFileSliver(
    TermxPalette palette,
    List<SftpEntry> visible, {
    required bool connecting,
  }) {
    final l10n = context.l10n;
    if ((_loading && !_hasListing) || connecting) {
      return SliverToBoxAdapter(
        child: TermxCard(
          child: TermxListState(
            message: connecting ? l10n.sftpConnecting : l10n.loading,
          ),
        ),
      );
    }

    if (_notConnected || _loadError) {
      final reconnect = _notConnected && widget.onReconnect != null;
      return SliverToBoxAdapter(
        child: TermxCard(
          child: TermxListState(
            message: _notConnected
                ? widget.errorMessage ?? l10n.sftpNotConnected
                : l10n.sftpLoadFailed,
            icon: _notConnected
                ? Icons.cloud_off_rounded
                : Icons.folder_off_outlined,
            action: reconnect ? l10n.reconnect : l10n.retry,
            onRetry: reconnect
                ? widget.onReconnect
                : () => unawaited(
                    _loadDirectory(path: _resumePath, initial: true),
                  ),
          ),
        ),
      );
    }

    if (visible.isEmpty) {
      return SliverToBoxAdapter(
        child: TermxCard(
          padding: const EdgeInsets.symmetric(
            horizontal: TermxSpacing.cardP,
            vertical: TermxSpacing.s6,
          ),
          child: Column(
            children: [
              Icon(Icons.folder_open_rounded, size: 34, color: palette.ink3),
              const SizedBox(height: 10),
              Text(
                _entries.isNotEmpty ? l10n.onlyHiddenFiles : l10n.sftpEmptyDir,
                textAlign: TextAlign.center,
                style: TermxTypography.body(palette.ink2),
              ),
              if (_entries.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() {
                    _showHidden = true;
                    _visibleEntries = null;
                  }),
                  child: Text(
                    l10n.showHidden,
                    style: TermxTypography.sub(palette.accent),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return SliverList.builder(
      itemCount: visible.length,
      itemBuilder: (context, index) {
        final entry = visible[index];
        return _FileRow(
          key: ValueKey(entry.fullPath),
          entry: entry,
          onTap: () => _openEntry(entry),
          onLongPress: () => _showEntryActions(entry),
        );
      },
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
        color: Colors.transparent,
        borderRadius: TermxRadius.brPill,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            TermxFeedback.selection(context);
            onTap();
          },
          child: Container(
            constraints: const BoxConstraints(minWidth: 37, minHeight: 46),
            padding: EdgeInsets.symmetric(
              horizontal: isCurrent ? TermxSpacing.s25 : TermxSpacing.s15,
            ),
            alignment: Alignment.center,
            child: label == '/'
                ? Semantics(
                    label: '/',
                    child: LineIcon(
                      Glyph.folder,
                      size: 19,
                      color: palette.ink3,
                    ),
                  )
                : Text(
                    label,
                    style: TermxTypography.mono(
                      fontSize: 14,
                      fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
                      color: isCurrent ? palette.ink2 : palette.ink3,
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
    super.key,
    required this.entry,
    required this.onTap,
    required this.onLongPress,
  });

  final SftpEntry entry;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final l10n = context.l10n;
    final hidden = entry.isHidden;
    final mtime = entry.modifiedLabel(l10n);
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: TermxRadius.brSm,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: TermxSizes.fileRow),
        child: Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Row(
            children: [
              FileGlyph(entry, size: 25),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  entry.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TermxTypography.body(
                    hidden ? palette.ink3 : palette.ink,
                    weight: FontWeight.w500,
                  ).copyWith(fontSize: 16, letterSpacing: -.3),
                ),
              ),
              const SizedBox(width: 8),
              if (entry.isDirectory)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: palette.outline,
                    size: 18,
                  ),
                )
              else
                Tooltip(
                  message: l10n.fileActions(entry.name),
                  child: InkWell(
                    onTap: onLongPress,
                    borderRadius: TermxRadius.brSm,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 46,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Align(
                          alignment: Alignment.centerRight,
                          widthFactor: 1,
                          child: Semantics(
                            hint: mtime,
                            child: Text(
                              entry.sizeLabel.isEmpty ? '···' : entry.sizeLabel,
                              style: TermxTypography.mono(
                                color: palette.ink3,
                                fontSize: 12,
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
        ),
      ),
    );
  }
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
                widthFactor: progress.clamp(0.0, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    color: palette.accent,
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

class _RemoteItemEditor extends StatefulWidget {
  const _RemoteItemEditor({
    required this.action,
    required this.hostName,
    required this.isDirectory,
    required this.directory,
    required this.submit,
    this.initialName,
  });
  final _RemoteItemAction action;
  final String hostName;
  final bool isDirectory;
  final String directory;
  final String? initialName;
  final Future<void> Function(String name, String content) submit;
  @override
  State<_RemoteItemEditor> createState() => _RemoteItemEditorState();
}

class _RemoteItemEditorState extends State<_RemoteItemEditor> {
  final _nameFocus = FocusNode();
  late final _name = TextEditingController(text: widget.initialName)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: _initialSelectionEnd,
    );

  // Keep a filename extension when the selected stem is replaced.
  int get _initialSelectionEnd {
    final name = widget.initialName ?? '';
    final dot = name.lastIndexOf('.');
    return !widget.isDirectory && dot > 0 && dot < name.length - 1
        ? dot
        : name.length;
  }

  final _content = DocumentController();
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _nameFocus.dispose();
    _name.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _requestClose() async {
    if (_busy) return;
    final hasDraft =
        widget.action == _RemoteItemAction.file &&
        (_name.text.isNotEmpty || _content.text.isNotEmpty);
    if (hasDraft) {
      final l10n = context.l10n;
      final discard = await showTermxConfirmSheet(
        context,
        title: l10n.confirmDiscardEditTitle,
        confirmLabel: l10n.discard,
        destructive: true,
      );
      if (!discard || !mounted) return;
    }
    Navigator.pop(context);
  }

  Future<void> _save() async {
    if (_busy) return;
    final name = _name.text;
    final l10n = context.l10n;
    if (name == widget.initialName) {
      Navigator.pop(context);
      return;
    }
    if (!isRemoteFileName(name)) {
      setState(() => _error = l10n.invalidName(_name.text));
      _nameFocus.requestFocus();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.submit(name, _content.text);
      if (mounted) Navigator.pop(context, name);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error is SftpDestinationExists
            ? l10n.sftpNameExists(name)
            : switch (widget.action) {
                _RemoteItemAction.folder => l10n.folderCreateFailed(name),
                _RemoteItemAction.file => l10n.uploadFailed(name),
                _RemoteItemAction.rename => l10n.renameFailed(name),
              };
      });
      if (error is SftpDestinationExists) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _nameFocus.requestFocus();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (widget.action == _RemoteItemAction.file) {
      final p = TermxPalette.of(context);
      return PopScope<String>(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_requestClose());
        },
        child: FileScaffold(
          title: l10n.newTextFile,
          hasDraft: () => _name.text.isNotEmpty || _content.text.isNotEmpty,
          saving: () => _busy,
          nameField: TextField(
            controller: _name,
            focusNode: _nameFocus,
            autofocus: true,
            readOnly: _busy,
            enableIMEPersonalizedLearning: false,
            autocorrect: false,
            smartDashesType: SmartDashesType.disabled,
            smartQuotesType: SmartQuotesType.disabled,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            onEditingComplete: () {
              if (!isRemoteFileName(_name.text)) {
                setState(() => _error = l10n.invalidName(_name.text));
                return;
              }
              _content.startEditing();
            },
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            style: TermxTypography.section(p.ink),
            decoration: InputDecoration(
              hintText: l10n.fileName,
              isDense: true,
              filled: false,
              contentPadding: const EdgeInsets.only(bottom: 3),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
          subtitle: '${widget.hostName} · ${widget.directory}',
          onBack: _requestClose,
          actions: [
            TextButton(
              onPressed: _busy ? null : _save,
              child: Text(
                l10n.create,
                style: TermxTypography.body(p.accent, weight: FontWeight.w600),
              ),
            ),
          ],
          notice: _error,
          isError: true,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_busy) const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: Semantics(
                  label: l10n.fileContent,
                  child: DocumentEditor(controller: _content, editable: !_busy),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final folder = widget.action == _RemoteItemAction.folder;
    return PopScope<String>(
      canPop: !_busy,
      child: TermxSheetFrame(
        title: folder ? l10n.newFolder : l10n.renameItem,
        subtitle: widget.directory,
        closeEnabled: !_busy,
        footer: TermxPrimaryButton(
          label: folder ? l10n.create : l10n.save,
          onPressed: _busy ? null : _save,
        ),
        child: TermxFormGroup(
          children: [
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            TermxFormField(
              label: folder || widget.isDirectory
                  ? l10n.folderName
                  : l10n.fileName,
              controller: _name,
              focusNode: _nameFocus,
              enabled: !_busy,
              errorText: _error,
              mono: true,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
          ],
        ),
      ),
    );
  }
}
