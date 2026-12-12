import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm3/xterm.dart'
    show TerminalProgressReport, TerminalProgressState;

import 'connection_credentials.dart';
import 'host_store.dart';
import 'key_vault.dart';
import 'l10n/termx_l10n.dart';
import 'monitor/server_monitor_sheet.dart';
import 'platform/terminal_platform.dart';
import 'settings_sheet.dart';
import 'settings_store.dart';
import 'sftp/log_tail_sheet.dart';
import 'sftp/sftp_pane.dart';
import 'ssh_connection.dart';
import 'terminal/terminal_overlays.dart';
import 'terminal/terminal_pane.dart';
import 'terminal/terminal_sheets.dart';
import 'theme/terminal_palettes.dart';
import 'theme/termx_theme.dart';
import 'tmux_session_dialog.dart';
import 'ui/common_widgets.dart';

enum _WorkspacePane { term, sftp }

/// Session details displayed in the workspace.
class WorkspaceTabSnapshot {
  const WorkspaceTabSnapshot({
    required this.tabId,
    required this.host,
    required this.tmuxSession,
    required this.isActive,
    required this.isConnected,
    required this.isConnecting,
    required this.latestLine,
    this.remoteTitle,
  });

  final String tabId;
  final HostProfile host;
  final String? tmuxSession;
  final bool isActive;
  final bool isConnected;
  final bool isConnecting;
  final String latestLine;
  final String? remoteTitle;

  String get sessionLabel => remoteTitle ?? tmuxSession ?? 'SSH';
}

class TerminalWorkspace extends StatefulWidget {
  const TerminalWorkspace({
    super.key,
    required this.store,
    required this.hosts,
    required this.settingsController,
    required this.onShowHosts,
    this.isVisible = true,
    this.onTabsChanged,
    this.onHostConnected,
    this.onAddHost,
    this.keyVault,
    this.vaultKeyCount,
    this.onVaultChanged,
    this.onImportHosts,
  });

  final HostStore store;
  final List<HostProfile> hosts;
  final SettingsController settingsController;
  final VoidCallback onShowHosts;
  final bool isVisible;
  final VoidCallback? onTabsChanged;
  final void Function(HostProfile host)? onHostConnected;
  final VoidCallback? onAddHost;
  final KeyVault? keyVault;
  final int? vaultKeyCount;
  final VoidCallback? onVaultChanged;
  final Future<void> Function(List<HostProfile> added)? onImportHosts;

  @override
  State<TerminalWorkspace> createState() => TerminalWorkspaceState();
}

class _TerminalTab {
  _TerminalTab(this.host, this.tmuxSession) : id = HostProfile.newId();

  final String id;
  HostProfile host;
  String? tmuxSession;
  final pane = GlobalKey<TerminalPaneState>();
  TerminalPaneStatus status = TerminalPaneStatus.preparing;
  String? remoteTitle;
  ({bool running, int? exitCode})? shellCommand;
  DateTime? lastTaskAlert;

  String get sessionLabel => remoteTitle ?? tmuxSession ?? 'SSH';
}

class _SafeDragTracker {
  int? pointerId;
  bool tracking = false;
  bool locked = false;
  double startX = 0;
  double startY = 0;
  double dx = 0;
  DateTime? startedAt;

  void start(int id, Offset pos, double screenW) {
    if (pos.dx < TermxSpacing.safeEdge ||
        pos.dx > screenW - TermxSpacing.safeEdge) {
      reset();
      return;
    }
    pointerId = id;
    tracking = true;
    locked = false;
    startX = pos.dx;
    startY = pos.dy;
    dx = 0;
    startedAt = DateTime.now();
  }

  /// Returns `true` if horizontal drag is locked and updated.
  bool move(
    int id,
    Offset pos, {
    required bool requireRightOnly,
    double lockThreshold = 14,
  }) {
    if (!tracking || pointerId != id) return false;
    final nextDx = pos.dx - startX;
    final nextDy = pos.dy - startY;
    if (!locked) {
      if (nextDy.abs() > 14 && nextDy.abs() > nextDx.abs()) {
        reset();
        return false;
      }
      if (requireRightOnly && nextDx < 0) {
        reset();
        return false;
      }
      if (nextDx.abs() < lockThreshold) return false;
      locked = true;
    }
    dx = nextDx;
    return true;
  }

  void reset() {
    pointerId = null;
    tracking = false;
    locked = false;
    dx = 0;
    startedAt = null;
  }
}

class TerminalWorkspaceState extends State<TerminalWorkspace>
    with SingleTickerProviderStateMixin {
  final _tabs = <_TerminalTab>[];
  final _hostCredentials =
      <String, ({HostProfile host, ConnectionCredentials credentials})>{};
  final _pendingPrivateKeys = <String, ({HostProfile host, String pem})>{};
  final _filePanes = <String, GlobalKey<SftpPaneState>>{};
  final _sftpLeaseByHost = <String, SshClientLease>{};
  final _termDrag = _SafeDragTracker();
  final _sftpDrag = _SafeDragTracker();
  final _activeTermPointers = <int>{};
  final _taskProgress =
      <_TerminalTab, ({TerminalProgressReport report, DateTime startedAt})>{};
  Timer? _progressUpdate;
  Timer? _progressRefresh;
  bool _progressPosted = false;
  ({String tabId, String path, Object requestId})? _sftpDirectory;

  _TerminalTab? _active;
  String? _pendingMonitorTabId;
  Future<void> _pendingPrompt = Future.value();

  late final AnimationController _sftpSlide = AnimationController(
    vsync: this,
    value: 0,
    duration: TermxMotion.page,
  );
  _WorkspacePane _pane = _WorkspacePane.term;
  double _topbarSwipeDx = 0;

  /// Handles Android/system Back inside the workspace before exiting to Home.
  bool handleBack() {
    if (_pane == _WorkspacePane.sftp) {
      if (_filePanes[_active?.host.id]?.currentState
              ?.backInDirectoryHistory() ==
          true) {
        return true;
      }
      _setPane(_WorkspacePane.term);
      return true;
    }
    return false;
  }

  List<WorkspaceTabSnapshot> get tabSnapshots => [
    for (final tab in _tabs)
      WorkspaceTabSnapshot(
        tabId: tab.id,
        host: tab.host,
        tmuxSession: tab.tmuxSession,
        isActive: identical(tab, _active),
        isConnected: tab.status == TerminalPaneStatus.connected,
        isConnecting:
            tab.status == TerminalPaneStatus.connecting ||
            tab.status == TerminalPaneStatus.preparing,
        latestLine: tab.pane.currentState?.latestOutput ?? tab.host.address,
        remoteTitle: tab.remoteTitle,
      ),
  ];

  bool _sameHost(HostProfile a, HostProfile b) => a.id == b.id;

  bool _isCurrentHost(HostProfile host) {
    final tabs = _tabs.where((tab) => _sameHost(tab.host, host));
    if (tabs.any((tab) => !tab.host.hasSameConnectionAs(host))) return false;
    if (host.isTemporary) return tabs.isNotEmpty;
    return widget.hosts.any(
      (saved) => _sameHost(saved, host) && saved.hasSameConnectionAs(host),
    );
  }

  void updateHost(HostProfile updated) {
    var changed = false;
    for (final tab in _tabs) {
      if (tab.host.id != updated.id) continue;
      if (!tab.host.hasSameConnectionAs(updated)) {
        clearHostCredentials(updated.id);
        tab.pane.currentState?.invalidateConnection();
        tab.status = TerminalPaneStatus.disconnected;
      }
      tab.host = updated;
      if (!updated.remoteNotifications) _taskProgress.remove(tab);
      changed = true;
    }
    if (changed && mounted) {
      setState(() {});
      _notifyTabsChanged();
      _scheduleTaskProgress();
    }
  }

  void invalidateEndpoint(String endpoint) {
    for (final tab in _tabs) {
      if (tab.host.endpoint.toLowerCase() != endpoint.toLowerCase()) continue;
      tab.pane.currentState?.invalidateConnection();
      tab.status = TerminalPaneStatus.disconnected;
    }
    if (mounted) {
      setState(() {});
      _notifyTabsChanged();
    }
  }

  void clearHostCredentials(String hostId) {
    _hostCredentials.remove(hostId);
    _pendingPrivateKeys.remove(hostId);
  }

  void primeHostCredentials(
    HostProfile host,
    ConnectionCredentials credentials,
  ) {
    _hostCredentials[host.id] = (host: host, credentials: credentials);
  }

  void primeHostPendingPrivateKey(HostProfile host, String pem) {
    _pendingPrivateKeys[host.id] = (host: host, pem: pem);
  }

  String? _consumePendingPrivateKey(HostProfile host) {
    final saved = _pendingPrivateKeys.remove(host.id);
    return saved != null && saved.host.hasSameConnectionAs(host)
        ? saved.pem
        : null;
  }

  ConnectionCredentials? _readSessionCredentials(HostProfile host) {
    final saved = _hostCredentials[host.id];
    return saved != null && saved.host.hasSameConnectionAs(host)
        ? saved.credentials
        : null;
  }

  void closeHostTabs(String hostId) {
    _hostCredentials.remove(hostId);
    _pendingPrivateKeys.remove(hostId);
    _filePanes.remove(hostId);
    _sftpLeaseByHost.remove(hostId);
    final hadTabs = _tabs.any((tab) => tab.host.id == hostId);
    if (!hadTabs) return;
    final activeRemoved = _active?.host.id == hostId;
    _tabs.removeWhere((tab) => tab.host.id == hostId);
    _taskProgress.removeWhere((tab, _) => tab.host.id == hostId);
    _scheduleTaskProgress();
    if (activeRemoved && _pane == _WorkspacePane.sftp) {
      _setPane(_WorkspacePane.term, animate: false);
    }
    if (_tabs.isEmpty) {
      _setPane(_WorkspacePane.term, animate: false);
      setState(() => _active = null);
      _notifyTabsChanged();
      widget.onShowHosts();
    } else {
      _select(activeRemoved ? _tabs.first : _active!);
      _notifyTabsChanged();
    }
  }

  @override
  void dispose() {
    _progressUpdate?.cancel();
    _progressRefresh?.cancel();
    if (_progressPosted) unawaited(TerminalPlatform.clearProgress());
    _sftpSlide.dispose();
    _hostCredentials.clear();
    _pendingPrivateKeys.clear();
    _sftpLeaseByHost.clear();
    super.dispose();
  }

  void _notifyTabsChanged() => widget.onTabsChanged?.call();

  void _onTaskProgress(_TerminalTab tab, TerminalProgressReport report) {
    if (!_tabs.contains(tab) ||
        !tab.host.remoteNotifications ||
        tab.status != TerminalPaneStatus.connected) {
      return;
    }
    if (report.state == TerminalProgressState.remove) {
      _taskProgress.remove(tab);
    } else {
      final startedAt = _taskProgress[tab]?.startedAt ?? DateTime.now();
      _taskProgress[tab] = (report: report, startedAt: startedAt);
    }
    _scheduleTaskProgress();
  }

  void _scheduleTaskProgress() {
    if (_taskProgress.isEmpty) {
      _progressUpdate?.cancel();
      _progressUpdate = null;
      _progressRefresh?.cancel();
      _progressRefresh = null;
      if (_progressPosted) unawaited(TerminalPlatform.clearProgress());
      _progressPosted = false;
      return;
    }
    _progressUpdate ??= Timer(const Duration(milliseconds: 500), () {
      _progressUpdate = null;
      _publishTaskProgress();
    });
    _progressRefresh ??= Timer.periodic(
      const Duration(minutes: 1),
      (_) => _publishTaskProgress(),
    );
  }

  void _publishTaskProgress() {
    if (!mounted || _taskProgress.isEmpty) return;
    final entry = _taskProgress.entries.last;
    final l10n = context.l10n;
    final state = entry.value.report.state;
    final text = switch (state) {
      TerminalProgressState.pause => l10n.remoteTaskPaused,
      TerminalProgressState.error => l10n.remoteTaskError,
      _ => l10n.remoteTaskRunning,
    };
    _progressPosted = true;
    unawaited(
      TerminalPlatform.showProgress(
        tabId: entry.key.id,
        title: entry.key.remoteTitle ?? entry.key.host.name,
        text: text,
        publicText: text,
        startedAt: entry.value.startedAt,
        progress: entry.value.report.progress,
        running:
            state == TerminalProgressState.set ||
            state == TerminalProgressState.indeterminate,
      ),
    );
  }

  void _onTaskAlert(_TerminalTab tab, String title, String body) {
    if (!_tabs.contains(tab) ||
        !tab.host.remoteNotifications ||
        tab.status != TerminalPaneStatus.connected ||
        (title.isEmpty && body.isEmpty)) {
      return;
    }
    final now = DateTime.now();
    final last = tab.lastTaskAlert;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      return;
    }
    tab.lastTaskAlert = now;
    unawaited(
      TerminalPlatform.showAlert(
        tabId: tab.id,
        title: title.isEmpty ? tab.host.name : title,
        text: body,
        publicText: context.l10n.remoteTaskUpdate,
      ),
    );
  }

  void openHost(HostProfile host) {
    _pendingMonitorTabId = null;
    _setPane(_WorkspacePane.term, animate: false);
    _open(
      host,
      host.useTmuxByDefault ? host.effectiveTmuxSession : null,
      reuseSshTab: true,
    );
  }

  void openTabById(String tabId) {
    _pendingMonitorTabId = null;
    final tab = _tabs.where((t) => t.id == tabId).firstOrNull;
    if (tab == null) return;
    _setPane(_WorkspacePane.term, animate: false);
    _select(tab);
  }

  bool hasTab(String tabId) => _tabs.any((tab) => tab.id == tabId);

  void openHostSession(HostProfile host, String? tmuxSession) {
    _pendingMonitorTabId = null;
    _setPane(_WorkspacePane.term, animate: false);
    _open(host, tmuxSession, reuseSshTab: tmuxSession == null);
  }

  void openHostMonitor(HostProfile host) {
    _setPane(_WorkspacePane.term, animate: false);
    final existing =
        _tabs
            .where(
              (t) =>
                  _sameHost(t.host, host) &&
                  t.status == TerminalPaneStatus.connected,
            )
            .firstOrNull ??
        _tabs.where((t) => _sameHost(t.host, host)).firstOrNull;
    final _TerminalTab target;
    if (existing != null) {
      _select(existing);
      target = existing;
      if (existing.status == TerminalPaneStatus.disconnected) {
        existing.pane.currentState?.reconnect();
      }
    } else {
      target = _open(
        host,
        host.useTmuxByDefault ? host.effectiveTmuxSession : null,
        reuseSshTab: true,
      );
    }
    if (target.status == TerminalPaneStatus.connected) {
      _pendingMonitorTabId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openMonitorSheet();
      });
    } else {
      // Wait until connection + credentials/fingerprint prompts complete.
      _pendingMonitorTabId = target.id;
    }
  }

  void openHostSftp(HostProfile host) {
    _pendingMonitorTabId = null;
    final existing =
        _tabs
            .where(
              (t) =>
                  _sameHost(t.host, host) &&
                  t.status == TerminalPaneStatus.connected,
            )
            .firstOrNull ??
        _tabs.where((t) => _sameHost(t.host, host)).firstOrNull;
    if (existing != null) {
      _select(existing);
      if (existing.status == TerminalPaneStatus.disconnected) {
        existing.pane.currentState?.reconnect();
      }
    } else {
      _open(
        host,
        host.useTmuxByDefault ? host.effectiveTmuxSession : null,
        reuseSshTab: true,
      );
    }
    _setPane(_WorkspacePane.sftp);
  }

  Brightness _terminalSheetBrightness() => widget
      .settingsController
      .settings
      .terminalPalette
      .resolvedBrightness(Theme.of(context).brightness);

  Future<void> openNewSessionForHost(
    HostProfile host, {
    bool returnToHostsOnCancel = false,
  }) async {
    final sameHost = _tabs.where((tab) => _sameHost(tab.host, host));
    final localNames = sameHost.map((tab) => tab.tmuxSession).nonNulls.toSet();
    final connection = _findLiveConnection(host);
    final selection = await _prompt(() {
      if (!mounted || !_isCurrentHost(host)) {
        return Future<TmuxSessionSelection?>.value();
      }
      return showTmuxSessionSheet(
        context,
        hostLabel: '${host.name} · ${host.address}',
        useTmux: host.useTmuxByDefault,
        localNames: localNames,
        baseSessionName: host.effectiveTmuxSession,
        loadSessions: connection?.listTmuxSessions,
        onKillSession: connection?.killTmuxSession,
        brightnessOverride: widget.isVisible
            ? _terminalSheetBrightness()
            : null,
      );
    });
    if (!mounted) return;
    if (selection != null && _isCurrentHost(host)) {
      _setPane(_WorkspacePane.term, animate: false);
      _open(host, selection.name);
    } else if (_tabs.isEmpty || returnToHostsOnCancel) {
      widget.onShowHosts();
    }
  }

  SshClientLease? _stableSftpLeaseFor(HostProfile host, _TerminalTab active) {
    final cached = _sftpLeaseByHost[host.id];
    if (cached != null && cached.isAlive && cached.target == host.sshTarget) {
      return cached;
    }
    final live = _findLiveConnection(host, preferred: active)?.lease;
    if (live != null && live.isAlive) {
      _sftpLeaseByHost[host.id] = live;
    } else {
      _sftpLeaseByHost.remove(host.id);
    }
    return live;
  }

  SshConnection? _findLiveConnection(
    HostProfile host, {
    _TerminalTab? preferred,
  }) {
    for (final tab in [?preferred, ..._tabs]) {
      if (!_sameHost(tab.host, host) || !tab.host.hasSameConnectionAs(host)) {
        continue;
      }
      final connection = tab.pane.currentState?.connectedConnection;
      if (connection?.lease?.target == host.sshTarget) return connection;
    }
    return null;
  }

  _TerminalTab _open(
    HostProfile host,
    String? tmuxSession, {
    bool reuseSshTab = false,
  }) {
    if (tmuxSession != null || reuseSshTab) {
      final matches = _tabs
          .where((t) => _sameHost(t.host, host) && t.tmuxSession == tmuxSession)
          .toList();
      final preferred =
          matches
              .where((t) => t.status == TerminalPaneStatus.connected)
              .firstOrNull ??
          matches.firstOrNull;
      if (preferred != null) {
        _select(preferred);
        return preferred;
      }
    }
    final tab = _TerminalTab(host, tmuxSession);
    _tabs.add(tab);
    _select(tab);
    _notifyTabsChanged();
    return tab;
  }

  void _select(_TerminalTab tab) {
    setState(() => _active = tab);
    _notifyTabsChanged();
  }

  void _close(_TerminalTab tab) {
    final index = _tabs.indexOf(tab);
    if (index == -1) return;
    if (_pendingMonitorTabId == tab.id) _pendingMonitorTabId = null;
    final wasActive = identical(_active, tab);
    _tabs.removeAt(index);
    _taskProgress.remove(tab);
    _scheduleTaskProgress();
    final hostStillOpen = _tabs.any((other) => other.host.id == tab.host.id);
    if (!hostStillOpen) {
      _hostCredentials.remove(tab.host.id);
      _pendingPrivateKeys.remove(tab.host.id);
      _filePanes.remove(tab.host.id);
      _sftpLeaseByHost.remove(tab.host.id);
      if (wasActive && _pane == _WorkspacePane.sftp) {
        _setPane(_WorkspacePane.term, animate: false);
      }
    }
    if (_tabs.isEmpty) {
      _setPane(_WorkspacePane.term, animate: false);
      setState(() => _active = null);
      _notifyTabsChanged();
      widget.onShowHosts();
    } else {
      _select(wasActive ? _tabs[index.clamp(0, _tabs.length - 1)] : _active!);
    }
  }

  void _onPaneStatusChanged(_TerminalTab tab, TerminalPaneStatus status) {
    if (tab.status == status) return;
    tab.status = status;
    if (status != TerminalPaneStatus.connected) {
      tab.remoteTitle = null;
      tab.shellCommand = null;
      tab.lastTaskAlert = null;
      if (_taskProgress.remove(tab) != null) _scheduleTaskProgress();
    }
    if (status == TerminalPaneStatus.connected) {
      widget.onHostConnected?.call(tab.host);
      if (_pendingMonitorTabId == tab.id &&
          identical(_active, tab) &&
          widget.isVisible) {
        _pendingMonitorTabId = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && widget.isVisible && identical(_active, tab)) {
            _openMonitorSheet();
          }
        });
      }
    } else if (status == TerminalPaneStatus.disconnected &&
        _pendingMonitorTabId == tab.id) {
      _pendingMonitorTabId = null;
    }
    if (mounted) {
      setState(() {});
      _notifyTabsChanged();
    }
  }

  Future<T?> _prompt<T>(Future<T?> Function() show) {
    final result = _pendingPrompt.then((_) => show());
    _pendingPrompt = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  void _setPane(_WorkspacePane next, {bool animate = true}) {
    if (next == _WorkspacePane.sftp && _pane != next) {
      final active = _active;
      if (active != null) {
        final terminal = active.pane.currentState;
        terminal?.closeSoftKeyboard();
        _filePanes.putIfAbsent(active.host.id, GlobalKey<SftpPaneState>.new);
        final path = terminal?.reportedDirectory;
        if (path != null &&
            (_sftpDirectory?.path != path ||
                _sftpDirectory?.tabId != active.id)) {
          _sftpDirectory = (tabId: active.id, path: path, requestId: Object());
        }
      }
    }
    setState(() => _pane = next);
    final target = next == _WorkspacePane.sftp ? 1.0 : 0.0;
    final dur = animate && mounted
        ? TermxMotion.of(context, TermxMotion.page)
        : Duration.zero;
    if (dur == Duration.zero) {
      _sftpSlide.value = target;
    } else {
      _sftpSlide.animateTo(target, duration: dur, curve: TermxMotion.ease);
    }
  }

  void _openMonitorSheet() {
    final active = _active;
    if (active == null) return;
    active.pane.currentState?.closeSoftKeyboard();
    if (_pane != _WorkspacePane.term) _setPane(_WorkspacePane.term);
    unawaited(
      showServerMonitorSheet(
        context,
        host: active.host,
        getLease: () =>
            _findLiveConnection(active.host, preferred: active)?.lease,
        onReconnect: () => active.pane.currentState?.reconnect(),
        brightnessOverride: _terminalSheetBrightness(),
      ),
    );
  }

  List<_TerminalTab> _swipeRingFor(_TerminalTab active) => _tabs;

  _TerminalTab? _neighborTab(int direction) {
    final active = _active;
    if (active == null) return null;
    final ring = _swipeRingFor(active);
    if (ring.length <= 1) return null;
    final idx = ring.indexOf(active);
    if (idx == -1) return null;
    return ring[(idx + direction + ring.length) % ring.length];
  }

  void _cycleSession(int direction) {
    final next = _neighborTab(direction);
    if (next == null) return;
    if (widget.settingsController.settings.hapticFeedback) {
      HapticFeedback.selectionClick();
    }
    _select(next);
  }

  Future<void> _openSwitcherSheet() async {
    _active?.pane.currentState?.closeSoftKeyboard();
    await showTermxSheet<void>(
      context,
      brightnessOverride: _terminalSheetBrightness(),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => WorkspaceSwitcherSheet(
          hosts: widget.hosts,
          tabs: [
            for (final t in _tabs)
              SwitcherTabItem(
                tabId: t.id,
                host: t.host,
                sessionLabel: t.sessionLabel,
                isActive: identical(t, _active),
                isConnected: t.status == TerminalPaneStatus.connected,
                isConnecting:
                    t.status == TerminalPaneStatus.connecting ||
                    t.status == TerminalPaneStatus.preparing,
              ),
          ],
          onSelectTab: (tabId) {
            Navigator.pop(sheetCtx);
            openTabById(tabId);
          },
          onCloseTab: (tabId) {
            final tab = _tabs.where((t) => t.id == tabId).firstOrNull;
            if (tab == null) return;
            _close(tab);
            if (_tabs.isEmpty) {
              Navigator.pop(sheetCtx);
            } else {
              setSheetState(() {});
            }
          },
          onNewSessionForHost: (host) {
            Navigator.pop(sheetCtx);
            unawaited(openNewSessionForHost(host));
          },
          onConnectIdleHost: (host) {
            Navigator.pop(sheetCtx);
            openHost(host);
          },
          onAddHost: widget.onAddHost == null
              ? null
              : () {
                  Navigator.pop(sheetCtx);
                  widget.onShowHosts();
                  widget.onAddHost!();
                },
        ),
      ),
    );
  }

  Future<void> _killRemoteTmuxSession(_TerminalTab active) async {
    final l10n = context.l10n;
    final tmux = active.tmuxSession;
    final conn = _findLiveConnection(active.host, preferred: active);
    if (tmux == null || conn == null) {
      showTermxToast(context, l10n.killRemoteTmuxOffline);
      return;
    }
    final confirmed = await showTermxConfirmSheet(
      context,
      title: l10n.confirmKillRemoteTmuxTitle(tmux),
      message: l10n.confirmKillRemoteTmuxBody,
      confirmLabel: l10n.killRemoteTmux,
      destructive: true,
      brightnessOverride: _terminalSheetBrightness(),
    );
    if (!confirmed || !mounted) return;
    try {
      await conn.killNamedTmuxSession(tmux);
      if (mounted) _close(active);
    } catch (_) {
      if (mounted) showTermxToast(context, l10n.tmuxKillFailed);
    }
  }

  Future<void> _renameTmuxSession(_TerminalTab active, String newName) async {
    final l10n = context.l10n;
    final oldName = active.tmuxSession;
    if (oldName == null || newName == oldName) return;
    final conn = _findLiveConnection(active.host, preferred: active);
    if (conn == null) {
      showTermxToast(context, l10n.sessionRenameOffline);
      return;
    }
    try {
      await conn.renameTmuxSession(oldName, newName);
      if (!mounted) return;
      setState(() => active.tmuxSession = newName);
      _notifyTabsChanged();
      showTermxToast(context, l10n.sessionRenamed(newName));
    } catch (_) {
      if (mounted) showTermxToast(context, l10n.sessionRenameFailed);
    }
  }

  Future<void> _openSessionActionsSheet() async {
    final active = _active;
    if (active == null) return;
    active.pane.currentState?.closeSoftKeyboard();
    final isConnected = active.status == TerminalPaneStatus.connected;
    final result = await showTermxSheet<SessionActionResult>(
      context,
      brightnessOverride: _terminalSheetBrightness(),
      builder: (_) => SessionActionsSheet(
        hostName: active.host.name,
        sessionLabel: active.sessionLabel,
        tmuxSession: active.tmuxSession,
        isConnected: isConnected,
      ),
    );
    if (result == null || !mounted) return;
    switch (result.kind) {
      case SessionActionKind.closeTab:
        _close(active);
      case SessionActionKind.killRemote:
        await _killRemoteTmuxSession(active);
      case SessionActionKind.rename:
        final newName = result.newName;
        if (newName != null) await _renameTmuxSession(active, newName);
    }
  }

  Future<void> _openWorkspaceMoreSheet() async {
    final active = _active;
    if (active == null) return;
    active.pane.currentState?.closeSoftKeyboard();
    await showTermxSheet<void>(
      context,
      brightnessOverride: _terminalSheetBrightness(),
      builder: (sheetCtx) => ListenableBuilder(
        listenable: widget.settingsController,
        builder: (sheetCtx, _) {
          final l10n = sheetCtx.l10n;
          final palette = TermxPalette.of(sheetCtx);
          final showExtraKeys =
              widget.settingsController.settings.showExtraKeys;
          final isConnected = active.status == TerminalPaneStatus.connected;
          final hasTmux = active.tmuxSession != null;
          return TermxSheetFrame(
            title: l10n.workspaceOptions,
            subtitle: '${active.host.name} / ${active.sessionLabel}',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TermxQuickActionTile(
                        icon: Icons.add_rounded,
                        label: l10n.newSession,
                        iconBg: palette.chipBg,
                        iconColor: palette.ink2,
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          unawaited(openNewSessionForHost(active.host));
                        },
                      ),
                    ),
                    const SizedBox(width: TermxSpacing.itemGap),
                    Expanded(
                      child: TermxQuickActionTile(
                        icon: Icons.monitor_heart_rounded,
                        label: l10n.serverMonitor,
                        iconBg: palette.chipBg,
                        iconColor: palette.ink2,
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          _openMonitorSheet();
                        },
                      ),
                    ),
                    const SizedBox(width: TermxSpacing.itemGap),
                    Expanded(
                      child: TermxQuickActionTile(
                        icon: Icons.folder_rounded,
                        label: l10n.fileManager,
                        iconBg: palette.chipBg,
                        iconColor: palette.ink2,
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          _setPane(_WorkspacePane.sftp);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: TermxSpacing.stackGap),
                TermxSettingsGroup(
                  children: [
                    if (hasTmux)
                      TermxSettingsRow(
                        label: l10n.renameSession,
                        leading: Icon(
                          Icons.edit_rounded,
                          size: TermxSizes.iconMd,
                          color: palette.ink2,
                        ),
                        onTap: () async {
                          Navigator.pop(sheetCtx);
                          if (active.status != TerminalPaneStatus.connected) {
                            if (mounted) {
                              showTermxToast(
                                context,
                                context.l10n.sessionRenameOffline,
                              );
                            }
                            return;
                          }
                          final next = await showRenameSessionSheet(
                            context,
                            hostName: active.host.name,
                            currentName: active.tmuxSession!,
                            brightnessOverride: _terminalSheetBrightness(),
                          );
                          if (next != null && mounted) {
                            await _renameTmuxSession(active, next);
                          }
                        },
                      ),
                    TermxSettingsRow(
                      label: l10n.reconnect,
                      leading: Icon(
                        Icons.refresh_rounded,
                        size: TermxSizes.iconMd,
                        color: palette.ink2,
                      ),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        active.pane.currentState?.reconnect();
                      },
                    ),
                    TermxSettingsRow(
                      label: l10n.extraKeysBar,
                      leading: Icon(
                        Icons.keyboard_command_key_rounded,
                        size: TermxSizes.iconMd,
                        color: palette.ink2,
                      ),
                      onTap: () => widget.settingsController.setShowExtraKeys(
                        !showExtraKeys,
                      ),
                      trailing: TermxSpringSwitch(
                        value: showExtraKeys,
                        onChanged: widget.settingsController.setShowExtraKeys,
                      ),
                    ),
                    TermxSettingsRow(
                      label: l10n.settings,
                      leading: Icon(
                        Icons.tune_rounded,
                        size: TermxSizes.iconMd,
                        color: palette.ink2,
                      ),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        unawaited(
                          showSettingsSheet(
                            context,
                            controller: widget.settingsController,
                            adaptToTerminal: true,
                            keyVault: widget.keyVault,
                            vaultKeyCount: widget.vaultKeyCount,
                            onVaultChanged: widget.onVaultChanged,
                            getHosts: () => widget.hosts,
                            onImportHosts: widget.onImportHosts,
                            brightnessOverride: _terminalSheetBrightness(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: TermxSpacing.stackGap),
                if (hasTmux && isConnected)
                  Row(
                    children: [
                      Expanded(
                        child: TermxSecondaryButton(
                          label: l10n.closeTab,
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            _close(active);
                          },
                        ),
                      ),
                      const SizedBox(width: TermxSpacing.itemGap),
                      Expanded(
                        child: TermxDangerSoftButton(
                          label: l10n.killRemoteTmux,
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            unawaited(_killRemoteTmuxSession(active));
                          },
                        ),
                      ),
                    ],
                  )
                else
                  TermxSecondaryButton(
                    label: l10n.closeTab,
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      _close(active);
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _onTermPointerDown(
    PointerDownEvent e,
    double screenW,
    double stageH,
    double excludedBottomH,
  ) {
    _activeTermPointers.add(e.pointer);
    if (_activeTermPointers.length > 1) {
      if (_termDrag.tracking) {
        _termDrag.reset();
        setState(() {});
      }
      return;
    }
    if (_pane != _WorkspacePane.term) return;
    final active = _active;
    if (active == null || _swipeRingFor(active).length <= 1) return;
    if (active.pane.currentState?.hasSelection == true) return;
    // Exclude bottom ExtraKeysBar zone so horizontal keycap scrolling never
    // accidentally switches sessions.
    if (excludedBottomH > 0 && e.localPosition.dy >= stageH - excludedBottomH) {
      return;
    }
    _termDrag.start(e.pointer, e.position, screenW);
  }

  void _onTermPointerMove(PointerMoveEvent e) {
    if (_activeTermPointers.length > 1) {
      if (_termDrag.tracking) {
        _termDrag.reset();
        setState(() {});
      }
      return;
    }
    if (_termDrag.move(e.pointer, e.position, requireRightOnly: false)) {
      setState(() {});
    }
  }

  void _onTermPointerEnd(PointerEvent e) {
    _activeTermPointers.remove(e.pointer);
    if (_termDrag.pointerId != e.pointer) return;
    final wasLocked = _termDrag.locked;
    final dx = _termDrag.dx;
    final elapsedMs = _termDrag.startedAt == null
        ? 999
        : DateTime.now().difference(_termDrag.startedAt!).inMilliseconds;
    _termDrag.reset();
    if (wasLocked) {
      final isQuickFlick = dx.abs() > 36 && elapsedMs < 240;
      if (dx.abs() >= 68 || isQuickFlick) {
        _cycleSession(dx < 0 ? 1 : -1);
      }
      setState(() {});
    }
  }

  void _onSftpPointerDown(PointerDownEvent e, double screenW, double topSafe) {
    if (_pane != _WorkspacePane.sftp) return;
    // Exclude SFTP top bar + horizontal breadcrumb bar so scrolling deep paths
    // rightwards never dismisses the SFTP pane.
    if (e.localPosition.dy < topSafe + TermxSizes.topBar + 68) return;
    _sftpDrag.start(e.pointer, e.position, screenW);
  }

  void _onSftpPointerMove(PointerMoveEvent e, double screenW) {
    if (!_sftpDrag.move(e.pointer, e.position, requireRightOnly: true)) return;
    final dragRatio = (_sftpDrag.dx / screenW).clamp(0.0, 1.0);
    _sftpSlide.value = (1.0 - dragRatio).clamp(0.0, 1.0);
  }

  void _onSftpPointerEnd(PointerEvent e) {
    if (_sftpDrag.pointerId != e.pointer) return;
    final wasLocked = _sftpDrag.locked;
    _sftpDrag.reset();
    if (wasLocked) {
      _setPane(
        e is! PointerCancelEvent && _sftpSlide.value < 0.72
            ? _WorkspacePane.term
            : _WorkspacePane.sftp,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.settingsController,
      builder: (context, _) {
        final settings = widget.settingsController.settings;
        final appBrightness = Theme.of(context).brightness;
        final chrome = settings.terminalPalette.resolveChrome(
          appBrightness,
          settings.colorway,
        );
        final active = _active;
        final activeConnected = active?.status == TerminalPaneStatus.connected;
        final screenW = MediaQuery.sizeOf(context).width;
        final topSafe = MediaQuery.paddingOf(context).top;
        final fileTabs = <String, _TerminalTab>{};
        for (final tab in _tabs) {
          if (_filePanes.containsKey(tab.host.id)) {
            fileTabs.putIfAbsent(tab.host.id, () => tab);
          }
        }
        if (active != null && _filePanes.containsKey(active.host.id)) {
          fileTabs[active.host.id] = active;
        }

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: _pane == _WorkspacePane.sftp
              ? TermxTheme.overlayStyleFor(appBrightness, settings.colorway)
              : SystemUiOverlayStyle(
                  statusBarColor: Colors.transparent,
                  statusBarIconBrightness: chrome.isDark
                      ? Brightness.light
                      : Brightness.dark,
                  statusBarBrightness: chrome.isDark
                      ? Brightness.dark
                      : Brightness.light,
                  systemNavigationBarColor:
                      activeConnected && settings.showExtraKeys
                      ? chrome.dock
                      : chrome.bg,
                  systemNavigationBarIconBrightness: chrome.isDark
                      ? Brightness.light
                      : Brightness.dark,
                ),
          child: Scaffold(
            backgroundColor: chrome.bg,
            resizeToAvoidBottomInset: true,
            body: Stack(
              fit: StackFit.expand,
              children: [
                ExcludeFocus(
                  excluding: _pane == _WorkspacePane.sftp,
                  child: ExcludeSemantics(
                    excluding: _pane == _WorkspacePane.sftp,
                    child: IgnorePointer(
                      ignoring: _pane == _WorkspacePane.sftp,
                      child: TermxSheetBrightnessScope(
                        brightness: chrome.brightness,
                        colorway: settings.colorway,
                        child: SafeArea(
                          bottom: false,
                          child: Column(
                            children: [
                              _buildSlimTopBar(chrome, active),
                              Expanded(
                                child: _buildTerminalStage(
                                  chrome,
                                  active,
                                  screenW,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                for (final tab in fileTabs.values)
                  AnimatedBuilder(
                    key: ValueKey(tab.host.id),
                    animation: _sftpSlide,
                    child: TermxSheetBrightnessScope(
                      brightness: null,
                      colorway: settings.colorway,
                      child: Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerDown: (e) =>
                            _onSftpPointerDown(e, screenW, topSafe),
                        onPointerMove: (e) => _onSftpPointerMove(e, screenW),
                        onPointerUp: _onSftpPointerEnd,
                        onPointerCancel: _onSftpPointerEnd,
                        child: SftpPane(
                          key: _filePanes[tab.host.id],
                          host: tab.host,
                          requestedDirectory: _sftpDirectory?.tabId == tab.id
                              ? (
                                  path: _sftpDirectory!.path,
                                  requestId: _sftpDirectory!.requestId,
                                )
                              : null,
                          lease: _stableSftpLeaseFor(tab.host, tab),
                          isConnecting:
                              tab.status == TerminalPaneStatus.connecting ||
                              tab.status == TerminalPaneStatus.preparing,
                          onBackToTerminal: () => _setPane(_WorkspacePane.term),
                          onReconnect: () => tab.pane.currentState?.reconnect(),
                          onTailInTerminal: (remotePath) {
                            final lease = _stableSftpLeaseFor(tab.host, tab);
                            if (lease == null || !lease.isAlive) {
                              showTermxToast(
                                context,
                                context.l10n.sftpOfflineCannotTail,
                              );
                              return;
                            }
                            unawaited(
                              showLogTailSheet(
                                context,
                                lease: lease,
                                path: remotePath,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    builder: (context, child) {
                      final visible =
                          active?.host.id == tab.host.id &&
                          _sftpSlide.value > 0;
                      return Visibility(
                        visible: visible,
                        maintainState: true,
                        child: Transform.translate(
                          offset: Offset((1 - _sftpSlide.value) * screenW, 0),
                          child: child,
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSlimTopBar(TermxTerminalChrome chrome, _TerminalTab? active) {
    final l10n = context.l10n;
    final shellCommand = active?.shellCommand;
    final shellLabel = switch (shellCommand) {
      (running: true, exitCode: _) => l10n.shellCommandRunning,
      (running: false, exitCode: null) => l10n.shellCommandFinished,
      (running: false, exitCode: 0) => l10n.shellCommandSucceeded,
      (running: false, exitCode: final int code) => l10n.shellCommandFailed(
        code,
      ),
      null => null,
    };

    Widget action(IconData icon, String label, VoidCallback? onTap) => Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: TermxRadius.brSm,
        focusColor: chrome.dockActive,
        child: SizedBox.square(
          dimension: TermxSizes.topBar,
          child: Icon(
            icon,
            size: TermxSizes.iconBar,
            color: onTap == null ? chrome.chromeSubtle : chrome.chromeMuted,
          ),
        ),
      ),
    );

    return Material(
      color: chrome.dock,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: chrome.line)),
        ),
        child: SizedBox(
          height: TermxSizes.topBar,
          child: Row(
            children: [
              action(Icons.chevron_left_rounded, l10n.backToHosts, () {
                _active?.pane.currentState?.closeSoftKeyboard();
                widget.onShowHosts();
              }),
              Expanded(
                child: active == null
                    ? const SizedBox.shrink()
                    : _buildSessionSelector(chrome, active, shellLabel),
              ),
              action(
                Icons.folder_outlined,
                l10n.fileManager,
                active == null ? null : () => _setPane(_WorkspacePane.sftp),
              ),
              action(
                Icons.add_rounded,
                l10n.newSession,
                active == null
                    ? null
                    : () {
                        TermxFeedback.tap(context);
                        active.pane.currentState?.closeSoftKeyboard();
                        unawaited(openNewSessionForHost(active.host));
                      },
              ),
              action(
                Icons.more_horiz_rounded,
                l10n.terminalMenu,
                active == null
                    ? null
                    : () {
                        TermxFeedback.tap(context);
                        _openWorkspaceMoreSheet();
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSessionSelector(
    TermxTerminalChrome chrome,
    _TerminalTab active,
    String? shellLabel,
  ) {
    final l10n = context.l10n;
    final (status, icon, statusColor) = switch (active.status) {
      TerminalPaneStatus.connected => (
        l10n.connected,
        Icons.link_rounded,
        chrome.user,
      ),
      TerminalPaneStatus.connecting || TerminalPaneStatus.preparing => (
        l10n.sshStageConnecting,
        Icons.schedule_rounded,
        chrome.warn,
      ),
      _ => (l10n.disconnected, Icons.link_off_rounded, chrome.chromeMuted),
    };
    final shellCommand = active.shellCommand;

    return Semantics(
      button: true,
      label: l10n.switchWorkspace,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => _topbarSwipeDx = 0,
        onHorizontalDragUpdate: (event) => _topbarSwipeDx += event.delta.dx,
        onHorizontalDragEnd: (event) {
          final velocity = event.velocity.pixelsPerSecond.dx;
          final direction = velocity.abs() >= 280 ? velocity : _topbarSwipeDx;
          if (direction.abs() >= 36) {
            TermxFeedback.selection(context);
            _cycleSession(direction < 0 ? 1 : -1);
          }
          _topbarSwipeDx = 0;
        },
        child: InkWell(
          borderRadius: TermxRadius.brSm,
          focusColor: chrome.dockActive,
          onTap: () {
            TermxFeedback.tap(context);
            _openSwitcherSheet();
          },
          onLongPress: () {
            TermxFeedback.confirm(context);
            _openSessionActionsSheet();
          },
          child: Row(
            children: [
              Tooltip(
                message: status,
                child: Icon(icon, size: TermxSizes.iconSm, color: statusColor),
              ),
              const SizedBox(width: TermxSpacing.s15),
              if (shellLabel != null && shellCommand != null) ...[
                Tooltip(
                  message: shellLabel,
                  child: Icon(
                    shellCommand.running
                        ? Icons.timelapse
                        : switch (shellCommand.exitCode) {
                            0 => Icons.check,
                            null => Icons.terminal,
                            _ => Icons.error_outline,
                          },
                    size: TermxSizes.iconSm,
                    color: (shellCommand.exitCode ?? 0) != 0
                        ? chrome.err
                        : chrome.chromeMuted,
                  ),
                ),
                const SizedBox(width: TermxSpacing.s15),
              ],
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(
                      child: Text(
                        active.host.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.body(
                          chrome.chrome,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Flexible(
                      child: Text(
                        active.sessionLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.mono(
                          color: chrome.chromeMuted,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.expand_more_rounded,
                size: TermxSizes.iconSm,
                color: chrome.chromeMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTerminalStage(
    TermxTerminalChrome chrome,
    _TerminalTab? active,
    double screenW,
  ) {
    if (_tabs.isEmpty || active == null) {
      return Center(
        child: Text(
          context.l10n.noOpenSessions,
          style: TermxTypography.sub(chrome.chromeMuted),
        ),
      );
    }

    final activeIndex = _tabs.indexOf(active).clamp(0, _tabs.length - 1);
    final peekingNeighbor = _termDrag.locked && _termDrag.dx.abs() > 14
        ? _neighborTab(_termDrag.dx < 0 ? 1 : -1)
        : null;
    final peekProgress = (_termDrag.dx.abs() / 96.0).clamp(0.0, 1.0);
    final settings = widget.settingsController.settings;
    final kbUp = MediaQuery.viewInsetsOf(context).bottom > 40;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final excludedBottomH =
        active.status == TerminalPaneStatus.connected && settings.showExtraKeys
        ? TermxSizes.extraKeysBar + (kbUp ? 0 : bottomInset)
        : 0.0;

    return LayoutBuilder(
      builder: (context, constraints) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => _onTermPointerDown(
          e,
          screenW,
          constraints.maxHeight,
          excludedBottomH,
        ),
        onPointerMove: _onTermPointerMove,
        onPointerUp: _onTermPointerEnd,
        onPointerCancel: _onTermPointerEnd,
        child: Stack(
          fit: StackFit.expand,
          children: [
            IndexedStack(
              index: activeIndex,
              sizing: StackFit.expand,
              children: [
                for (final tab in _tabs)
                  TickerMode(
                    enabled:
                        widget.isVisible &&
                        _pane == _WorkspacePane.term &&
                        tab == active,
                    child: ExcludeFocus(
                      excluding:
                          !widget.isVisible ||
                          _pane != _WorkspacePane.term ||
                          tab != active,
                      child: TerminalPane(
                        key: tab.pane,
                        host: tab.host,
                        store: widget.store,
                        keyVault: widget.keyVault,
                        settingsController: widget.settingsController,
                        tmuxSession: tab.tmuxSession,
                        isVisible:
                            widget.isVisible &&
                            _pane == _WorkspacePane.term &&
                            tab == active,
                        keepConnectionActive: widget.isVisible && tab == active,
                        onStatusChanged: (status) =>
                            _onPaneStatusChanged(tab, status),
                        onTitleChanged: (title) {
                          final next = title.isEmpty ? null : title;
                          if (next == tab.remoteTitle) return;
                          setState(() => tab.remoteTitle = next);
                          _notifyTabsChanged();
                          if (_taskProgress.containsKey(tab)) {
                            _scheduleTaskProgress();
                          }
                        },
                        onShellCommandChanged: (running, exitCode) {
                          final next = (running: running, exitCode: exitCode);
                          if (next != tab.shellCommand) {
                            setState(() => tab.shellCommand = next);
                          }
                        },
                        onTaskProgress: (report) =>
                            _onTaskProgress(tab, report),
                        onTaskAlert: (title, body) =>
                            _onTaskAlert(tab, title, body),
                        onCloseTab: () => _close(tab),
                        onOpenPlainShell: tab.tmuxSession == null
                            ? null
                            : () {
                                final host = tab.host;
                                _close(tab);
                                openHostSession(host, null);
                              },
                        prompt: _prompt,
                        findLiveLease: (host) =>
                            _findLiveConnection(host, preferred: tab)?.lease,
                        readSessionCredentials: _readSessionCredentials,
                        consumePendingPrivateKey: _consumePendingPrivateKey,
                        saveSessionCredentials: (host, credentials) {
                          _hostCredentials[host.id] = (
                            host: host,
                            credentials: credentials,
                          );
                        },
                        clearSessionCredentials: () =>
                            clearHostCredentials(tab.host.id),
                      ),
                    ),
                  ),
              ],
            ),
            if (peekingNeighbor != null)
              Positioned(
                top: TermxSpacing.s4,
                left: _termDrag.dx > 0 ? TermxSpacing.s35 : null,
                right: _termDrag.dx < 0 ? TermxSpacing.s35 : null,
                child: IgnorePointer(
                  child: SessionPeekPill(
                    label: peekingNeighbor.sessionLabel,
                    hostName: peekingNeighbor.host.name,
                    isFromRight: _termDrag.dx < 0,
                    progress: peekProgress,
                    ready: _termDrag.dx.abs() >= 68,
                    chrome: chrome,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
