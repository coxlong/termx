import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../host_store.dart';
import '../ssh_connection.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import 'file_preview_sheet.dart';
import 'sftp_service.dart';

/// Full-Screen Depth-Slide SFTP File Workspace (v0.4.0).
/// Mainstream unified file list (folders first, files below, no search bar,
/// no separate 2-col folder grid, default-hidden dotfiles with Eye toggle).
class SftpPane extends StatefulWidget {
  const SftpPane({
    super.key,
    required this.host,
    required this.isConnected,
    required this.getLease,
    required this.onBackToTerminal,
    this.onTailInTerminal,
    this.backendOverride,
    this.initialShowHidden = false,
  });

  final HostProfile host;
  final bool isConnected;
  final SshClientLease? Function() getLease;
  final VoidCallback onBackToTerminal;
  final void Function(String remotePath)? onTailInTerminal;
  final SftpBackend? backendOverride;
  final bool initialShowHidden;

  @override
  State<SftpPane> createState() => SftpPaneState();
}

class SftpPaneState extends State<SftpPane> {
  SftpBackend? _backend;
  SshClientLease? _boundLease;

  String _currentPath = '/';
  List<SftpEntry> _entries = const [];
  bool _loading = true;
  String? _error;

  late bool _showHidden = widget.initialShowHidden;
  SftpSortMode _sortMode = SftpSortMode.name;

  // Floating transfer pill state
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
    if (widget.backendOverride == null) {
      unawaited(_backend?.close());
    }
    super.dispose();
  }

  Future<SftpBackend?> _ensureBackend() async {
    if (widget.backendOverride != null) {
      return _backend = widget.backendOverride;
    }
    final lease = widget.getLease();
    if (lease == null || !lease.isAlive) {
      return null;
    }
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
      _error = null;
    });
    final backend = await _ensureBackend();
    if (backend == null) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _entries = const [];
        _error = '当前主机尚未建立 SSH 连接，连接后即可浏览远端文件。';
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
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '无法打开 SFTP 目录，请检查服务器是否启用了 SFTP 子系统。';
      });
    }
  }

  Future<void> _navigateTo(String path) async {
    final backend = await _ensureBackend();
    if (backend == null) return;
    final target = normalizeRemotePath(path);
    setState(() {
      _loading = true;
      _error = null;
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
      showTermxToast(context, '无法访问目录 $target');
    }
  }

  Future<void> _downloadEntry(SftpEntry entry) async {
    final backend = await _ensureBackend();
    if (backend == null) return;
    setState(() {
      _xferLabel = '正在下载 ${entry.name}';
      _xferProgress = 0.12;
    });
    try {
      final bytes = await backend.readFileBytes(
        entry.fullPath,
        maxBytes: 8 * 1024 * 1024,
        onProgress: (p) {
          if (mounted) setState(() => _xferProgress = p);
        },
      );
      final saved = await saveDownloadedBytes(entry.name, bytes);
      if (!mounted) return;
      setState(() => _xferLabel = null);
      showTermxToast(context, '已下载 ${entry.name}（${saved.path}）');
    } catch (_) {
      if (!mounted) return;
      setState(() => _xferLabel = null);
      showTermxToast(context, '下载 ${entry.name} 失败');
    }
  }

  Future<void> _saveEditedEntry(SftpEntry entry, Uint8List bytes) async {
    final backend = await _ensureBackend();
    if (backend == null) return;
    setState(() {
      _xferLabel = '正在上传 ${entry.name}';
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
      showTermxToast(context, '已保存并上传 ${entry.name}');
      unawaited(_navigateTo(_currentPath));
    } catch (_) {
      if (mounted) setState(() => _xferLabel = null);
      rethrow;
    }
  }

  Future<void> _promptNewFileOrFolder() async {
    final backend = await _ensureBackend();
    if (backend == null || !mounted) return;
    final created = await showTermxSheet<({bool isDir, String name, String content})>(
      context,
      builder: (_) => _CreateRemoteItemSheet(currentPath: _currentPath),
    );
    if (created == null || !mounted) return;
    final targetPath = joinRemotePath(_currentPath, created.name);
    if (created.isDir) {
      try {
        await backend.makeDirectory(targetPath);
        if (!mounted) return;
        showTermxToast(context, '已新建目录 ${created.name}');
        await _navigateTo(_currentPath);
      } catch (_) {
        if (mounted) showTermxToast(context, '无法新建目录 ${created.name}');
      }
      return;
    }
    setState(() {
      _xferLabel = '正在上传 ${created.name}';
      _xferProgress = 0.2;
    });
    try {
      await backend.writeFileBytes(
        targetPath,
        Uint8List.fromList(utf8.encode(created.content)),
        onProgress: (p) {
          if (mounted) setState(() => _xferProgress = p);
        },
      );
      if (!mounted) return;
      setState(() => _xferLabel = null);
      showTermxToast(context, '已上传 ${created.name}');
      await _navigateTo(_currentPath);
    } catch (_) {
      if (mounted) {
        setState(() => _xferLabel = null);
        showTermxToast(context, '上传 ${created.name} 失败');
      }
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
                bottom: TermxSpacing.s5,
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
    return Container(
      height: TermxSizes.topBar,
      padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Tooltip(
            message: '返回终端',
            child: InkWell(
              onTap: widget.onBackToTerminal,
              borderRadius: TermxRadius.brPill,
              child: SizedBox(
                width: TermxSizes.topIconBtn,
                height: TermxSizes.topIconBtn,
                child: Icon(
                  Icons.chevron_left_rounded,
                  size: 24,
                  color: palette.ink2,
                ),
              ),
            ),
          ),
          Flexible(
            child: GestureDetector(
              onTap: widget.onBackToTerminal,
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
                    ),
                    const SizedBox(width: 6),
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
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '/',
                        style: TermxTypography.meta(
                          palette.ink.withValues(alpha: 0.3),
                        ),
                      ),
                    ),
                    Text(
                      'sftp',
                      style: TermxTypography.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: palette.ink3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Tooltip(
            message: '新建 / 上传',
            child: Material(
              color: palette.accentSoft,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _promptNewFileOrFolder,
                child: SizedBox(
                  width: TermxSizes.topActionAccent,
                  height: TermxSizes.topActionAccent,
                  child: Icon(
                    Icons.file_upload_outlined,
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

  /// Sleek 1-row dark terminal path bar (.sftp-pathbar) — zero search box!
  Widget _buildPathBar(TermxPalette palette) {
    final segments = _currentPath
        .split('/')
        .where((s) => s.isNotEmpty)
        .toList();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: palette.heroGradient,
        borderRadius: TermxRadius.brLg,
        border: Border.all(color: palette.heroRing),
        boxShadow: palette.heroShadow,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Text(
              '${widget.host.username}@${widget.host.name}',
              style: TermxTypography.mono(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: palette.heroUser,
              ),
            ),
            Text(
              ' : ',
              style: TermxTypography.mono(
                fontSize: 12,
                color: palette.heroMuted,
              ),
            ),
            _PathCrumb(
              label: '/',
              isCurrent: segments.isEmpty,
              onTap: () => unawaited(_navigateTo('/')),
            ),
            for (var i = 0; i < segments.length; i++) ...[
              if (i > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    '/',
                    style: TermxTypography.mono(
                      fontSize: 11,
                      color: palette.heroMuted.withValues(alpha: 0.45),
                    ),
                  ),
                ),
              _PathCrumb(
                label: segments[i],
                isCurrent: i == segments.length - 1,
                onTap: () {
                  final target = '/${segments.sublist(0, i + 1).join('/')}';
                  unawaited(_navigateTo(target));
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Lightweight utility strip: visible count · Eye toggle (default OFF) · Sort toggle.
  Widget _buildUtilityBar(TermxPalette palette, int count) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s1),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '$count 项',
            style: TermxTypography.meta(
              palette.ink3,
              weight: FontWeight.w500,
              tabular: true,
            ).copyWith(fontSize: 12),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: _showHidden ? '隐藏点文件' : '显示隐藏文件',
                child: Material(
                  color: _showHidden ? palette.accentSoft : palette.card,
                  borderRadius: TermxRadius.brPill,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => setState(() => _showHidden = !_showHidden),
                    child: Container(
                      width: 34,
                      height: TermxSizes.sessionChipHeight,
                      decoration: BoxDecoration(
                        borderRadius: TermxRadius.brPill,
                        border: _showHidden ? null : palette.cardBorder,
                        boxShadow: _showHidden ? null : palette.cardShadow,
                      ),
                      alignment: Alignment.center,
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
              const SizedBox(width: 6),
              Material(
                color: palette.card,
                borderRadius: TermxRadius.brPill,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => setState(
                    () => _sortMode = _sortMode == SftpSortMode.name
                        ? SftpSortMode.size
                        : SftpSortMode.name,
                  ),
                  child: Container(
                    height: TermxSizes.sessionChipHeight,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      borderRadius: TermxRadius.brPill,
                      border: palette.cardBorder,
                      boxShadow: palette.cardShadow,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _sortMode == SftpSortMode.name ? '按名称' : '按大小',
                      style: TermxTypography.meta(
                        palette.ink2,
                        weight: FontWeight.w500,
                      ).copyWith(fontSize: 12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Mainstream unified soft file sheet (.file-sheet): `..` → Directories → Files.
  Widget _buildFileSheet(TermxPalette palette, List<SftpEntry> visible) {
    if (_loading) {
      return Container(
        height: 180,
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: TermxRadius.brXl,
          border: palette.cardBorder,
          boxShadow: palette.cardShadow,
        ),
        alignment: Alignment.center,
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: palette.accent,
          ),
        ),
      );
    }

    if (_error != null) {
      return Container(
        padding: TermxSpacing.cardPadding,
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: TermxRadius.brXl,
          border: palette.cardBorder,
          boxShadow: palette.cardShadow,
        ),
        child: Column(
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TermxTypography.sub(
                palette.ink2,
                height: TermxTypography.lhProse,
              ),
            ),
            const SizedBox(height: TermxSpacing.s3),
            TextButton(
              onPressed: () => unawaited(_initAndLoad()),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }

    final showParent = _currentPath != '/';
    final rows = <Widget>[
      if (showParent)
        _FileRow(
          icon: Icons.chevron_left_rounded,
          isDir: false,
          isHidden: false,
          name: '..',
          meta: '返回上级目录',
          onTap: () => unawaited(_navigateTo(parentRemotePath(_currentPath))),
        ),
      for (final entry in visible)
        _FileRow(
          icon: _iconFor(entry.kind),
          isDir: entry.isDirectory,
          isHidden: entry.isHidden,
          name: entry.isDirectory ? '${entry.name}/' : entry.name,
          meta: '${entry.modifiedLabel} · ${entry.permissions}',
          sizeLabel: entry.sizeLabel,
          onTap: () => _openEntry(entry),
          onDownload: entry.isDirectory
              ? null
              : () => unawaited(_downloadEntry(entry)),
        ),
    ];

    if (rows.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(
          vertical: TermxSpacing.s6,
          horizontal: TermxSpacing.cardP,
        ),
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: TermxRadius.brXl,
          border: palette.cardBorder,
          boxShadow: palette.cardShadow,
        ),
        alignment: Alignment.center,
        child: Text(
          '当前目录为空',
          style: TermxTypography.sub(palette.ink3),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        vertical: TermxSpacing.s1,
        horizontal: TermxSpacing.cardP,
      ),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: TermxRadius.brXl,
        border: palette.cardBorder,
        boxShadow: palette.cardShadow,
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.only(left: 45),
                child: Divider(
                  height: 1,
                  thickness: 1,
                  color: palette.hairline,
                ),
              ),
            rows[i],
          ],
        ],
      ),
    );
  }

  IconData _iconFor(SftpEntryKind kind) => switch (kind) {
    SftpEntryKind.dir => Icons.folder_outlined,
    SftpEntryKind.code => Icons.code_rounded,
    SftpEntryKind.image => Icons.image_outlined,
    SftpEntryKind.archive => Icons.inventory_2_outlined,
    SftpEntryKind.log || SftpEntryKind.file => Icons.description_outlined,
  };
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
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 24,
        padding: EdgeInsets.symmetric(horizontal: isCurrent ? 9 : 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isCurrent
              ? Colors.white.withValues(alpha: 0.11)
              : Colors.transparent,
          borderRadius: TermxRadius.brPill,
        ),
        child: Text(
          label,
          style: TermxTypography.mono(
            fontSize: 12,
            fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
            color: isCurrent ? palette.heroPath : palette.heroMuted,
          ),
        ),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.icon,
    required this.isDir,
    required this.isHidden,
    required this.name,
    required this.meta,
    required this.onTap,
    this.sizeLabel,
    this.onDownload,
  });

  final IconData icon;
  final bool isDir;
  final bool isHidden;
  final String name;
  final String meta;
  final String? sizeLabel;
  final VoidCallback onTap;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final iconBg = isDir
        ? (isHidden ? palette.chipBg : palette.accentSoft)
        : palette.chipBg;
    final iconFg = isDir ? palette.accent : palette.ink2;

    return InkWell(
      onTap: onTap,
      borderRadius: TermxRadius.brMd,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: TermxSizes.fileRowMinHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              Container(
                width: TermxSizes.fileIconBox,
                height: TermxSizes.fileIconBox,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: TermxRadius.brXs,
                  border: isHidden
                      ? Border.all(color: palette.outline, width: 1)
                      : null,
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: TermxSizes.iconMd, color: iconFg),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TermxTypography.mono(
                        fontSize: TermxTypography.subSize,
                        fontWeight: isHidden
                            ? FontWeight.w500
                            : FontWeight.w600,
                        color: isHidden ? palette.ink2 : palette.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TermxTypography.mono(
                        fontSize: TermxTypography.metaSize,
                        color: palette.ink3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (isDir)
                SizedBox(
                  width: 22,
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: TermxSizes.iconStd,
                    color: palette.ink3.withValues(alpha: 0.7),
                  ),
                )
              else if (sizeLabel != null && sizeLabel!.isNotEmpty) ...[
                Text(
                  sizeLabel!,
                  style: TermxTypography.mono(
                    fontSize: 11.5,
                    color: palette.ink2,
                    tabular: true,
                  ),
                ),
                if (onDownload != null) ...[
                  const SizedBox(width: 4),
                  Tooltip(
                    message: '下载',
                    child: InkWell(
                      onTap: onDownload,
                      borderRadius: TermxRadius.brPill,
                      child: SizedBox(
                        width: TermxSizes.dockActBtn,
                        height: TermxSizes.dockActBtn,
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: TermxRadius.brXl,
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
                  fontWeight: FontWeight.w700,
                  color: palette.accent,
                  tabular: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: TermxSpacing.s2),
          Container(
            height: 6,
            decoration: BoxDecoration(
              color: palette.chipBg,
              borderRadius: TermxRadius.brPill,
            ),
            clipBehavior: Clip.antiAlias,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: progress.clamp(0.0, 1.0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: palette.accentGradient,
                    borderRadius: TermxRadius.brPill,
                  ),
                  child: const SizedBox.expand(),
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
  const _CreateRemoteItemSheet({required this.currentPath});

  final String currentPath;

  @override
  State<_CreateRemoteItemSheet> createState() => _CreateRemoteItemSheetState();
}

class _CreateRemoteItemSheetState extends State<_CreateRemoteItemSheet> {
  final _name = TextEditingController();
  final _content = TextEditingController();
  bool _isDir = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _content.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _name.text.trim();
    if (trimmed.isEmpty || trimmed.contains('/')) {
      setState(() => _error = '请输入有效的文件或目录名（不能包含 /）');
      return;
    }
    Navigator.of(
      context,
    ).pop((isDir: _isDir, name: trimmed, content: _content.text));
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return TermxSheetFrame(
      title: '新建 / 上传',
      subtitle: widget.currentPath,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TermxPillSegmentedControl<bool>(
            value: _isDir,
            options: const [(false, '新建文本文件', null), (true, '新建目录', null)],
            onChanged: (v) => setState(() => _isDir = v),
          ),
          const SizedBox(height: TermxSpacing.stackGap),
          TextField(
            controller: _name,
            autofocus: true,
            autocorrect: false,
            style: TermxTypography.mono(
              fontSize: TermxTypography.bodySize,
              color: palette.ink,
            ),
            decoration: InputDecoration(
              labelText: _isDir ? '目录名' : '文件名',
              hintText: _isDir ? 'logs' : 'notes.txt',
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          if (!_isDir) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            TextField(
              controller: _content,
              maxLines: 5,
              minLines: 3,
              autocorrect: false,
              style: TermxTypography.mono(
                fontSize: 12,
                color: palette.ink,
              ),
              decoration: const InputDecoration(
                labelText: '文件内容（选填）',
                alignLabelWithHint: true,
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: TermxSpacing.s2),
            Text(_error!, style: TermxTypography.sub(palette.danger)),
          ],
          const SizedBox(height: TermxSpacing.s4),
          TermxPrimaryButton(
            label: _isDir ? '创建目录' : '创建并上传',
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
