import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'host_editor.dart';
import 'host_store.dart';
import 'settings_sheet.dart';
import 'settings_store.dart';
import 'terminal_page.dart';
import 'theme/termx_theme.dart';
import 'ui/common_widgets.dart';

enum _HostAction {
  newSession,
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
  Future<void> _pendingHostMutation = Future.value();

  SettingsController get _settings =>
      widget.settingsController ??
      (_fallbackSettings ??= SettingsController(persist: false));

  void _showHosts() => setState(() => _showingTerminals = false);

  void _onTabsChanged() {
    if (mounted) setState(() {});
  }

  void _openHost(HostProfile host) {
    _workspace.currentState!.openHost(host);
    setState(() => _showingTerminals = true);
  }

  void _openNewSession(HostProfile host) {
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('无法更新本机记录，请重试。')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit([HostProfile? previous]) async {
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
        builder: (_) =>
            HostEditorPage(host: previous, hasSavedPrivateKey: hasSavedKey),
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
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('主机已更新，但无法清除旧连接的凭据。')));
        }
      }
    });
  }

  Future<void> _quickConnect() async {
    final profile = await showModalBottomSheet<HostProfile>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _QuickConnectSheet(),
    );
    if (profile == null || !mounted) return;
    _openHost(profile);
  }

  Future<void> _selectAction(HostProfile host, _HostAction action) async {
    switch (action) {
      case _HostAction.newSession:
        _openNewSession(host);
        return;
      case _HostAction.copyAddress:
        await Clipboard.setData(ClipboardData(text: host.sshCommand));
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('已复制连接命令：${host.address}')));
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
                    backgroundColor: palette.disconnected,
                    foregroundColor: Colors.white,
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

  HostProfile? _mostRecentHost(List<HostProfile> hosts) {
    HostProfile? latest;
    for (final host in hosts) {
      final ts = host.lastConnectedAt;
      if (ts == null) continue;
      if (latest == null || ts.isAfter(latest.lastConnectedAt!)) {
        latest = host;
      }
    }
    return latest;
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
        ExcludeFocus(
          excluding: _showingTerminals,
          child: HeroMode(enabled: !_showingTerminals, child: _buildHostList()),
        ),
        ExcludeFocus(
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
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildHostList() {
    final hosts = _hosts;
    final palette = TermxPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final workspace = _workspace.currentState;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 18, 10),
              child: Row(
                children: [
                  Text(
                    'TermX',
                    style: TextStyle(
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                      color: palette.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Tooltip(
                    message: '外观与设置',
                    child: Material(
                      color: palette.lavenderSoft,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => showSettingsSheet(
                          context,
                          controller: _settings,
                        ),
                        child: SizedBox(
                          width: 42,
                          height: 42,
                          child: Icon(
                            Icons.tune_rounded,
                            size: 20,
                            color: isDark
                                ? palette.textPrimary
                                : palette.obsidian,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: switch (hosts) {
                null when _loadFailed => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 36,
                        color: palette.disconnected,
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _load,
                        child: const Text('读取主机失败，点击重试'),
                      ),
                    ],
                  ),
                ),
                null => const Center(child: CircularProgressIndicator()),
                [] => _EmptyHostState(
                  onAddHost: _edit,
                  onQuickConnect: _quickConnect,
                ),
                _ => _buildHostContent(hosts, palette, workspace),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHostContent(
    List<HostProfile> hosts,
    TermxPalette palette,
    TerminalWorkspaceState? workspace,
  ) {
    final visible = _orderedHosts(hosts);
    final activeTabCount = workspace?.tabCount ?? 0;
    final recentHost = _mostRecentHost(hosts);
    final tmuxCount = hosts.where((h) => h.useTmuxByDefault).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 32),
      children: [
        _BentoActionHeader(
          activeTabCount: activeTabCount,
          activeHostName: workspace?.activeHostName,
          activeSessionLabel: workspace?.activeSessionLabel,
          recentHost: recentHost,
          hostCount: hosts.length,
          tmuxCount: tmuxCount,
          enabled: !_saving,
          onReturnToTerminals: () => setState(() => _showingTerminals = true),
          onResumeHost: recentHost == null ? null : () => _openHost(recentHost),
          onQuickConnect: _quickConnect,
          onAddHost: _edit,
        ),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            'HOSTS · ${visible.length}',
            style: termxMonoStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              color: palette.textMuted,
            ),
          ),
        ),
        for (var i = 0; i < visible.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _HostCard(
            host: visible[i],
            openCount: workspace?.tabCountForHost(visible[i]) ?? 0,
            hasConnected: workspace?.hasConnectedTabForHost(visible[i]) ?? false,
            enabled: !_saving,
            onTap: () => _openHost(visible[i]),
            onSelectAction: (action) => _selectAction(visible[i], action),
          ),
        ],
      ],
    );
  }
}

class _BentoActionHeader extends StatelessWidget {
  const _BentoActionHeader({
    required this.activeTabCount,
    required this.activeHostName,
    required this.activeSessionLabel,
    required this.recentHost,
    required this.hostCount,
    required this.tmuxCount,
    required this.enabled,
    required this.onReturnToTerminals,
    required this.onResumeHost,
    required this.onQuickConnect,
    required this.onAddHost,
  });

  final int activeTabCount;
  final String? activeHostName;
  final String? activeSessionLabel;
  final HostProfile? recentHost;
  final int hostCount;
  final int tmuxCount;
  final bool enabled;
  final VoidCallback onReturnToTerminals;
  final VoidCallback? onResumeHost;
  final VoidCallback onQuickConnect;
  final VoidCallback onAddHost;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasActive = activeTabCount > 0;

    final heroDotColor = hasActive ? palette.lime : palette.mint;
    final heroEyebrow = hasActive
        ? 'ACTIVE · $activeTabCount'
        : recentHost != null
        ? 'RECENT'
        : 'WORKSPACE';
    final heroTitle = hasActive
        ? (activeHostName ?? '当前终端')
        : recentHost != null
        ? '继续 ${recentHost!.name}'
        : '$hostCount 台主机';
    final heroSubtitle = hasActive
        ? (activeSessionLabel ?? 'SSH')
        : recentHost != null
        ? recentHost!.address
        : '$tmuxCount tmux · ${hostCount - tmuxCount} ssh';
    final heroOnTap = !enabled
        ? null
        : hasActive
        ? onReturnToTerminals
        : onResumeHost;

    Widget heroCard = Container(
      decoration: BoxDecoration(
        color: isDark ? palette.surfaceElevated : palette.obsidian,
        borderRadius: BorderRadius.circular(22),
        boxShadow: isDark ? null : palette.softShadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: heroOnTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 14, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: heroDotColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: heroDotColor.withValues(alpha: 0.55),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        heroEyebrow,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: termxMonoStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                          color: const Color(0xFFA7A3B8),
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  heroTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: Color(0xFFF6F5F9),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        heroSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: termxMonoStyle(
                          fontSize: 12,
                          color: const Color(0xFF9C98AD),
                        ),
                      ),
                    ),
                    if (heroOnTap != null) ...[
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        size: 16,
                        color: Color(0xFFD6D3E3),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (hasActive) {
      heroCard = Tooltip(message: '已打开的会话', child: heroCard);
    }

    return SizedBox(
      height: 124,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 14, child: heroCard),
          const SizedBox(width: 10),
          Expanded(
            flex: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _BentoActionTile(
                    icon: Icons.bolt_rounded,
                    label: '快速连接',
                    background: isDark
                        ? palette.lavender
                        : palette.lavenderSoft,
                    foreground: palette.inkOnPastel,
                    enabled: enabled,
                    onTap: onQuickConnect,
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: _BentoActionTile(
                    icon: Icons.add_rounded,
                    label: '添加主机',
                    background: isDark ? palette.lime : palette.surface,
                    foreground: palette.inkOnPastel,
                    elevatedShadow: !isDark,
                    enabled: enabled,
                    onTap: onAddHost,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BentoActionTile extends StatelessWidget {
  const _BentoActionTile({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.enabled,
    required this.onTap,
    this.elevatedShadow = false,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final bool enabled;
  final VoidCallback onTap;
  final bool elevatedShadow;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
        boxShadow: elevatedShadow ? palette.softShadow : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: foreground),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.1,
                      color: foreground,
                    ),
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

class _HostCard extends StatelessWidget {
  const _HostCard({
    required this.host,
    required this.openCount,
    required this.hasConnected,
    required this.enabled,
    required this.onTap,
    required this.onSelectAction,
  });

  final HostProfile host;
  final int openCount;
  final bool hasConnected;
  final bool enabled;
  final VoidCallback onTap;
  final void Function(_HostAction action) onSelectAction;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: isDark ? null : palette.softShadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 15, 6, 15),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              host.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.25,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                          if (host.pinned) ...[
                            const SizedBox(width: 6),
                            Icon(
                              Icons.push_pin_rounded,
                              size: 13,
                              color: palette.textMuted,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        host.address,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: termxMonoStyle(
                          fontSize: 12.5,
                          color: palette.textSecondary,
                        ),
                      ),
                      if (host.note != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          host.note!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (openCount > 0) ...[
                      _StatusPill(
                        label: hasConnected
                            ? (openCount > 1 ? '$openCount 在线' : '在线')
                            : '连接中',
                        background: hasConnected ? palette.mint : palette.lime,
                        foreground: palette.inkOnPastel,
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (host.useTmuxByDefault)
                      _StatusPill(
                        label: 'tmux',
                        background: isDark
                            ? palette.lavenderSoft
                            : (openCount > 0
                                  ? palette.lavender
                                  : palette.lavenderSoft),
                        foreground: isDark
                            ? palette.lavender
                            : palette.inkOnPastel,
                      )
                    else
                      _StatusPill(
                        label: 'ssh',
                        background: isDark
                            ? const Color(0xFF2B2835)
                            : const Color(0xFFF0EEF5),
                        foreground: palette.textSecondary,
                      ),
                  ],
                ),
                PopupMenuButton<_HostAction>(
                  enabled: enabled,
                  tooltip: '主机选项',
                  iconSize: 20,
                  iconColor: palette.textMuted,
                  onSelected: onSelectAction,
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: _HostAction.newSession,
                      child: PopupMenuItemRow(
                        icon: Icons.add_to_queue_rounded,
                        label: '打开 / 新建会话',
                      ),
                    ),
                    PopupMenuItem(
                      value: _HostAction.togglePin,
                      child: PopupMenuItemRow(
                        icon: host.pinned
                            ? Icons.push_pin_outlined
                            : Icons.push_pin_rounded,
                        label: host.pinned ? '取消置顶' : '置顶主机',
                      ),
                    ),
                    const PopupMenuItem(
                      value: _HostAction.copyAddress,
                      child: PopupMenuItemRow(
                        icon: Icons.copy_rounded,
                        label: '复制 SSH 命令',
                      ),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: _HostAction.edit,
                      child: PopupMenuItemRow(
                        icon: Icons.edit_outlined,
                        label: '编辑',
                      ),
                    ),
                    if (host.authMethod == AuthMethod.privateKey)
                      const PopupMenuItem(
                        value: _HostAction.forgetKey,
                        child: PopupMenuItemRow(
                          icon: Icons.key_off_outlined,
                          label: '清除保存的私钥',
                        ),
                      )
                    else
                      const PopupMenuItem(
                        value: _HostAction.forgetPassword,
                        child: PopupMenuItemRow(
                          icon: Icons.lock_reset_rounded,
                          label: '清除保存的密码',
                        ),
                      ),
                    const PopupMenuItem(
                      value: _HostAction.forgetFingerprint,
                      child: PopupMenuItemRow(
                        icon: Icons.fingerprint_rounded,
                        label: '清除服务器指纹',
                      ),
                    ),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: _HostAction.delete,
                      child: PopupMenuItemRow(
                        icon: Icons.delete_outline_rounded,
                        label: '删除',
                        color: palette.disconnected,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: termxMonoStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: foreground,
      ),
    ),
  );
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 56),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: isDark ? palette.surfaceElevated : palette.obsidian,
                borderRadius: BorderRadius.circular(24),
                boxShadow: isDark ? null : palette.softShadow,
              ),
              alignment: Alignment.center,
              child: Text(
                '>_',
                style: termxMonoStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: palette.lime,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              '准备连接你的远程主机',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '添加常用 SSH 服务器并支持 tmux 持久会话，\n或直接使用快速连接发起临时登录。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.55,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton.icon(
                  style: isDark
                      ? FilledButton.styleFrom(
                          backgroundColor: palette.lime,
                          foregroundColor: palette.inkOnPastel,
                        )
                      : null,
                  onPressed: onAddHost,
                  icon: const Icon(Icons.add_rounded, size: 19),
                  label: const Text('添加主机'),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: isDark
                        ? palette.lavender
                        : palette.lavenderSoft,
                    foregroundColor: palette.inkOnPastel,
                  ),
                  onPressed: onQuickConnect,
                  icon: const Icon(Icons.bolt_rounded, size: 18),
                  label: const Text('快速连接'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickConnectSheet extends StatefulWidget {
  const _QuickConnectSheet();

  @override
  State<_QuickConnectSheet> createState() => _QuickConnectSheetState();
}

class _QuickConnectSheetState extends State<_QuickConnectSheet> {
  final _target = TextEditingController();
  AuthMethod _auth = AuthMethod.password;
  bool _useTmux = false;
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 22 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetDragHandle(),
          const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: isDark ? palette.lavender : palette.lavenderSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.bolt_rounded,
                    color: palette.inkOnPastel,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '快速连接',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '不保存到主机列表，立即发起临时 SSH 会话',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _target,
              autofocus: true,
              style: termxMonoStyle(fontSize: 14, color: palette.textPrimary),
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
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(fontSize: 12.5, color: palette.disconnected),
              ),
            ],
            const SizedBox(height: 14),
            SegmentedButton<AuthMethod>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: AuthMethod.password,
                  icon: Icon(Icons.password_rounded, size: 16),
                  label: Text('密码'),
                ),
                ButtonSegment(
                  value: AuthMethod.privateKey,
                  icon: Icon(Icons.key_rounded, size: 16),
                  label: Text('SSH 私钥'),
                ),
              ],
              selected: {_auth},
              onSelectionChanged: (v) => setState(() => _auth = v.first),
            ),
            const SizedBox(height: 10),
            Material(
              color: palette.surfaceSubtle,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                title: const Text('附加 tmux 会话'),
                value: _useTmux,
                onChanged: (v) => setState(() => _useTmux = v),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: _submit,
                    child: const Text('立即连接'),
                  ),
                ),
              ],
            ),
          ],
      ),
    );
  }
}
