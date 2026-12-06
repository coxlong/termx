import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'host_editor.dart';
import 'host_store.dart';
import 'settings_sheet.dart';
import 'settings_store.dart';
import 'terminal_page.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';
import 'ui/swipeable_host_row.dart';

enum _HostAction {
  newSession,
  openMonitor,
  openSftp,
  togglePin,
  copyAddress,
  edit,
  forgetKey,
  forgetPassword,
  forgetFingerprint,
  delete,
}

class HostList extends StatefulWidget {
  const HostList({
    super.key,
    required this.store,
    this.settingsController,
  });

  final HostStore store;
  final SettingsController? settingsController;

  @override
  State<HostList> createState() => _HostListState();
}

class _HostListState extends State<HostList> {
  final _workspace = GlobalKey<TerminalWorkspaceState>();
  SettingsController? _fallbackSettings;

  List<HostProfile>? _hosts;
  bool _loadFailed = false;
  bool _saving = false;
  bool _showingTerminals = false;
  String? _swipedHostId;
  Future<void> _pendingHostMutation = Future.value();

  SettingsController get _settings =>
      widget.settingsController ??
      (_fallbackSettings ??= SettingsController(persist: false));

  void _clearSwipe() {
    if (_swipedHostId != null) {
      setState(() => _swipedHostId = null);
    }
  }

  void _showHosts() => setState(() {
    _showingTerminals = false;
    _swipedHostId = null;
  });

  void _onTabsChanged() {
    if (mounted) setState(() {});
  }

  void _openHost(HostProfile host) {
    _clearSwipe();
    _workspace.currentState!.openHost(host);
    setState(() => _showingTerminals = true);
  }

  void _openHostSession(HostProfile host, String? tmuxSession) {
    _clearSwipe();
    _workspace.currentState!.openHostSession(host, tmuxSession);
    setState(() => _showingTerminals = true);
  }

  void _openHostMonitor(HostProfile host) {
    _clearSwipe();
    setState(() => _showingTerminals = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _workspace.currentState?.openHostMonitor(host);
      }
    });
  }

  void _openHostSftp(HostProfile host) {
    _clearSwipe();
    setState(() => _showingTerminals = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _workspace.currentState?.openHostSftp(host);
      }
    });
  }

  void _openNewSession(HostProfile host) {
    _clearSwipe();
    setState(() => _showingTerminals = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _workspace.currentState?.openNewSessionForHost(host);
      }
    });
  }

  Future<void> _enqueueHostMutation(Future<void> Function() action) {
    final run = _pendingHostMutation.then((_) => action());
    _pendingHostMutation = run.catchError((Object _) {});
    return run;
  }

  Future<void> _saveTransformed(
    List<HostProfile> Function(List<HostProfile> current) transform,
  ) => _enqueueHostMutation(() async {
    final current = _hosts;
    if (current == null) return;
    final next = transform(current);
    await widget.store.saveHosts(next);
    if (mounted) setState(() => _hosts = next);
  });

  Future<void> _onHostConnected(HostProfile connectedHost) async {
    if (connectedHost.isTemporary) return;
    try {
      await _saveTransformed((hosts) {
        final index = hosts.indexWhere((h) => h.id == connectedHost.id);
        if (index == -1) return hosts;
        return [
          for (var i = 0; i < hosts.length; i++)
            if (i == index)
              hosts[i].copyWith(lastConnectedAt: DateTime.now())
            else
              hosts[i],
        ];
      });
    } catch (_) {
      // Non-fatal metadata update.
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _fallbackSettings?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadFailed = false);
    try {
      final hosts = await widget.store.loadHosts();
      if (mounted) setState(() => _hosts = hosts);
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<void> _update(Future<void> Function() update) async {
    setState(() => _saving = true);
    try {
      await update();
    } catch (_) {
      if (!mounted) return;
      showTermxToast(context, '无法更新本机记录，请重试。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit([HostProfile? previous]) async {
    _clearSwipe();
    var hasSavedKey = false;
    if (previous != null && previous.authMethod == AuthMethod.privateKey) {
      try {
        hasSavedKey = (await widget.store.readPrivateKey(previous)) != null;
      } catch (_) {
        hasSavedKey = false;
      }
    }
    if (!mounted) return;
    final result = await Navigator.of(context).push<HostEditorResult>(
      MaterialPageRoute(
        builder: (_) => HostEditorPage(
          host: previous,
          hasSavedPrivateKey: hasSavedKey,
          defaultUseTmux: _settings.settings.defaultTmux,
        ),
      ),
    );
    if (result == null || !mounted) return;
    final host = result.profile;
    await _update(() async {
      if (previous == null) {
        if (result.privateKeyToSave != null) {
          await widget.store.rememberPrivateKey(host, result.privateKeyToSave!);
        }
        await _saveTransformed((hosts) => [...hosts, host]);
        return;
      }
      final connectionChanged = !host.hasSameConnectionAs(previous);
      if (!connectionChanged && result.forgetSavedPrivateKey) {
        await widget.store.forgetPrivateKey(previous);
      }
      if (result.privateKeyToSave != null) {
        await widget.store.rememberPrivateKey(host, result.privateKeyToSave!);
      }
      await _saveTransformed(
        (hosts) => [
          for (final item in hosts)
            if (item.id == host.id) host else item,
        ],
      );
      _workspace.currentState?.updateHost(host);
      if (result.forgetSavedPrivateKey || result.privateKeyToSave != null) {
        _workspace.currentState?.clearHostCredentials(host.id);
      }
      if (connectionChanged) {
        try {
          if (previous.authMethod == AuthMethod.password) {
            await widget.store.forgetPassword(previous);
          } else {
            await widget.store.forgetPrivateKey(previous);
          }
        } catch (_) {
          if (!mounted) return;
          showTermxToast(context, '主机已更新，但无法清除旧连接的凭据。');
        }
      }
    });
  }

  Future<void> _quickConnect() async {
    _clearSwipe();
    final profile = await showTermxSheet<HostProfile>(
      context,
      builder: (_) =>
          _QuickConnectSheet(defaultUseTmux: _settings.settings.defaultTmux),
    );
    if (profile == null || !mounted) return;
    _openHost(profile);
  }

  Future<void> _showHostActionsSheet(HostProfile host) async {
    _clearSwipe();
    final action = await showTermxSheet<_HostAction>(
      context,
      builder: (sheetCtx) => TermxSheetFrame(
        title: host.name,
        subtitle: host.address,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TermxSettingsGroup(
              children: [
                TermxSettingsRow(
                  label: '打开 / 新建会话',
                  onTap: () => Navigator.pop(sheetCtx, _HostAction.newSession),
                ),
                TermxSettingsRow(
                  label: '服务器状态',
                  onTap: () => Navigator.pop(sheetCtx, _HostAction.openMonitor),
                ),
                TermxSettingsRow(
                  label: '文件管理（SFTP）',
                  onTap: () => Navigator.pop(sheetCtx, _HostAction.openSftp),
                ),
                TermxSettingsRow(
                  label: host.pinned ? '取消置顶' : '置顶主机',
                  onTap: () => Navigator.pop(sheetCtx, _HostAction.togglePin),
                ),
                TermxSettingsRow(
                  label: '复制 SSH 命令',
                  onTap: () => Navigator.pop(sheetCtx, _HostAction.copyAddress),
                ),
                TermxSettingsRow(
                  label: '编辑',
                  onTap: () => Navigator.pop(sheetCtx, _HostAction.edit),
                ),
                if (host.authMethod == AuthMethod.privateKey)
                  TermxSettingsRow(
                    label: '清除保存的私钥',
                    onTap: () => Navigator.pop(sheetCtx, _HostAction.forgetKey),
                  )
                else
                  TermxSettingsRow(
                    label: '清除保存的密码',
                    onTap: () =>
                        Navigator.pop(sheetCtx, _HostAction.forgetPassword),
                  ),
                TermxSettingsRow(
                  label: '清除服务器指纹',
                  onTap: () =>
                      Navigator.pop(sheetCtx, _HostAction.forgetFingerprint),
                ),
              ],
            ),
            const SizedBox(height: TermxSpacing.stackGap),
            TermxDangerSoftButton(
              label: '删除',
              onPressed: () => Navigator.pop(sheetCtx, _HostAction.delete),
            ),
          ],
        ),
      ),
    );
    if (action != null && mounted) {
      await _selectAction(host, action);
    }
  }

  Future<void> _selectAction(HostProfile host, _HostAction action) async {
    switch (action) {
      case _HostAction.newSession:
        _openNewSession(host);
        return;
      case _HostAction.openMonitor:
        _openHostMonitor(host);
        return;
      case _HostAction.openSftp:
        _openHostSftp(host);
        return;
      case _HostAction.copyAddress:
        await Clipboard.setData(ClipboardData(text: host.sshCommand));
        if (mounted) {
          showTermxToast(context, '已复制连接命令：${host.address}');
        }
        return;
      case _HostAction.togglePin:
        await _update(() async {
          await _saveTransformed(
            (hosts) => [
              for (final item in hosts)
                if (item.id == host.id)
                  item.copyWith(pinned: !item.pinned)
                else
                  item,
            ],
          );
        });
        return;
      case _HostAction.edit:
        await _edit(host);
        return;
      case _HostAction.forgetKey:
      case _HostAction.forgetPassword:
      case _HostAction.forgetFingerprint:
      case _HostAction.delete:
        break;
    }

    final (title, message, isDestructive) = switch (action) {
      _HostAction.forgetKey => ('清除已保存的私钥？', '下次连接时需要重新输入私钥。', false),
      _HostAction.forgetPassword => ('清除已保存的密码？', '下次连接时需要重新输入登录密码。', false),
      _HostAction.forgetFingerprint => (
        '清除服务器指纹？',
        '同一地址和端口的主机将需要重新核对指纹。请先通过可信渠道确认服务器密钥已变更。',
        false,
      ),
      _HostAction.delete => ('删除主机「${host.name}」？', '主机配置与本地保存的凭据将一并移除。', true),
      _ => throw StateError('Unhandled action'),
    };
    if (!mounted) return;
    final palette = TermxPalette.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            style: isDestructive
                ? FilledButton.styleFrom(
                    backgroundColor: palette.danger,
                    foregroundColor: palette.onDanger,
                  )
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _update(() async {
      switch (action) {
        case _HostAction.forgetKey:
          await widget.store.forgetPrivateKey(host);
          _workspace.currentState?.clearHostCredentials(host.id);
        case _HostAction.forgetPassword:
          await widget.store.forgetPassword(host);
          _workspace.currentState?.clearHostCredentials(host.id);
        case _HostAction.forgetFingerprint:
          await widget.store.forgetFingerprint(host);
        case _HostAction.delete:
          try {
            await widget.store.forgetPrivateKey(host);
          } catch (_) {}
          try {
            await widget.store.forgetPassword(host);
          } catch (_) {}
          await _saveTransformed(
            (hosts) => hosts.where((item) => item.id != host.id).toList(),
          );
          _workspace.currentState?.closeHostTabs(host.id);
        default:
          break;
      }
    });
  }

  List<HostProfile> _orderedHosts(List<HostProfile> hosts) {
    final pinned = hosts.where((h) => h.pinned);
    final regular = hosts.where((h) => !h.pinned);
    return [...pinned, ...regular];
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_showingTerminals,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _showingTerminals) _showHosts();
    },
    child: IndexedStack(
      index: _showingTerminals ? 1 : 0,
      sizing: StackFit.expand,
      children: [
        TickerMode(
          enabled: !_showingTerminals,
          child: ExcludeFocus(
            excluding: _showingTerminals,
            child: HeroMode(
              enabled: !_showingTerminals,
              child: _buildHostList(),
            ),
          ),
        ),
        TickerMode(
          enabled: _showingTerminals,
          child: ExcludeFocus(
            excluding: !_showingTerminals,
            child: HeroMode(
              enabled: _showingTerminals,
              child: TerminalWorkspace(
                key: _workspace,
                store: widget.store,
                hosts: _hosts ?? const [],
                settingsController: _settings,
                isVisible: _showingTerminals,
                onShowHosts: _showHosts,
                onTabsChanged: _onTabsChanged,
                onHostConnected: _onHostConnected,
                onAddHost: _edit,
                onEditHost: _edit,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildHostList() {
    final hosts = _hosts;
    final palette = TermxPalette.of(context);
    final workspace = _workspace.currentState;

    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => Scaffold(
        backgroundColor: palette.bg,
        body: TermxCanvasBackground(
          child: Stack(
            fit: StackFit.expand,
            children: [
              SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHomeHeader(palette),
                    Expanded(
                      child: switch (hosts) {
                        null when _loadFailed => Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                size: 36,
                                color: palette.danger,
                              ),
                              const SizedBox(height: TermxSpacing.s3),
                              TextButton(
                                onPressed: _load,
                                child: const Text('读取主机失败，点击重试'),
                              ),
                            ],
                          ),
                        ),
                        null => Center(
                          child: CircularProgressIndicator(
                            color: palette.accent,
                          ),
                        ),
                        [] => _EmptyHostState(
                          onAddHost: _edit,
                          onQuickConnect: _quickConnect,
                        ),
                        _ => _buildHomeContent(hosts, palette, workspace),
                      },
                    ),
                  ],
                ),
              ),
              TermxSafeZoneOverlay(visible: _settings.settings.showSafeZones),
            ],
          ),
        ),
      ),
    );
  }

  /// 50px Home Header (.home-head): Logo + TermX | Settings + Primary Add Circle Buttons.
  Widget _buildHomeHeader(TermxPalette palette) {
    return Container(
      height: TermxSizes.bar,
      padding: const EdgeInsets.fromLTRB(
        TermxSpacing.pagePx,
        0,
        TermxSpacing.s3,
        0,
      ),
      child: Row(
        children: [
          const TermxLogoMark(size: TermxSizes.logoHome),
          const SizedBox(width: 10),
          Text('TermX', style: TermxTypography.title(palette.ink)),
          const Spacer(),
          TermxCircleButton(
            icon: Icons.tune_rounded,
            tooltip: '外观与设置',
            onTap: () {
              _clearSwipe();
              showSettingsSheet(context, controller: _settings);
            },
          ),
          const SizedBox(width: TermxSpacing.s2),
          TermxCircleButton(
            icon: Icons.add_rounded,
            tooltip: '添加主机',
            primary: true,
            onTap: _saving ? null : _edit,
          ),
        ],
      ),
    );
  }

  Widget _buildHomeContent(
    List<HostProfile> hosts,
    TermxPalette palette,
    TerminalWorkspaceState? workspace,
  ) {
    final visible = _orderedHosts(hosts);
    final snapshots = workspace?.tabSnapshots ?? const <WorkspaceTabSnapshot>[];
    final sortedTabs = [...snapshots]
      ..sort((a, b) => (b.isActive ? 1 : 0) - (a.isActive ? 1 : 0));

    final heroTab = sortedTabs.isNotEmpty ? sortedTabs.first : null;
    final miniTabs = sortedTabs.length > 1
        ? sortedTabs.skip(1).take(2).toList()
        : const <WorkspaceTabSnapshot>[];

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _clearSwipe,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollStartNotification &&
              _swipedHostId != null) {
            _clearSwipe();
          }
          return false;
        },
        child: ListView(
          padding: TermxSpacing.homeScrollPadding,
          children: [
            if (heroTab != null) ...[
              _LivingTerminalHero(
                tab: heroTab,
                totalOpenCount: sortedTabs.length,
                onTap: () =>
                    _openHostSession(heroTab.host, heroTab.tmuxSession),
              ),
              if (miniTabs.isNotEmpty) ...[
                const SizedBox(height: TermxSpacing.stackGap),
                Row(
                  children: [
                    for (var i = 0; i < miniTabs.length; i++) ...[
                      if (i > 0) const SizedBox(width: TermxSpacing.itemGap),
                      Expanded(
                        child: _MiniLiveMonitorTile(
                          tab: miniTabs[i],
                          onTap: () => _openHostSession(
                            miniTabs[i].host,
                            miniTabs[i].tmuxSession,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: TermxSpacing.stackGap),
            ],
            // ─── UNIFIED SOFT SCULPTED HOST SHEET (.hosts-sheet) ───
            Container(
              padding: const EdgeInsets.symmetric(vertical: TermxSpacing.s1),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: TermxRadius.brXl,
                border: palette.cardBorder,
                boxShadow: palette.cardShadow,
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < visible.length; i++) ...[
                    if (i > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: TermxSpacing.cardP,
                        ),
                        child: Divider(
                          height: 1,
                          thickness: 1,
                          color: palette.hairline,
                        ),
                      ),
                    _buildHostSheetRow(visible[i], snapshots, palette),
                  ],
                ],
              ),
            ),
            const SizedBox(height: TermxSpacing.s4),
            Center(
              child: Material(
                color: palette.chipBg,
                borderRadius: TermxRadius.brPill,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _saving ? null : _quickConnect,
                  child: Container(
                    height: TermxSizes.quickPillHeight,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          size: TermxSizes.iconMd,
                          color: palette.ink2,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '临时连接',
                          style: TermxTypography.sub(
                            palette.ink2,
                            weight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: TermxSpacing.s4),
          ],
        ),
      ),
    );
  }

  Widget _buildHostSheetRow(
    HostProfile host,
    List<WorkspaceTabSnapshot> allTabs,
    TermxPalette palette,
  ) {
    final hostTabs = allTabs.where((t) => t.host.id == host.id).toList();
    final isLive = hostTabs.any((t) => t.isConnected);
    final isOpen = hostTabs.isNotEmpty;

    final leftContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (isLive) ...[
              const TermxLiveDot(),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text(
                host.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TermxTypography.body(
                  isOpen ? palette.ink : palette.ink2,
                  weight: isOpen ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            if (host.pinned) ...[
              const SizedBox(width: 6),
              Icon(Icons.push_pin_rounded, size: 12, color: palette.ink3),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Text(
          host.note != null ? '${host.address} · ${host.note}' : host.address,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TermxTypography.mono(
            fontSize: TermxTypography.metaSize,
            color: palette.ink3,
          ),
        ),
      ],
    );

    final rightContent = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isOpen)
          Material(
            color: palette.accentSoft,
            borderRadius: TermxRadius.brPill,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _saving ? null : () => _openHost(host),
              child: Container(
                height: TermxSizes.ctrl,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                child: Text(
                  '连接',
                  style: TermxTypography.sub(
                    palette.accent,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          )
        else ...[
          for (final tab in hostTabs.take(2)) ...[
            _HomeSessionChip(
              tab: tab,
              onTap: () => _openHostSession(tab.host, tab.tmuxSession),
            ),
            const SizedBox(width: 5),
          ],
          if (hostTabs.length > 2)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Text(
                '+${hostTabs.length - 2}',
                style: TermxTypography.meta(
                  palette.ink3,
                  weight: FontWeight.w600,
                ),
              ),
            )
          else
            Tooltip(
              message: '打开会话',
              child: Material(
                color: palette.accentSoft,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _saving ? null : () => _openNewSession(host),
                  child: SizedBox(
                    width: TermxSizes.sessionChipHeight,
                    height: TermxSizes.sessionChipHeight,
                    child: Icon(
                      Icons.add_rounded,
                      size: TermxSizes.iconSm,
                      color: palette.accent,
                    ),
                  ),
                ),
              ),
            ),
        ],
        const SizedBox(width: 2),
        Tooltip(
          message: '主机选项',
          child: InkWell(
            onTap: _saving ? null : () => _showHostActionsSheet(host),
            borderRadius: TermxRadius.brPill,
            child: SizedBox(
              width: TermxSizes.dockActBtn,
              height: TermxSizes.dockActBtn,
              child: Icon(
                Icons.more_horiz_rounded,
                size: TermxSizes.iconStd,
                color: palette.ink3,
              ),
            ),
          ),
        ),
      ],
    );

    return SwipeableHostRow(
      isSwiped: _swipedHostId == host.id,
      enabled: !_saving,
      onSwipeChanged: (opened) {
        setState(() => _swipedHostId = opened ? host.id : null);
      },
      onOpenMonitor: () => _openHostMonitor(host),
      onOpenSftp: () => _openHostSftp(host),
      onTapRow: () => _openHost(host),
      onLongPressRow: () => _showHostActionsSheet(host),
      leftContent: leftContent,
      rightContent: rightContent,
    );
  }
}

/// Primary Living Terminal Jewel Hero card on Home (`.live-hero`).
class _LivingTerminalHero extends StatelessWidget {
  const _LivingTerminalHero({
    required this.tab,
    required this.totalOpenCount,
    required this.onTap,
  });

  final WorkspaceTabSnapshot tab;
  final int totalOpenCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final lines = tab.previewLines;

    return Tooltip(
      message: '已打开的会话',
      child: Container(
        decoration: BoxDecoration(
          gradient: palette.heroGradient,
          borderRadius: TermxRadius.brXl,
          border: Border.all(color: palette.heroRing),
          boxShadow: palette.heroShadow,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: TermxRadius.brXl,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: TermxSpacing.cardPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: palette.heroLine),
                      ),
                    ),
                    child: Row(
                      children: [
                        TermxLiveDot(
                          tone: tab.isConnected
                              ? TermxDotTone.hero
                              : TermxDotTone.warn,
                        ),
                        const SizedBox(width: TermxSpacing.s2),
                        Flexible(
                          child: Text(
                            tab.host.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TermxTypography.sub(
                              palette.heroInk,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: TermxSpacing.s2),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.09),
                            borderRadius: TermxRadius.brPill,
                          ),
                          child: Text(
                            tab.sessionLabel,
                            style: TermxTypography.mono(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: palette.heroPath,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          totalOpenCount > 1
                              ? '$totalOpenCount LIVE'
                              : (tab.isConnected ? 'LIVE' : 'ACTIVE'),
                          style: TermxTypography.mono(
                            fontSize: TermxTypography.metaSize,
                            color: palette.heroMuted,
                            tabular: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: TermxSpacing.s3),
                  if (lines.isNotEmpty)
                    for (final line in lines)
                      Text(
                        line,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.mono(
                          fontSize: 11.5,
                          height: 1.56,
                          color: palette.heroInk,
                        ),
                      )
                  else ...[
                    Text.rich(
                      TextSpan(
                        style: TermxTypography.mono(
                          fontSize: 11.5,
                          height: 1.56,
                          color: palette.heroInk,
                        ),
                        children: [
                          TextSpan(
                            text: '${tab.host.username}@${tab.host.name}',
                            style: TextStyle(
                              color: palette.heroUser,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          TextSpan(
                            text: ':',
                            style: TextStyle(color: palette.heroMuted),
                          ),
                          TextSpan(
                            text: '~',
                            style: TextStyle(
                              color: palette.heroPath,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          TextSpan(
                            text: '# ',
                            style: TextStyle(color: palette.heroMuted),
                          ),
                          TextSpan(
                            text: tab.isConnected
                                ? 'session ${tab.sessionLabel} running'
                                : tab.host.address,
                            style: TextStyle(
                              color: tab.isConnected
                                  ? palette.heroOk
                                  : palette.heroMuted,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text.rich(
                        TextSpan(
                          style: TermxTypography.mono(
                            fontSize: 11.5,
                            height: 1.56,
                            color: palette.heroMuted,
                          ),
                          children: [
                            TextSpan(
                              text: '${tab.host.username}@${tab.host.name}',
                              style: TextStyle(
                                color: palette.heroUser,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const TextSpan(text: ':'),
                            TextSpan(
                              text: '~',
                              style: TextStyle(
                                color: palette.heroPath,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const TextSpan(text: '# '),
                          ],
                        ),
                      ),
                      Container(
                        width: 3,
                        height: 13,
                        decoration: BoxDecoration(
                          color: palette.heroCur,
                          borderRadius: TermxRadius.brPill,
                          boxShadow: [
                            BoxShadow(
                              color: palette.heroCur.withValues(alpha: 0.45),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniLiveMonitorTile extends StatelessWidget {
  const _MiniLiveMonitorTile({required this.tab, required this.onTap});

  final WorkspaceTabSnapshot tab;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: TermxRadius.brLg,
        border: palette.cardBorder,
        boxShadow: palette.cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: TermxRadius.brLg,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: TermxSpacing.s3,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    TermxLiveDot(
                      tone: tab.isConnected
                          ? TermxDotTone.live
                          : TermxDotTone.warn,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        tab.sessionLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.mono(
                          fontSize: TermxTypography.subSize,
                          fontWeight: FontWeight.w600,
                          color: palette.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      tab.host.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TermxTypography.meta(palette.ink3),
                    ),
                  ],
                ),
                const SizedBox(height: TermxSpacing.s1),
                Text(
                  tab.latestLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TermxTypography.mono(
                    fontSize: TermxTypography.metaSize,
                    color: tab.isConnected ? palette.okInk : palette.ink2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeSessionChip extends StatelessWidget {
  const _HomeSessionChip({required this.tab, required this.onTap});

  final WorkspaceTabSnapshot tab;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Material(
      color: palette.chipBg,
      borderRadius: TermxRadius.brPill,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: TermxSizes.sessionChipHeight,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (tab.isConnected) ...[
                Container(
                  width: TermxSizes.smallDot,
                  height: TermxSizes.smallDot,
                  decoration: BoxDecoration(
                    color: palette.live,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Text(
                tab.sessionLabel,
                style: TermxTypography.mono(
                  fontSize: 12,
                  fontWeight: tab.isConnected ? FontWeight.w600 : FontWeight.w500,
                  color: tab.isConnected ? palette.ink : palette.ink2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyHostState extends StatelessWidget {
  const _EmptyHostState({
    required this.onAddHost,
    required this.onQuickConnect,
  });

  final VoidCallback onAddHost;
  final VoidCallback onQuickConnect;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(TermxSpacing.s6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: TermxSizes.emptyEmblem,
              height: TermxSizes.emptyEmblem,
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: TermxRadius.brSheet,
                border: palette.cardBorder,
                boxShadow: palette.cardShadow,
              ),
              alignment: Alignment.center,
              child: const TermxLogoMark(size: TermxSizes.emptyLogo),
            ),
            const SizedBox(height: TermxSpacing.s4),
            Text(
              '准备连接你的远程主机',
              style: TermxTypography.title(palette.ink),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 268),
              child: Text(
                '添加常用 SSH 服务器并支持 tmux 持久会话，或直接发起临时连接。',
                textAlign: TextAlign.center,
                style: TermxTypography.sub(
                  palette.ink2,
                  height: TermxTypography.lhProse,
                ),
              ),
            ),
            const SizedBox(height: TermxSpacing.s5),
            SizedBox(
              width: 196,
              child: TermxPrimaryButton(
                label: '添加主机',
                icon: Icons.add_rounded,
                onPressed: onAddHost,
              ),
            ),
            const SizedBox(height: TermxSpacing.s3),
            TextButton.icon(
              onPressed: onQuickConnect,
              icon: const Icon(Icons.bolt_rounded, size: TermxSizes.iconMd),
              label: const Text('临时连接'),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickConnectSheet extends StatefulWidget {
  const _QuickConnectSheet({this.defaultUseTmux = true});

  final bool defaultUseTmux;

  @override
  State<_QuickConnectSheet> createState() => _QuickConnectSheetState();
}

class _QuickConnectSheetState extends State<_QuickConnectSheet> {
  final _target = TextEditingController();
  AuthMethod _auth = AuthMethod.password;
  late bool _useTmux = widget.defaultUseTmux;
  String? _error;

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = parseSshTarget(_target.text);
    if (parsed == null) {
      setState(() => _error = '请使用有效的 user@host 或 user@host:port 格式');
      return;
    }
    Navigator.pop(
      context,
      HostProfile(
        id: 'quick-${HostProfile.newId()}',
        name: parsed.host,
        host: parsed.host,
        port: parsed.port ?? 22,
        username: parsed.username,
        authMethod: _auth,
        useTmuxByDefault: _useTmux,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return TermxSheetFrame(
      title: '临时连接',
      subtitle: '不保存到主机列表，立即发起 SSH 会话',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _target,
            autofocus: true,
            style: TermxTypography.mono(
              fontSize: TermxTypography.bodySize,
              color: palette.ink,
            ),
            autocorrect: false,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: '连接地址',
              hintText: 'root@192.168.1.10:22',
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
          const SizedBox(height: TermxSpacing.stackGap),
          TermxSettingsGroup(
            children: [
              TermxSettingsRow(
                label: '认证方式',
                trailing: TermxPillSegmentedControl<AuthMethod>(
                  width: 152,
                  value: _auth,
                  options: const [
                    (AuthMethod.password, '密码', null),
                    (AuthMethod.privateKey, '私钥', null),
                  ],
                  onChanged: (v) => setState(() => _auth = v),
                ),
              ),
              TermxSettingsRow(
                label: '附加 tmux 会话',
                onTap: () => setState(() => _useTmux = !_useTmux),
                trailing: TermxSpringSwitch(
                  value: _useTmux,
                  onChanged: (v) => setState(() => _useTmux = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: TermxSpacing.s4),
          Row(
            children: [
              Expanded(
                child: TermxSecondaryButton(
                  label: '取消',
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: TermxSpacing.itemGap),
              Expanded(
                flex: 2,
                child: TermxPrimaryButton(
                  label: '立即连接',
                  onPressed: _submit,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
