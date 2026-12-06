import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'host_editor.dart';
import 'host_store.dart';
import 'l10n/termx_l10n.dart';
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
    if (_swipedHostId != null) setState(() => _swipedHostId = null);
  }

  void _showHosts() => setState(() {
    _showingTerminals = false;
    _swipedHostId = null;
  });

  void _onTabsChanged() {
    if (mounted) setState(() {});
  }

  void _enterWorkspace(
    void Function(TerminalWorkspaceState ws) action, {
    bool postFrame = false,
  }) {
    _clearSwipe();
    if (!postFrame) {
      final ws = _workspace.currentState;
      if (ws != null) action(ws);
    }
    setState(() => _showingTerminals = true);
    if (postFrame) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ws = _workspace.currentState;
        if (mounted && ws != null) action(ws);
      });
    }
  }

  void _openHost(HostProfile host) =>
      _enterWorkspace((ws) => ws.openHost(host));

  void _openTab(String tabId) =>
      _enterWorkspace((ws) => ws.openTabById(tabId));

  void _openHostMonitor(HostProfile host) =>
      _enterWorkspace((ws) => ws.openHostMonitor(host), postFrame: true);

  void _openHostSftp(HostProfile host) =>
      _enterWorkspace((ws) => ws.openHostSftp(host), postFrame: true);

  void _openNewSession(HostProfile host) =>
      _enterWorkspace((ws) => ws.openNewSessionForHost(host), postFrame: true);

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
    } catch (_) {}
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
      showTermxToast(context, context.l10n.saveFailed);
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
          showTermxToast(context, context.l10n.updatedHostOldCredFailed);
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
    final l10n = context.l10n;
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
                  label: l10n.hostActionOpenNew,
                  onTap: () => Navigator.pop(sheetCtx, _HostAction.newSession),
                ),
                TermxSettingsRow(
                  label: l10n.hostActionMonitor,
                  onTap: () => Navigator.pop(sheetCtx, _HostAction.openMonitor),
                ),
                TermxSettingsRow(
                  label: l10n.hostActionSftp,
                  onTap: () => Navigator.pop(sheetCtx, _HostAction.openSftp),
                ),
                TermxSettingsRow(
                  label: host.pinned
                      ? l10n.hostActionUnpin
                      : l10n.hostActionPin,
                  onTap: () => Navigator.pop(sheetCtx, _HostAction.togglePin),
                ),
                TermxSettingsRow(
                  label: l10n.hostActionCopySsh,
                  onTap: () => Navigator.pop(sheetCtx, _HostAction.copyAddress),
                ),
                TermxSettingsRow(
                  label: l10n.edit,
                  onTap: () => Navigator.pop(sheetCtx, _HostAction.edit),
                ),
                if (host.authMethod == AuthMethod.privateKey)
                  TermxSettingsRow(
                    label: l10n.hostActionForgetKey,
                    onTap: () => Navigator.pop(sheetCtx, _HostAction.forgetKey),
                  )
                else
                  TermxSettingsRow(
                    label: l10n.hostActionForgetPassword,
                    onTap: () =>
                        Navigator.pop(sheetCtx, _HostAction.forgetPassword),
                  ),
                TermxSettingsRow(
                  label: l10n.hostActionForgetFingerprint,
                  onTap: () =>
                      Navigator.pop(sheetCtx, _HostAction.forgetFingerprint),
                ),
              ],
            ),
            const SizedBox(height: TermxSpacing.stackGap),
            TermxDangerSoftButton(
              label: l10n.delete,
              onPressed: () => Navigator.pop(sheetCtx, _HostAction.delete),
            ),
          ],
        ),
      ),
    );
    if (action != null && mounted) await _selectAction(host, action);
  }

  Future<void> _selectAction(HostProfile host, _HostAction action) async {
    final l10n = context.l10n;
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
        if (mounted) showTermxToast(context, l10n.copiedSshCommand(host.address));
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

    final (title, isDestructive) = switch (action) {
      _HostAction.forgetKey => (l10n.confirmForgetKeyTitle, false),
      _HostAction.forgetPassword => (l10n.confirmForgetPasswordTitle, false),
      _HostAction.forgetFingerprint => (
        l10n.confirmForgetFingerprintTitle,
        false,
      ),
      _HostAction.delete => (l10n.confirmDeleteHostTitle(host.name), true),
      _ => throw StateError('Unhandled action'),
    };
    if (!mounted) return;
    final confirmed = await showTermxConfirmSheet(
      context,
      title: title,
      subtitle: host.address,
      message: action == _HostAction.forgetFingerprint
          ? l10n.forgetFingerprintDisconnects
          : null,
      confirmLabel: isDestructive ? l10n.delete : l10n.confirm,
      destructive: isDestructive,
    );
    if (!confirmed || !mounted) return;
    await _update(() async {
      switch (action) {
        case _HostAction.forgetKey:
          await widget.store.forgetPrivateKey(host);
          _workspace.currentState?.clearHostCredentials(host.id);
        case _HostAction.forgetPassword:
          await widget.store.forgetPassword(host);
          _workspace.currentState?.clearHostCredentials(host.id);
        case _HostAction.forgetFingerprint:
          _workspace.currentState?.invalidateEndpoint(host.endpoint);
          await widget.store.forgetFingerprint(host);
        case _HostAction.delete:
          await Future.wait([
            widget.store.forgetPrivateKey(host),
            widget.store.forgetPassword(host),
          ]);
          await _saveTransformed(
            (hosts) => hosts.where((item) => item.id != host.id).toList(),
          );
          _workspace.currentState?.closeHostTabs(host.id);
        default:
          break;
      }
    });
  }

  List<HostProfile> _orderedHosts(List<HostProfile> hosts) => [
    ...hosts.where((h) => h.pinned),
    ...hosts.where((h) => !h.pinned),
  ];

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
    final l10n = context.l10n;
    final workspace = _workspace.currentState;

    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => Scaffold(
        backgroundColor: palette.bg,
        body: TermxCanvasBackground(
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHomeHeader(palette, l10n),
                Expanded(
                  child: switch (hosts) {
                    null when _loadFailed => Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: TermxSizes.iconXl,
                            color: palette.danger,
                          ),
                          const SizedBox(height: TermxSpacing.s3),
                          TextButton(
                            onPressed: _load,
                            child: Text(l10n.loadHostsFailed),
                          ),
                        ],
                      ),
                    ),
                    null => Center(
                      child: CircularProgressIndicator(color: palette.accent),
                    ),
                    [] => _EmptyHostState(
                      onAddHost: _edit,
                      onQuickConnect: _quickConnect,
                    ),
                    _ => _buildHomeContent(hosts, palette, l10n, workspace),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHomeHeader(TermxPalette palette, TermxL10n l10n) => Container(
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
        const SizedBox(width: TermxSpacing.s25),
        Text('TermX', style: TermxTypography.title(palette.ink)),
        const Spacer(),
        TermxCircleButton(
          icon: Icons.tune_rounded,
          tooltip: l10n.settings,
          onTap: () {
            _clearSwipe();
            showSettingsSheet(context, controller: _settings);
          },
        ),
        const SizedBox(width: TermxSpacing.s2),
        TermxCircleButton(
          icon: Icons.add_rounded,
          tooltip: l10n.addHost,
          primary: true,
          onTap: _saving ? null : _edit,
        ),
      ],
    ),
  );

  Widget _buildHomeContent(
    List<HostProfile> hosts,
    TermxPalette palette,
    TermxL10n l10n,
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
    final connectedCount = sortedTabs.where((t) => t.isConnected).length;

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
                connectedCount: connectedCount,
                onTap: () => _openTab(heroTab.tabId),
              ),
              if (miniTabs.isNotEmpty) ...[
                const SizedBox(height: TermxSpacing.stackGap),
                Row(
                  children: [
                    for (var i = 0; i < miniTabs.length; i++) ...[
                      if (i > 0) const SizedBox(width: TermxSpacing.itemGap),
                      Expanded(
                        child: _MiniSessionTile(
                          tab: miniTabs[i],
                          onTap: () => _openTab(miniTabs[i].tabId),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: TermxSpacing.stackGap),
            ],
            TermxCard(
              padding: const EdgeInsets.symmetric(vertical: TermxSpacing.s1),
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
                    _buildHostSheetRow(visible[i], snapshots, palette, l10n),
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
                    height: TermxSizes.circleBtn,
                    padding: const EdgeInsets.symmetric(
                      horizontal: TermxSpacing.s4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          size: TermxSizes.iconSm,
                          color: palette.ink2,
                        ),
                        const SizedBox(width: TermxSpacing.s15),
                        Text(
                          l10n.quickConnect,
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
    TermxL10n l10n,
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
              const SizedBox(width: TermxSpacing.s2),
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
              const SizedBox(width: TermxSpacing.s15),
              Icon(
                Icons.push_pin_rounded,
                size: TermxSizes.iconXs,
                color: palette.ink3,
              ),
            ],
          ],
        ),
        const SizedBox(height: TermxSpacing.s05),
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
                padding: const EdgeInsets.symmetric(
                  horizontal: TermxSpacing.s35,
                ),
                alignment: Alignment.center,
                child: Text(
                  l10n.connect,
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
            TermxSessionChip(
              label: tab.sessionLabel,
              isConnected: tab.isConnected,
              onTap: () => _openTab(tab.tabId),
            ),
            const SizedBox(width: TermxSpacing.s15),
          ],
          if (hostTabs.length > 2)
            Padding(
              padding: const EdgeInsets.only(right: TermxSpacing.s1),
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
              message: l10n.openSession,
              child: Material(
                color: palette.accentSoft,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _saving ? null : () => _openNewSession(host),
                  child: SizedBox(
                    width: TermxSizes.chip,
                    height: TermxSizes.chip,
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
        const SizedBox(width: TermxSpacing.s05),
        Tooltip(
          message: l10n.hostOptions,
          child: InkWell(
            onTap: _saving ? null : () => _showHostActionsSheet(host),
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

/// Primary Living Terminal Jewel Hero card on Home.
class _LivingTerminalHero extends StatelessWidget {
  const _LivingTerminalHero({
    required this.tab,
    required this.connectedCount,
    required this.onTap,
  });

  final WorkspaceTabSnapshot tab;
  final int connectedCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final lines = tab.previewLines;

    return Container(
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
                  padding: const EdgeInsets.only(bottom: TermxSpacing.s25),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: palette.heroLine)),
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
                          horizontal: TermxSpacing.s25,
                          vertical: TermxSpacing.s05,
                        ),
                        decoration: BoxDecoration(
                          color: palette.heroGlassPill,
                          borderRadius: TermxRadius.brPill,
                        ),
                        child: Text(
                          tab.sessionLabel,
                          style: TermxTypography.mono(
                            fontWeight: FontWeight.w600,
                            color: palette.heroPath,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (connectedCount > 1)
                        Text(
                          '$connectedCount',
                          style: TermxTypography.mono(
                            fontSize: TermxTypography.metaSize,
                            color: palette.heroOk,
                            tabular: true,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: TermxSpacing.s3),
                if (lines.isNotEmpty) ...[
                  for (var i = 0; i < lines.length; i++)
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            lines[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TermxTypography.mono(
                              height: TermxTypography.lhProse,
                              color: palette.heroInk,
                            ),
                          ),
                        ),
                        if (i == lines.length - 1 && tab.isConnected) ...[
                          const SizedBox(width: TermxSpacing.s1),
                          Container(
                            width: TermxSpacing.s05 + 1,
                            height: TermxSpacing.s35,
                            decoration: BoxDecoration(
                              color: palette.heroCur,
                              borderRadius: TermxRadius.brPill,
                              boxShadow: palette.heroCursorShadow,
                            ),
                          ),
                        ],
                      ],
                    ),
                ] else
                  Text(
                    tab.host.address,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TermxTypography.mono(
                      height: TermxTypography.lhProse,
                      color: palette.heroMuted,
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

class _MiniSessionTile extends StatelessWidget {
  const _MiniSessionTile({required this.tab, required this.onTap});

  final WorkspaceTabSnapshot tab;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return TermxCard(
      radius: TermxRadius.brLg,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: TermxSpacing.s35,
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
                    const SizedBox(width: TermxSpacing.s15),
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
                    const SizedBox(width: TermxSpacing.s1),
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
    final l10n = context.l10n;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(TermxSpacing.s6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TermxCard(
              radius: TermxRadius.brSheet,
              child: const SizedBox(
                width: TermxSizes.emptyEmblem,
                height: TermxSizes.emptyEmblem,
                child: Center(
                  child: TermxLogoMark(size: TermxSizes.emptyLogo),
                ),
              ),
            ),
            const SizedBox(height: TermxSpacing.s4),
            Text(l10n.emptyTitle, style: TermxTypography.title(palette.ink)),
            const SizedBox(height: TermxSpacing.s5),
            SizedBox(
              width: TermxSizes.segW,
              child: TermxPrimaryButton(
                label: l10n.addHost,
                icon: Icons.add_rounded,
                onPressed: onAddHost,
              ),
            ),
            const SizedBox(height: TermxSpacing.s3),
            TextButton.icon(
              onPressed: onQuickConnect,
              icon: const Icon(Icons.bolt_rounded, size: TermxSizes.iconSm),
              label: Text(l10n.quickConnect),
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
      setState(() => _error = context.l10n.quickConnectInvalid);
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
    final l10n = context.l10n;
    return TermxSheetFrame(
      title: l10n.quickConnect,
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
            decoration: InputDecoration(
              labelText: l10n.quickConnectAddress,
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
                label: l10n.authMethod,
                trailing: TermxPillSegmentedControl<AuthMethod>(
                  width: TermxSizes.segCompactW,
                  value: _auth,
                  options: [
                    (AuthMethod.password, l10n.authPassword, null),
                    (AuthMethod.privateKey, l10n.authPrivateKey, null),
                  ],
                  onChanged: (v) => setState(() => _auth = v),
                ),
              ),
              TermxSettingsRow(
                label: l10n.attachTmux,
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
                  label: l10n.cancel,
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: TermxSpacing.itemGap),
              Expanded(
                flex: 2,
                child: TermxPrimaryButton(
                  label: l10n.connectNow,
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
