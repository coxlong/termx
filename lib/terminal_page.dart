import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm3/xterm.dart'
    show TerminalProgressReport, TerminalProgressState;

import 'connection_credentials.dart';
import 'host_connections.dart';
import 'host_store.dart';
import 'key_vault.dart';
import 'l10n/termx_l10n.dart';
import 'monitor/server_monitor_sheet.dart';
import 'platform/terminal_platform.dart';
import 'settings_sheet.dart';
import 'settings_store.dart';
import 'sftp/file_session.dart';
import 'ssh_connection.dart';
import 'terminal/terminal_overlays.dart';
import 'terminal/terminal_pane.dart';
import 'terminal/terminal_sheets.dart';
import 'terminal/terminal_top_bar.dart';
import 'theme/terminal_palettes.dart';
import 'theme/termx_theme.dart';
import 'tmux_session_dialog.dart';
import 'ui/common_widgets.dart';
import 'ui/session_launcher.dart';
import 'ui/line_icon.dart';

/// Session details displayed in the workspace.
class WorkspaceTabSnapshot {
  const WorkspaceTabSnapshot({
    required this.tabId,
    required this.host,
    required this.tmuxSession,
    required this.isActive,
    required this.isConnected,
    required this.isConnecting,
    required this.sessionLabel,
    required this.kindLabel,
    this.isFile = false,
    this.hasDraft = false,
  });
  final String kindLabel;
  final bool hasDraft;

  final String tabId;
  final HostProfile host;
  final String? tmuxSession;
  final bool isActive;
  final bool isConnected;
  final bool isConnecting;
  final String sessionLabel;
  final bool isFile;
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
    this.onShowWorkspace,
    this.onAddHost,
    this.onQuickConnect,
    this.onHostConnected,
    this.connections,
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
  final VoidCallback? onShowWorkspace;
  final VoidCallback? onAddHost;
  final VoidCallback? onQuickConnect;
  final void Function(HostProfile host)? onHostConnected;
  final HostConnections? connections;
  final KeyVault? keyVault;
  final int? vaultKeyCount;
  final VoidCallback? onVaultChanged;
  final Future<void> Function(List<HostProfile> added)? onImportHosts;

  @override
  State<TerminalWorkspace> createState() => TerminalWorkspaceState();
}

class _WorkspaceTab {
  _WorkspaceTab(
    this.host,
    this.tmuxSession, {
    this.isFile = false,
    this.initialDirectory,
    this.fromHome = false,
    this.focusOnConnect = false,
    this.number = 1,
  }) : id = HostProfile.newId();
  final bool isFile;
  final String? initialDirectory;
  final bool fromHome;
  final bool focusOnConnect;
  final int number;
  String get shortName => number == 1 ? type : '$type $number';
  String? directory;
  final files = GlobalKey<FileSessionState>();
  String? returnTo;
  String get type => isFile
      ? 'SFTP'
      : tmuxSession == null
      ? 'SSH'
      : 'tmux';

  final String id;
  HostProfile host;
  String? tmuxSession;
  final pane = GlobalKey<TerminalPaneState>();
  TerminalPaneStatus status = TerminalPaneStatus.preparing;
  String? remoteTitle;
  ({bool running, int? exitCode})? shellCommand;
  DateTime? lastTaskAlert;

  String get sessionLabel => isFile
      ? directory ?? shortName
      : tmuxSession ??
            remoteTitle ??
            pane.currentState?.reportedDirectory ??
            shortName;
  bool get hasDraft => files.currentState?.guard.hasDraft?.call() == true;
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
  bool move(int id, Offset pos, {double lockThreshold = 14}) {
    if (!tracking || pointerId != id) return false;
    final nextDx = pos.dx - startX;
    final nextDy = pos.dy - startY;
    if (!locked) {
      if (nextDy.abs() > 14 && nextDy.abs() > nextDx.abs()) {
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

class TerminalWorkspaceState extends State<TerminalWorkspace> {
  final _tabs = <_WorkspaceTab>[];
  // Swipes use creation order. Closing and resuming use most recent activity.
  final _recent = <_WorkspaceTab>[];
  late final _connections =
      widget.connections ??
      HostConnections(
        store: widget.store,
        keyVault: widget.keyVault,
        prompt: _prompt,
      );
  final _termDrag = _SafeDragTracker();
  final _activeTermPointers = <int>{};
  final _taskProgress =
      <_WorkspaceTab, ({TerminalProgressReport report, DateTime startedAt})>{};
  Timer? _progressUpdate;
  Timer? _progressRefresh;
  bool _progressPosted = false;
  _WorkspaceTab? _active;
  Future<void> _pendingPrompt = Future.value();

  bool handleBack() {
    final active = _active;
    if (active == null || !active.isFile) return false;
    if (active.files.currentState?.handleBack() == true) return true;
    if (active.returnTo case final id? when hasTab(id)) {
      openTabById(id);
      return true;
    }
    return false;
  }

  void _backFromFiles() {
    if (!handleBack()) widget.onShowHosts();
  }

  List<WorkspaceTabSnapshot> get tabSnapshots => [
    for (final tab in _recent)
      WorkspaceTabSnapshot(
        tabId: tab.id,
        host: tab.host,
        tmuxSession: tab.tmuxSession,
        isActive: identical(tab, _active),
        isConnected: tab.status == TerminalPaneStatus.connected,
        isConnecting:
            tab.status == TerminalPaneStatus.connecting ||
            tab.status == TerminalPaneStatus.preparing,
        isFile: tab.isFile,
        sessionLabel: tab.sessionLabel,
        kindLabel: tab.shortName,
        hasDraft: tab.hasDraft,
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
    for (final tab in _tabs.toList()) {
      if (tab.host.id != updated.id) continue;
      if (!tab.host.hasSameConnectionAs(updated)) {
        clearHostCredentials(updated.id);
        if (tab.isFile) {
          // Never display a previous server's document under a changed address.
          _close(tab);
          continue;
        }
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
    for (final tab in _tabs.toList()) {
      if (tab.host.endpoint.toLowerCase() != endpoint.toLowerCase()) continue;
      clearHostCredentials(tab.host.id);
      if (tab.isFile) {
        _close(tab);
        continue;
      }
      tab.pane.currentState?.invalidateConnection();
      tab.status = TerminalPaneStatus.disconnected;
    }
    if (mounted) {
      setState(() {});
      _notifyTabsChanged();
    }
  }

  bool hasCredentials(String hostId) => _connections.hasCredentials(hostId);
  void clearHostCredentials(String hostId) => _connections.clear(hostId);
  void primeHostCredentials(
    HostProfile host,
    ConnectionCredentials credentials,
  ) => _connections.prime(host, credentials);
  void primeHostPendingPrivateKey(HostProfile host, String pem) =>
      _connections.primeKey(host, pem);

  Future<bool> confirmHostChange(
    HostProfile host, {
    bool endpoint = false,
  }) async {
    for (final tab in _tabs.toList()) {
      if (endpoint
          ? tab.host.endpoint.toLowerCase() != host.endpoint.toLowerCase()
          : tab.host.id != host.id) {
        continue;
      }
      if (!await _canClose(tab)) return false;
    }
    return true;
  }

  void closeHostTabs(String hostId) {
    clearHostCredentials(hostId);
    for (final tab in _tabs.where((tab) => tab.host.id == hostId).toList()) {
      _close(tab);
    }
  }

  @override
  void dispose() {
    _tabRevision.dispose();
    _progressUpdate?.cancel();
    _progressRefresh?.cancel();
    if (_progressPosted) unawaited(TerminalPlatform.clearProgress());
    super.dispose();
  }

  final _tabRevision = ValueNotifier(0);
  void _notifyTabsChanged() {
    _tabRevision.value++;
    widget.onTabsChanged?.call();
  }

  void _onTaskProgress(_WorkspaceTab tab, TerminalProgressReport report) {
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

  void _onTaskAlert(_WorkspaceTab tab, String title, String body) {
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
    final terminal = _recent
        .where((t) => !t.isFile && _sameHost(host, t.host))
        .firstOrNull;
    if (terminal != null) {
      _select(terminal);
    } else {
      _open(host, host.useTmuxByDefault ? host.effectiveTmuxSession : null);
    }
  }

  void openTabById(String tabId) {
    final tab = _tab(tabId);
    if (tab != null) _select(tab);
  }

  _WorkspaceTab? _tab(String id) => _tabs.where((t) => t.id == id).firstOrNull;
  bool hasTab(String tabId) => _tab(tabId) != null;

  void openHostMonitor(HostProfile host) {
    _active?.pane.currentState?.closeSoftKeyboard();
    unawaited(
      showServerMonitorSheet(
        context,
        host: host,
        connections: _connections,
        brightnessOverride: _sheetBrightness,
      ),
    );
  }

  int _nextNumber(HostProfile host, {required bool files}) {
    final used = {
      for (final tab in _tabs)
        if (_sameHost(host, tab.host) &&
            tab.isFile == files &&
            tab.tmuxSession == null)
          tab.number,
    };
    var number = 1;
    while (used.contains(number)) {
      number++;
    }
    return number;
  }

  void openHostSftp(
    HostProfile host, {
    bool create = false,
    bool fromTerminal = false,
  }) {
    final active = _active;
    final source =
        active != null &&
            _sameHost(active.host, host) &&
            (fromTerminal || create && widget.isVisible)
        ? active
        : null;
    final existing = _recent
        .where((tab) => tab.isFile && _sameHost(tab.host, host))
        .firstOrNull;
    final tab = !create && existing != null
        ? existing
        : _WorkspaceTab(
            host,
            null,
            isFile: true,
            number: _nextNumber(host, files: true),
            fromHome: !widget.isVisible,
            initialDirectory:
                source?.directory ??
                source?.pane.currentState?.reportedDirectory,
          );
    if (!_tabs.contains(tab)) _tabs.add(tab);
    _select(tab, returnTo: source?.isFile == false ? source?.id : null);
  }

  Brightness? get _sheetBrightness =>
      widget.isVisible && _active?.isFile == false
      ? _terminalSheetBrightness()
      : null;

  Brightness _terminalSheetBrightness() => widget
      .settingsController
      .settings
      .terminalPalette
      .resolvedBrightness(Theme.of(context).brightness);

  Future<void> showLauncher() async {
    _active?.pane.currentState?.closeSoftKeyboard();
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await _prompt<Object>(() {
      final hosts = [...widget.hosts]
        ..sort((a, b) {
          if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
          return (b.lastConnectedAt?.microsecondsSinceEpoch ?? 0).compareTo(
            a.lastConnectedAt?.microsecondsSinceEpoch ?? 0,
          );
        });
      final ordered = <String, HostProfile>{
        for (final tab in _recent) tab.host.id: tab.host,
        for (final host in hosts) host.id: host,
      };
      return showTermxSheet<Object>(
        context,
        floating: true,
        brightnessOverride: _sheetBrightness,
        builder: (_) => SessionLauncher(
          hosts: ordered.values.toList(),
          currentId: widget.isVisible ? _active?.host.id : null,
          shortcuts: {
            if (widget.onAddHost != null) LauncherShortcut.addHost,
            if (widget.onQuickConnect != null) LauncherShortcut.quickConnect,
          },
        ),
      );
    });
    if (!mounted) return;
    switch (result) {
      case LauncherShortcut.addHost:
        widget.onAddHost?.call();
      case LauncherShortcut.quickConnect:
        widget.onQuickConnect?.call();
      case SessionTarget choice:
        await launch(choice.host, choice.kind);
    }
  }

  Future<void> launch(HostProfile host, SessionKind kind) async {
    if (!_isCurrentHost(host)) return;
    _active?.pane.currentState?.closeSoftKeyboard();
    switch (kind) {
      case SessionKind.ssh:
        _open(host, null, focusOnConnect: true);
      case SessionKind.sftp:
        openHostSftp(host, create: true);
      case SessionKind.tmux:
        final name = await _prompt<String>(() {
          final connection = _findLiveConnection(host);
          return showTmuxSessionSheet(
            context,
            hostLabel: host.name,
            brightnessOverride: _sheetBrightness,
            localNames: _tabs
                .where((t) => _sameHost(t.host, host))
                .map((t) => t.tmuxSession)
                .nonNulls
                .toSet(),
            baseSessionName: host.effectiveTmuxSession,
            loadSessions: connection?.listTmuxSessions,
            onKillSession: connection?.killTmuxSession,
          );
        });
        if (!mounted || name == null || !_isCurrentHost(host)) return;
        _open(host, name, focusOnConnect: true);
    }
    if (!widget.isVisible) widget.onShowWorkspace?.call();
  }

  SshConnection? _findLiveConnection(
    HostProfile host, {
    _WorkspaceTab? preferred,
  }) {
    for (final tab in [?preferred, ..._recent]) {
      if (!_sameHost(tab.host, host) || !tab.host.hasSameConnectionAs(host)) {
        continue;
      }
      final connection = tab.isFile
          ? tab.files.currentState?.connectedConnection
          : tab.pane.currentState?.connectedConnection;
      if (connection?.lease?.target == host.sshTarget) return connection;
    }
    return null;
  }

  void _open(
    HostProfile host,
    String? tmuxSession, {
    bool focusOnConnect = false,
  }) {
    if (tmuxSession != null) {
      final existing = _tabs
          .where((t) => _sameHost(t.host, host) && t.tmuxSession == tmuxSession)
          .firstOrNull;
      if (existing != null) {
        _select(existing);
        return;
      }
    }
    final tab = _WorkspaceTab(
      host,
      tmuxSession,
      focusOnConnect: focusOnConnect,
      number: tmuxSession == null ? _nextNumber(host, files: false) : 1,
    );
    _tabs.add(tab);
    _select(tab);
  }

  void _select(_WorkspaceTab tab, {String? returnTo}) {
    if (_active != tab) {
      _active?.pane.currentState?.closeSoftKeyboard();
      FocusManager.instance.primaryFocus?.unfocus();
    }
    tab.returnTo = returnTo;
    _recent.remove(tab);
    _recent.insert(0, tab);
    setState(() => _active = tab);
    _notifyTabsChanged();
  }

  Future<bool> _canClose(_WorkspaceTab tab) async {
    final files = tab.files.currentState;
    if (files == null) return true;
    final l10n = context.l10n;
    if (files.guard.saving?.call() == true) {
      showTermxToast(context, l10n.sftpTransferBusy);
      return false;
    }
    if (files.guard.hasDraft?.call() == true) {
      if (!await showTermxConfirmSheet(
        context,
        title: l10n.confirmDiscardEditTitle,
        subtitle: '${tab.host.name} · ${tab.sessionLabel}',
        confirmLabel: l10n.discard,
        destructive: true,
      )) {
        return false;
      }
    }
    if (!mounted) return false;
    if (files.transferring) {
      return showTermxConfirmSheet(
        context,
        title: l10n.cancelTransferAndClose,
        subtitle: '${tab.host.name} · ${tab.sessionLabel}',
        confirmLabel: l10n.closeTab,
        destructive: true,
      );
    }
    return true;
  }

  Future<void> closeTabById(String id) async {
    final tab = _tab(id);
    if (tab != null && await _canClose(tab) && mounted) _close(tab);
  }

  void _close(_WorkspaceTab tab) {
    if (!_tabs.remove(tab)) return;
    _recent.remove(tab);
    _taskProgress.remove(tab);
    _scheduleTaskProgress();
    if (!_tabs.any((t) => _sameHost(t.host, tab.host))) {
      clearHostCredentials(tab.host.id);
    }
    if (_tabs.isEmpty) {
      setState(() => _active = null);
      _notifyTabsChanged();
      widget.onShowHosts();
    } else {
      setState(() => _active = _recent.first);
      _notifyTabsChanged();
    }
  }

  void _onPaneStatusChanged(_WorkspaceTab tab, TerminalPaneStatus status) {
    if (!_tabs.contains(tab) || tab.status == status) return;
    tab.status = status;
    if (status != TerminalPaneStatus.connected) {
      tab.remoteTitle = null;
      tab.shellCommand = null;
      tab.lastTaskAlert = null;
      if (_taskProgress.remove(tab) != null) _scheduleTaskProgress();
    }
    if (status == TerminalPaneStatus.connected) {
      widget.onHostConnected?.call(tab.host);
    }
    if (mounted) {
      setState(() {});
      _notifyTabsChanged();
    }
  }

  Future<T?> _prompt<T>(Future<T?> Function() show) {
    final result = _pendingPrompt.then<T?>(
      (_) async => mounted ? await show() : null,
    );
    _pendingPrompt = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  _WorkspaceTab? _neighborTab(int direction) {
    final active = _active;
    if (active == null) return null;
    final ring = _tabs;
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

  Future<void> showSwitcher() async {
    _active?.pane.currentState?.closeSoftKeyboard();
    FocusManager.instance.primaryFocus?.unfocus();
    await showTermxSheet<void>(
      context,
      floating: true,
      brightnessOverride: _sheetBrightness,
      builder: (sheetCtx) => ListenableBuilder(
        listenable: _tabRevision,
        builder: (sheetCtx, _) => WorkspaceSwitcherSheet(
          tabs: [
            for (final t in _tabs)
              SwitcherTabItem(
                tabId: t.id,
                host: t.host,
                sessionLabel: t.sessionLabel,
                type: t.shortName,
                hasDraft: t.hasDraft,
                isFile: t.isFile,
                isActive: t == _active,
                isConnected: t.status == TerminalPaneStatus.connected,
                isConnecting:
                    t.status == TerminalPaneStatus.connecting ||
                    t.status == TerminalPaneStatus.preparing,
              ),
          ],
          onSelectTab: (id) {
            Navigator.pop(sheetCtx);
            openTabById(id);
            if (!widget.isVisible) widget.onShowWorkspace?.call();
          },
          onCloseTab: (id) async {
            await closeTabById(id);
            if (!sheetCtx.mounted) return;
            if (_tabs.isEmpty) {
              Navigator.pop(sheetCtx);
            }
          },
          onNewSession: () {
            Navigator.pop(sheetCtx);
            unawaited(showLauncher());
          },
        ),
      ),
    );
  }

  Future<void> _killRemoteTmuxSession(_WorkspaceTab active) async {
    final l10n = context.l10n;
    final tmux = active.tmuxSession;
    final conn = _findLiveConnection(active.host, preferred: active);
    if (tmux == null || conn == null) {
      showTermxToast(context, l10n.killRemoteTmuxOffline);
      return;
    }
    final confirmed = await showTermxConfirmSheet(
      context,
      title: l10n.confirmKillRemoteTmuxTitle,
      subtitle: '${active.host.name} · $tmux',
      destructiveIcon: Icons.stop_circle_outlined,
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

  Future<void> _renameTmuxSession(_WorkspaceTab active, String newName) async {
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
      brightnessOverride: _sheetBrightness,
      floating: true,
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
        await closeTabById(active.id);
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
      floating: true,
      compact: true,
      brightnessOverride: _sheetBrightness,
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
            title: active.host.name,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SessionLaunchBar(
                  onSelected: (kind) {
                    Navigator.pop(sheetCtx);
                    unawaited(launch(active.host, kind));
                  },
                ),
                TermxSettingsGroup(
                  children: [
                    TermxSettingsRow(
                      label: l10n.newElsewhere,
                      leading: LineIcon(Glyph.plus, color: palette.ink2),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        unawaited(showLauncher());
                      },
                    ),
                    TermxSettingsRow(
                      label: l10n.serverMonitor,
                      leading: LineIcon(Glyph.pulse, color: palette.ink2),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        openHostMonitor(active.host);
                      },
                    ),
                    TermxSettingsRow(
                      label: l10n.copyAddress,
                      subtitle: active.host.displayAddress,
                      leading: LineIcon(Glyph.copy, color: palette.ink2),
                      onTap: () async {
                        Navigator.pop(sheetCtx);
                        await copyTermxText(context, active.host.address);
                      },
                    ),
                    if (hasTmux && isConnected)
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
                            brightnessOverride: _sheetBrightness,
                          );
                          if (next != null && mounted) {
                            await _renameTmuxSession(active, next);
                          }
                        },
                      ),
                    if (!active.isFile)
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
                    if (!active.isFile)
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
                            adaptToTerminal: !active.isFile,
                            keyVault: widget.keyVault,
                            vaultKeyCount: widget.vaultKeyCount,
                            onVaultChanged: widget.onVaultChanged,
                            getHosts: () => widget.hosts,
                            onImportHosts: widget.onImportHosts,
                            brightnessOverride: _sheetBrightness,
                          ),
                        );
                      },
                    ),
                  ],
                ),
                TermxSettingsRow(
                  label: l10n.closeTab,
                  leading: LineIcon(Glyph.close, color: palette.danger),
                  destructive: true,
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    unawaited(closeTabById(active.id));
                  },
                ),
                if (hasTmux && isConnected)
                  TermxSettingsRow(
                    label: l10n.killRemoteTmux,
                    leading: Icon(
                      Icons.stop_circle_outlined,
                      color: palette.danger,
                      size: 20,
                    ),
                    destructive: true,
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      unawaited(_killRemoteTmuxSession(active));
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
    if (_active?.isFile == true) return;
    final active = _active;
    if (active == null || _tabs.length <= 1) return;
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
    if (_termDrag.move(e.pointer, e.position)) {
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
      if (e is PointerUpEvent && (dx.abs() >= 68 || isQuickFlick)) {
        _cycleSession(dx < 0 ? 1 : -1);
      }
      setState(() {});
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
        final filesVisible = active?.isFile == true;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: filesVisible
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
            backgroundColor: chrome.dock,
            resizeToAvoidBottomInset: true,
            body: Stack(
              fit: StackFit.expand,
              children: [
                Visibility(
                  visible: !filesVisible,
                  maintainState: true,
                  child: TermxSheetBrightnessScope(
                    brightness: chrome.brightness,
                    colorway: settings.colorway,
                    child: SafeArea(
                      bottom: false,
                      child: Column(
                        children: [
                          _buildSlimTopBar(chrome, active),
                          Expanded(
                            child: _buildTerminalStage(chrome, active, screenW),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                for (final tab in _tabs.where((t) => t.isFile))
                  Visibility(
                    key: ValueKey(tab.id),
                    visible: active == tab,
                    maintainState: true,
                    child: ExcludeFocus(
                      excluding: !widget.isVisible || active != tab,
                      child: FileSession(
                        key: tab.files,
                        host: tab.host,
                        connections: _connections,
                        count: _tabs.length,
                        initialDirectory: tab.initialDirectory,
                        label: tab.shortName,
                        onSwitch: showSwitcher,
                        onActions: _openSessionActionsSheet,
                        onMenu: _openWorkspaceMoreSheet,
                        onCycle: _cycleSession,
                        onBack: _backFromFiles,
                        onConnecting: () => _onPaneStatusChanged(
                          tab,
                          TerminalPaneStatus.connecting,
                        ),
                        onOffline: () => _onPaneStatusChanged(
                          tab,
                          TerminalPaneStatus.disconnected,
                        ),
                        onCancelled: () {
                          if (tab.directory != null) return;
                          final backHome = tab.fromHome && _active == tab;
                          _close(tab);
                          if (backHome && _tabs.isNotEmpty) {
                            widget.onShowHosts();
                          }
                        },
                        onDirectory: (path) {
                          if (!_tabs.contains(tab)) return;
                          final changed = tab.directory != path;
                          tab.directory = path;
                          if (tab.status != TerminalPaneStatus.connected) {
                            _onPaneStatusChanged(
                              tab,
                              TerminalPaneStatus.connected,
                            );
                          } else if (changed) {
                            _notifyTabsChanged();
                          }
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSlimTopBar(TermxTerminalChrome chrome, _WorkspaceTab? active) =>
      TerminalTopBar(
        chrome: chrome,
        hostName: active?.host.name ?? '',
        sessionLabel: active?.sessionLabel ?? '',
        status: active?.status,
        command: active?.shellCommand,
        onBack: () {
          active?.pane.currentState?.closeSoftKeyboard();
          widget.onShowHosts();
        },
        onSwitch: showSwitcher,
        onCycle: _cycleSession,
        onSessionActions: _openSessionActionsSheet,
        count: _tabs.length,
        onFiles: () {
          if (active != null) openHostSftp(active.host, fromTerminal: true);
        },
        onNewSession: () {
          if (active == null) return;
          TermxFeedback.tap(context);
          active.pane.currentState?.closeSoftKeyboard();
          unawaited(launch(active.host, SessionKind.ssh));
        },
        onLauncher: showLauncher,
        onMenu: () {
          TermxFeedback.tap(context);
          _openWorkspaceMoreSheet();
        },
      );

  Widget _buildTerminalStage(
    TermxTerminalChrome chrome,
    _WorkspaceTab? active,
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

    final terminals = _tabs.where((t) => !t.isFile).toList();
    if (terminals.isEmpty) return const SizedBox.shrink();
    final activeIndex = terminals
        .indexOf(active)
        .clamp(0, terminals.length - 1);
    final peekingNeighbor = _termDrag.locked && _termDrag.dx.abs() > 14
        ? _neighborTab(_termDrag.dx < 0 ? 1 : -1)
        : null;
    final peekProgress = (_termDrag.dx.abs() / 96.0).clamp(0.0, 1.0);
    final settings = widget.settingsController.settings;
    // Read the keyboard before the resizing Scaffold consumes its insets.
    final kbUp = MediaQuery.viewInsetsOf(context).bottom > 0;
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
                for (final tab in terminals)
                  TickerMode(
                    key: ValueKey(tab.id),
                    enabled: widget.isVisible && tab == active,
                    child: ExcludeFocus(
                      excluding: !widget.isVisible || tab != active,
                      child: TerminalPane(
                        key: tab.pane,
                        host: tab.host,
                        connections: _connections,
                        settingsController: widget.settingsController,
                        tmuxSession: tab.tmuxSession,
                        focusOnConnect: tab.focusOnConnect,
                        keyboardVisible: kbUp,
                        isVisible: widget.isVisible && tab == active,
                        keepConnectionActive: widget.isVisible && tab == active,
                        onStatusChanged: (status) =>
                            _onPaneStatusChanged(tab, status),
                        onDirectoryChanged: () {
                          if (tab.tmuxSession != null ||
                              tab.remoteTitle != null) {
                            return;
                          }
                          setState(() {});
                          _notifyTabsChanged();
                        },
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
                                _open(host, null, focusOnConnect: true);
                                _close(tab);
                              },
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
