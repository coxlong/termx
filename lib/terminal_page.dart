import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm3/xterm.dart';

import 'connection_credentials.dart';
import 'host_store.dart';
import 'monitor/server_monitor_sheet.dart';
import 'settings_sheet.dart';
import 'settings_store.dart';
import 'sftp/sftp_pane.dart';
import 'ssh_connection.dart';
import 'terminal/extra_keys_bar.dart';
import 'terminal/virtual_keyboard.dart';
import 'theme/terminal_palettes.dart';
import 'theme/termx_theme.dart';
import 'tmux_session_dialog.dart';
import 'ui/common_widgets.dart';

enum _WorkspacePane { term, sftp }

/// Lightweight live snapshot of an open tab for Home's Living Terminal Jewel & chips.
class WorkspaceTabSnapshot {
  const WorkspaceTabSnapshot({
    required this.host,
    required this.tmuxSession,
    required this.isActive,
    required this.isConnected,
    required this.isConnecting,
    required this.previewLines,
  });

  final HostProfile host;
  final String? tmuxSession;
  final bool isActive;
  final bool isConnected;
  final bool isConnecting;
  final List<String> previewLines;

  String get sessionLabel => tmuxSession ?? 'SSH';
  String get latestLine => previewLines.isNotEmpty ? previewLines.last : host.address;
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
    this.onEditHost,
  });

  final HostStore store;
  final List<HostProfile> hosts;
  final SettingsController settingsController;
  final VoidCallback onShowHosts;
  final bool isVisible;
  final VoidCallback? onTabsChanged;
  final void Function(HostProfile host)? onHostConnected;
  final VoidCallback? onAddHost;
  final void Function(HostProfile host)? onEditHost;

  @override
  State<TerminalWorkspace> createState() => TerminalWorkspaceState();
}

class _TerminalTab {
  _TerminalTab(this.host, this.tmuxSession);

  HostProfile host;
  String? tmuxSession;
  final pane = GlobalKey<_TerminalPaneState>();
  _TerminalState status = _TerminalState.preparing;

  String get sessionLabel => tmuxSession ?? 'SSH';
}

class TerminalWorkspaceState extends State<TerminalWorkspace>
    with SingleTickerProviderStateMixin {
  final _tabs = <_TerminalTab>[];
  final _hostCredentials =
      <String, ({HostProfile host, ConnectionCredentials credentials})>{};
  _TerminalTab? _active;
  Future<void> _pendingPrompt = Future.value();

  // Workspace view mode: Terminal (0.0) <-> Full-Screen SFTP Depth-Slide (1.0)
  late final AnimationController _sftpSlide = AnimationController(
    vsync: this,
    value: 0,
    duration: TermxMotion.page,
  );
  _WorkspacePane _pane = _WorkspacePane.term;
  bool _sftpDragging = false;
  bool _sftpDragLocked = false;
  double _sftpDragStartX = 0;
  double _sftpDragStartY = 0;
  double _sftpDragDx = 0;

  // Pure reading mode (swipe down floating browse dock -> 0px chrome)
  bool _dockMinimized = false;

  // Topbar horizontal swipe state
  double _topbarSwipeDx = 0;

  // Terminal body 28px safe-zone horizontal session swipe state
  int? _swipePointerId;
  bool _termSwipeTracking = false;
  bool _termSwipeLocked = false;
  double _termSwipeStartX = 0;
  double _termSwipeStartY = 0;
  double _termSwipeDx = 0;
  DateTime? _termSwipeStartAt;

  bool get hasTabs => _tabs.isNotEmpty;
  int get tabCount => _tabs.length;
  String? get activeHostName => _active?.host.name;
  String? get activeSessionLabel => _active == null
      ? null
      : _active!.tmuxSession != null
      ? 'tmux · ${_active!.tmuxSession}'
      : 'SSH';

  List<WorkspaceTabSnapshot> get tabSnapshots => [
    for (final tab in _tabs)
      WorkspaceTabSnapshot(
        host: tab.host,
        tmuxSession: tab.tmuxSession,
        isActive: identical(tab, _active),
        isConnected: tab.status == _TerminalState.connected,
        isConnecting:
            tab.status == _TerminalState.connecting ||
            tab.status == _TerminalState.preparing,
        previewLines: tab.pane.currentState?.extractPreviewLines() ?? const [],
      ),
  ];

  int tabCountForHost(HostProfile host) =>
      _tabs.where((tab) => _sameHost(tab.host, host)).length;

  bool hasConnectedTabForHost(HostProfile host) => _tabs.any(
    (tab) =>
        _sameHost(tab.host, host) && tab.status == _TerminalState.connected,
  );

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
        tab.status = _TerminalState.disconnected;
      }
      tab.host = updated;
      changed = true;
    }
    if (changed && mounted) {
      setState(() {});
      _notifyTabsChanged();
    }
  }

  void clearHostCredentials(String hostId) {
    _hostCredentials.remove(hostId);
  }

  ConnectionCredentials? _readSessionCredentials(HostProfile host) {
    final saved = _hostCredentials[host.id];
    return saved != null && saved.host.hasSameConnectionAs(host)
        ? saved.credentials
        : null;
  }

  void closeHostTabs(String hostId) {
    _hostCredentials.remove(hostId);
    final hadTabs = _tabs.any((tab) => tab.host.id == hostId);
    if (!hadTabs) return;
    final activeRemoved = _active?.host.id == hostId;
    _tabs.removeWhere((tab) => tab.host.id == hostId);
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
    _sftpSlide.dispose();
    _hostCredentials.clear();
    super.dispose();
  }

  void _notifyTabsChanged() => widget.onTabsChanged?.call();

  void openHost(HostProfile host) {
    _setPane(_WorkspacePane.term, animate: false);
    _open(
      host,
      host.useTmuxByDefault ? host.effectiveTmuxSession : null,
      reuseSshTab: true,
    );
  }

  void openHostSession(HostProfile host, String? tmuxSession) {
    _setPane(_WorkspacePane.term, animate: false);
    _open(host, tmuxSession, reuseSshTab: tmuxSession == null);
  }

  void openHostMonitor(HostProfile host) {
    _setPane(_WorkspacePane.term, animate: false);
    final existing = _tabs.where((t) => _sameHost(t.host, host)).firstOrNull;
    if (existing != null) {
      _select(existing);
    } else {
      _open(
        host,
        host.useTmuxByDefault ? host.effectiveTmuxSession : null,
        reuseSshTab: true,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openMonitorSheet();
    });
  }

  void openHostSftp(HostProfile host) {
    final existing = _tabs.where((t) => _sameHost(t.host, host)).firstOrNull;
    if (existing != null) {
      _select(existing);
    } else {
      _open(
        host,
        host.useTmuxByDefault ? host.effectiveTmuxSession : null,
        reuseSshTab: true,
      );
    }
    _setPane(_WorkspacePane.sftp);
  }

  Future<void> openNewSessionForHost(HostProfile host) async {
    final sameHost = _tabs.where((tab) => _sameHost(tab.host, host));
    final localNames = sameHost.map((tab) => tab.tmuxSession).nonNulls.toSet();
    final connection = _findLiveConnection(host);
    final selection = await _prompt(() {
      if (!mounted || !_isCurrentHost(host)) {
        return Future<TmuxSessionSelection?>.value();
      }
      return showTmuxSessionSheet(
        context,
        hostLabel: host.address,
        useTmux: host.useTmuxByDefault,
        localNames: localNames,
        baseSessionName: host.effectiveTmuxSession,
        loadSessions: connection?.listTmuxSessions,
        onKillSession: connection?.killTmuxSession,
      );
    });
    if (!mounted) return;
    if (selection != null && _isCurrentHost(host)) {
      _setPane(_WorkspacePane.term, animate: false);
      _open(host, selection.name);
    } else if (_tabs.isEmpty) {
      widget.onShowHosts();
    }
  }

  SshConnection? _findLiveConnection(
    HostProfile host, {
    _TerminalTab? preferred,
  }) {
    for (final tab in [?preferred, ..._tabs]) {
      if (!_sameHost(tab.host, host) || !tab.host.hasSameConnectionAs(host)) {
        continue;
      }
      final connection = tab.pane.currentState?._connectedConnection;
      if (connection?.lease?.target == host.sshTarget) return connection;
    }
    return null;
  }

  void _open(
    HostProfile host,
    String? tmuxSession, {
    bool reuseSshTab = false,
  }) {
    if (tmuxSession != null || reuseSshTab) {
      for (final tab in _tabs) {
        if (_sameHost(tab.host, host) && tab.tmuxSession == tmuxSession) {
          _select(tab);
          return;
        }
      }
    }
    final tab = _TerminalTab(host, tmuxSession);
    _tabs.add(tab);
    _select(tab);
    _notifyTabsChanged();
  }

  void _select(_TerminalTab tab) {
    setState(() => _active = tab);
    _notifyTabsChanged();
  }

  void _close(_TerminalTab tab) {
    final index = _tabs.indexOf(tab);
    if (index == -1) return;
    _tabs.removeAt(index);
    if (!_tabs.any((other) => other.host.id == tab.host.id)) {
      _hostCredentials.remove(tab.host.id);
    }
    if (_tabs.isEmpty) {
      _setPane(_WorkspacePane.term, animate: false);
      setState(() => _active = null);
      _notifyTabsChanged();
      widget.onShowHosts();
    } else {
      _select(
        _active == tab ? _tabs[index.clamp(0, _tabs.length - 1)] : _active!,
      );
    }
  }

  void _onPaneStatusChanged(_TerminalTab tab, _TerminalState status) {
    if (tab.status == status) return;
    tab.status = status;
    if (status == _TerminalState.connected) {
      widget.onHostConnected?.call(tab.host);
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
    if (next == _WorkspacePane.sftp) {
      _active?.pane.currentState?.closeSoftKeyboard();
    }
    setState(() => _pane = next);
    final target = next == _WorkspacePane.sftp ? 1.0 : 0.0;
    if (!animate) {
      _sftpSlide.value = target;
    } else {
      _sftpSlide.animateTo(
        target,
        duration: TermxMotion.page,
        curve: TermxMotion.ease,
      );
    }
  }

  void _openMonitorSheet() {
    final active = _active;
    if (active == null) return;
    active.pane.currentState?.closeSoftKeyboard();
    if (_pane != _WorkspacePane.term) {
      _setPane(_WorkspacePane.term);
    }
    unawaited(
      showServerMonitorSheet(
        context,
        host: active.host,
        getLease: () => _findLiveConnection(active.host, preferred: active)?.lease,
        onReconnect: () => active.pane.currentState?.reconnect(),
      ),
    );
  }

  /// Tabs eligible for horizontal swipe switching (prefers same host's sessions,
  /// falls back to all open tabs if host only has 1 tab).
  List<_TerminalTab> _swipeRingFor(_TerminalTab active) {
    final sameHost = _tabs
        .where((t) => _sameHost(t.host, active.host))
        .toList();
    return sameHost.length > 1 ? sameHost : _tabs;
  }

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
    if (next == null) {
      showTermxToast(context, '当前主机只有一个会话');
      return;
    }
    if (widget.settingsController.settings.hapticFeedback) {
      HapticFeedback.selectionClick();
    }
    _select(next);
    showTermxToast(context, '已切换到 ${next.host.name} / ${next.sessionLabel}');
  }

  Future<void> _addSession(_TerminalTab current) async {
    final host =
        widget.hosts
            .where((host) => _sameHost(host, current.host))
            .firstOrNull ??
        current.host;
    await openNewSessionForHost(host);
  }

  Future<void> _openSwitcherSheet() async {
    final active = _active;
    if (active == null) return;
    active.pane.currentState?.closeSoftKeyboard();
    await showTermxSheet<void>(
      context,
      builder: (_) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final currentActive = _active;
          if (currentActive == null) return const SizedBox.shrink();
          return _WorkspaceSwitcherSheet(
            hosts: widget.hosts,
            tabs: _tabs,
            activeTab: currentActive,
            onSelectTab: (tab) {
              Navigator.of(sheetCtx).pop();
              _setPane(_WorkspacePane.term, animate: false);
              _select(tab);
            },
            onCloseTab: (tab) {
              _close(tab);
              if (_tabs.isEmpty) {
                Navigator.of(sheetCtx).pop();
              } else {
                setSheetState(() {});
              }
            },
            onConnectHost: (host) {
              Navigator.of(sheetCtx).pop();
              openHost(host);
            },
            onNewSessionForHost: (host) {
              Navigator.of(sheetCtx).pop();
              unawaited(openNewSessionForHost(host));
            },
            onAddHost: widget.onAddHost == null
                ? null
                : () {
                    Navigator.of(sheetCtx).pop();
                    widget.onShowHosts();
                    widget.onAddHost!();
                  },
          );
        },
      ),
    );
  }

  Future<void> _openSessionActionsSheet(_TerminalTab tab) async {
    tab.pane.currentState?.closeSoftKeyboard();
    await showTermxSheet<void>(
      context,
      builder: (_) => _SessionActionsSheet(
        tab: tab,
        onRename: (newName) async {
          final conn = _findLiveConnection(tab.host, preferred: tab);
          final oldName = tab.tmuxSession;
          if (conn != null && oldName != null) {
            await conn.renameTmuxSession(oldName, newName);
          }
          if (!mounted) return;
          setState(() => tab.tmuxSession = newName);
          _notifyTabsChanged();
          showTermxToast(context, '会话已重命名为 $newName');
        },
        onDetach: () {
          Navigator.of(context).pop();
          _close(tab);
        },
        onKill: () async {
          final conn = _findLiveConnection(tab.host, preferred: tab);
          final sessName = tab.tmuxSession;
          if (conn != null && sessName != null) {
            try {
              final remote = await conn.listTmuxSessions();
              final match = remote
                  .where((r) => r.name == sessName)
                  .firstOrNull;
              if (match != null) {
                await conn.killTmuxSession(match.id);
              }
            } catch (_) {
              if (mounted) showTermxToast(context, '无法终止远端会话，已本地关闭标签');
            }
          }
          if (mounted) {
            Navigator.of(context).pop();
            _close(tab);
          }
        },
      ),
    );
  }

  Future<void> _openWorkspaceMoreSheet(_TerminalTab active) async {
    active.pane.currentState?.closeSoftKeyboard();
    await showTermxSheet<void>(
      context,
      builder: (_) => ListenableBuilder(
        listenable: widget.settingsController,
        builder: (sheetCtx, _) {
          final settings = widget.settingsController.settings;
          final palette = TermxPalette.of(sheetCtx);
          return TermxSheetFrame(
            title: '工作台选项',
            subtitle: '${active.host.name} · ${active.sessionLabel}',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TermxSettingsGroup(
                  children: [
                    TermxSettingsRow(
                      label: '打开会话',
                      trailing: Icon(
                        Icons.add_rounded,
                        size: TermxSizes.iconStd,
                        color: palette.ink3,
                      ),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        unawaited(_addSession(active));
                      },
                    ),
                    TermxSettingsRow(
                      label: '服务器状态',
                      trailing: Icon(
                        Icons.monitor_heart_outlined,
                        size: TermxSizes.iconStd,
                        color: palette.ink3,
                      ),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        _openMonitorSheet();
                      },
                    ),
                    TermxSettingsRow(
                      label: '文件管理（SFTP）',
                      trailing: Icon(
                        Icons.folder_outlined,
                        size: TermxSizes.iconStd,
                        color: palette.ink3,
                      ),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        _setPane(_WorkspacePane.sftp);
                      },
                    ),
                    TermxSettingsRow(
                      label: '纯净阅读模式',
                      subtitle: '隐藏底部悬浮控制栏，释放最大视野',
                      onTap: () =>
                          setState(() => _dockMinimized = !_dockMinimized),
                      trailing: TermxSpringSwitch(
                        value: _dockMinimized,
                        onChanged: (v) => setState(() => _dockMinimized = v),
                      ),
                    ),
                    TermxSettingsRow(
                      label: '28px 边缘安全区提示',
                      subtitle: '显示系统返回手势避让边界线',
                      onTap: () => widget.settingsController.setShowSafeZones(
                        !settings.showSafeZones,
                      ),
                      trailing: TermxSpringSwitch(
                        value: settings.showSafeZones,
                        onChanged: widget.settingsController.setShowSafeZones,
                      ),
                    ),
                    TermxSettingsRow(
                      label: '会话管理',
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        unawaited(_openSessionActionsSheet(active));
                      },
                    ),
                    TermxSettingsRow(
                      label: '外观与设置',
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        unawaited(
                          showSettingsSheet(
                            context,
                            controller: widget.settingsController,
                          ),
                        );
                      },
                    ),
                    TermxSettingsRow(
                      label: '清屏',
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        active.pane.currentState?.clearTerminal();
                      },
                    ),
                    TermxSettingsRow(
                      label: '重新连接',
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        active.pane.currentState?.reconnect();
                      },
                    ),
                  ],
                ),
                if (active.status != _TerminalState.disconnected) ...[
                  const SizedBox(height: TermxSpacing.stackGap),
                  TermxDangerSoftButton(
                    label: '断开连接',
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      active.pane.currentState?.disconnect();
                    },
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  // ─── Safe-Zone 28px Horizontal Session Swipe on Terminal Stage ───

  void _onTermPointerDown(PointerDownEvent e, double stageWidth) {
    if (_pane != _WorkspacePane.term) return;
    if (_swipePointerId != null) {
      // Multi-touch (pinch-to-zoom) cancels swipe tracking.
      _cancelTermSwipe();
      return;
    }
    final lx = e.localPosition.dx;
    if (lx < TermxSpacing.safeEdge || lx > stageWidth - TermxSpacing.safeEdge) {
      return;
    }
    _swipePointerId = e.pointer;
    _termSwipeTracking = true;
    _termSwipeLocked = false;
    _termSwipeStartX = e.localPosition.dx;
    _termSwipeStartY = e.localPosition.dy;
    _termSwipeDx = 0;
    _termSwipeStartAt = DateTime.now();
  }

  void _onTermPointerMove(PointerMoveEvent e) {
    if (!_termSwipeTracking || e.pointer != _swipePointerId) return;
    final dx = e.localPosition.dx - _termSwipeStartX;
    final dy = e.localPosition.dy - _termSwipeStartY;
    if (!_termSwipeLocked) {
      if (dy.abs() > 12 && dy.abs() >= dx.abs() * 0.6) {
        _cancelTermSwipe();
        return;
      }
      if (dx.abs() > 16 && dx.abs() > dy.abs() * 1.8) {
        setState(() {
          _termSwipeLocked = true;
          _termSwipeDx = dx;
        });
      }
      return;
    }
    setState(() => _termSwipeDx = dx);
  }

  void _onTermPointerEnd(PointerEvent e) {
    if (e.pointer != _swipePointerId) return;
    final wasLocked = _termSwipeLocked;
    final dx = _termSwipeDx;
    final dt = _termSwipeStartAt == null
        ? 999
        : DateTime.now().difference(_termSwipeStartAt!).inMilliseconds;
    _cancelTermSwipe();
    if (!wasLocked) return;
    final commit = dx.abs() >= 44 || (dt < 220 && dx.abs() >= 30);
    if (commit) {
      _cycleSession(dx < 0 ? 1 : -1);
    }
  }

  void _cancelTermSwipe() {
    final hadLock = _termSwipeLocked || _termSwipeDx != 0;
    _swipePointerId = null;
    _termSwipeTracking = false;
    _termSwipeLocked = false;
    _termSwipeDx = 0;
    _termSwipeStartAt = null;
    if (hadLock && mounted) setState(() {});
  }

  // ─── Safe-Zone Right Swipe on SFTP Pane Back to Terminal ───

  void _onSftpPointerDown(PointerDownEvent e, double width) {
    if (_pane != _WorkspacePane.sftp) return;
    final lx = e.localPosition.dx;
    if (lx < TermxSpacing.safeEdge || lx > width - TermxSpacing.safeEdge) {
      return;
    }
    _sftpDragging = true;
    _sftpDragLocked = false;
    _sftpDragStartX = e.localPosition.dx;
    _sftpDragStartY = e.localPosition.dy;
    _sftpDragDx = 0;
  }

  void _onSftpPointerMove(PointerMoveEvent e, double width) {
    if (!_sftpDragging) return;
    final dx = e.localPosition.dx - _sftpDragStartX;
    final dy = e.localPosition.dy - _sftpDragStartY;
    if (!_sftpDragLocked) {
      if (dy.abs() > 12 && dy.abs() >= dx.abs() * 0.6) {
        _sftpDragging = false;
        return;
      }
      if (dx > 16 && dx > dy.abs() * 1.8) {
        setState(() => _sftpDragLocked = true);
      } else {
        return;
      }
    }
    _sftpDragDx = dx.clamp(0.0, width);
    _sftpSlide.value = (1.0 - _sftpDragDx / width).clamp(0.0, 1.0);
  }

  void _onSftpPointerEnd(double width) {
    if (!_sftpDragging) return;
    final wasLocked = _sftpDragLocked;
    final dx = _sftpDragDx;
    _sftpDragging = false;
    if (wasLocked) {
      setState(() => _sftpDragLocked = false);
      if (dx > width * 0.22) {
        _setPane(_WorkspacePane.term);
      } else {
        _setPane(_WorkspacePane.sftp);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _active;
    if (active == null) return const SizedBox.shrink();

    return ListenableBuilder(
      listenable: widget.settingsController,
      builder: (context, _) {
        final settings = widget.settingsController.settings;
        final appBrightness = Theme.of(context).brightness;
        final termTheme = settings.terminalPalette.resolve(
          appBrightness,
          settings.colorway,
        );
        final chrome = settings.terminalPalette.resolveChrome(
          appBrightness,
          settings.colorway,
        );
        final isTermDark = chrome.isDark;
        final sameHostTabs = _tabs
            .where((t) => _sameHost(t.host, active.host))
            .toList();

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: _pane == _WorkspacePane.sftp
                ? (appBrightness == Brightness.dark
                      ? Brightness.light
                      : Brightness.dark)
                : (isTermDark ? Brightness.light : Brightness.dark),
            statusBarBrightness: _pane == _WorkspacePane.sftp
                ? appBrightness
                : (isTermDark ? Brightness.dark : Brightness.light),
            systemNavigationBarColor: termTheme.background,
            systemNavigationBarIconBrightness: isTermDark
                ? Brightness.light
                : Brightness.dark,
          ),
          child: PopScope(
            canPop: _pane == _WorkspacePane.term,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && _pane == _WorkspacePane.sftp) {
                _setPane(_WorkspacePane.term);
              }
            },
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stageW = constraints.maxWidth;
                return AnimatedBuilder(
                  animation: _sftpSlide,
                  builder: (context, _) {
                    final sftpP = _sftpSlide.value.clamp(0.0, 1.0);
                    final termScale = 1.0 - sftpP * 0.06;
                    final termShiftX = -sftpP * stageW * 0.14;
                    final termOpacity = 1.0 - sftpP * 0.58;
                    final sftpShiftX = (1.0 - sftpP) * stageW;

                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        // ─── BASE LAYER: FLUID TERMINAL ───
                        IgnorePointer(
                          ignoring: sftpP > 0.5,
                          child: Transform.translate(
                            offset: Offset(termShiftX, 0),
                            child: Transform.scale(
                              scale: termScale,
                              child: Opacity(
                                opacity: termOpacity,
                                child: Scaffold(
                                  backgroundColor: termTheme.background,
                                  body: SafeArea(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        _buildSlimTopBar(
                                          active: active,
                                          sameHostTabs: sameHostTabs,
                                          chrome: chrome,
                                        ),
                                        Expanded(
                                          child: _buildTerminalStage(
                                            active: active,
                                            stageWidth: stageW,
                                            chrome: chrome,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // ─── SLIDE-OVER LAYER: FULL-SCREEN DEPTH-SLIDE SFTP ───
                        if (sftpP > 0.001)
                          Transform.translate(
                            offset: Offset(sftpShiftX, 0),
                            child: Listener(
                              onPointerDown: (e) =>
                                  _onSftpPointerDown(e, stageW),
                              onPointerMove: (e) =>
                                  _onSftpPointerMove(e, stageW),
                              onPointerUp: (_) => _onSftpPointerEnd(stageW),
                              onPointerCancel: (_) => _onSftpPointerEnd(stageW),
                              child: ClipRRect(
                                borderRadius: _sftpDragLocked
                                    ? const BorderRadius.horizontal(
                                        left: Radius.circular(
                                          TermxRadius.sheet,
                                        ),
                                      )
                                    : BorderRadius.zero,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    boxShadow: _sftpDragLocked
                                        ? TermxPalette.of(context).sftpDragShadow
                                        : null,
                                  ),
                                  child: SftpPane(
                                    host: active.host,
                                    isConnected:
                                        active.status ==
                                        _TerminalState.connected,
                                    getLease: () => _findLiveConnection(
                                      active.host,
                                      preferred: active,
                                    )?.lease,
                                    onBackToTerminal: () =>
                                        _setPane(_WorkspacePane.term),
                                    onTailInTerminal: (remotePath) {
                                      _setPane(_WorkspacePane.term);
                                      active.pane.currentState?.sendShellLine(
                                        'tail -f ${quotePosixShellArgument(remotePath)}',
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ),
                        // ─── GLOBAL 28px EDGE SAFE-ZONE VISUAL GUIDE ───
                        TermxSafeZoneOverlay(
                          visible: settings.showSafeZones,
                          borderColor: _pane == _WorkspacePane.term
                              ? chrome.accent
                              : null,
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        );
      },
    );
  }

  /// 42px Slim Sculpted Topbar: `<` · `[● Host / session  ▬ · ·]` · `•••`
  Widget _buildSlimTopBar({
    required _TerminalTab active,
    required List<_TerminalTab> sameHostTabs,
    required TermxTerminalChrome chrome,
  }) {
    final dotTone = switch (active.status) {
      _TerminalState.connected => TermxDotTone.live,
      _TerminalState.preparing || _TerminalState.connecting => TermxDotTone.warn,
      _TerminalState.disconnected => TermxDotTone.danger,
    };

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _topbarSwipeDx = 0,
      onHorizontalDragUpdate: (d) => _topbarSwipeDx += d.delta.dx,
      onHorizontalDragEnd: (_) {
        if (_topbarSwipeDx.abs() > 30) {
          _cycleSession(_topbarSwipeDx < 0 ? 1 : -1);
        }
        _topbarSwipeDx = 0;
      },
      child: Container(
        height: TermxSizes.topBar,
        padding: const EdgeInsets.symmetric(horizontal: TermxSpacing.s2),
        color: chrome.bg,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Tooltip(
              message: '返回主机列表',
              child: InkWell(
                onTap: widget.onShowHosts,
                borderRadius: TermxRadius.brPill,
                child: SizedBox(
                  width: TermxSizes.topIconBtn,
                  height: TermxSizes.topIconBtn,
                  child: Icon(
                    Icons.chevron_left_rounded,
                    size: 24,
                    color: chrome.chromeMuted,
                  ),
                ),
              ),
            ),
            Flexible(
              child: Tooltip(
                message: '切换主机与会话',
                child: Material(
                  color: chrome.dock,
                  borderRadius: TermxRadius.brPill,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _openSwitcherSheet,
                    onLongPress: () => unawaited(_openSessionActionsSheet(active)),
                    child: Container(
                      height: TermxSizes.ctrl,
                      padding: const EdgeInsets.symmetric(
                        horizontal: TermxSpacing.s3,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: TermxRadius.brPill,
                        border: Border.all(color: chrome.line),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TermxLiveDot(tone: dotTone),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              active.host.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.1,
                                color: chrome.chrome,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              '/',
                              style: TextStyle(
                                fontSize: 11,
                                color: chrome.chrome.withValues(alpha: 0.32),
                              ),
                            ),
                          ),
                          Flexible(
                            child: Text(
                              active.sessionLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TermxTypography.mono(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: chrome.chromeMuted,
                              ),
                            ),
                          ),
                          if (sameHostTabs.length > 1) ...[
                            const SizedBox(width: 6),
                            _SessionMicroDots(
                              tabs: sameHostTabs,
                              active: active,
                              chrome: chrome,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Tooltip(
              message: '终端选项',
              child: InkWell(
                onTap: () => unawaited(_openWorkspaceMoreSheet(active)),
                borderRadius: TermxRadius.brPill,
                child: SizedBox(
                  width: TermxSizes.topIconBtn,
                  height: TermxSizes.topIconBtn,
                  child: Icon(
                    Icons.more_horiz_rounded,
                    size: 21,
                    color: chrome.chromeMuted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTerminalStage({
    required _TerminalTab active,
    required double stageWidth,
    required TermxTerminalChrome chrome,
  }) {
    final peekDir = _termSwipeDx < 0 ? 1 : -1;
    final peekTarget = _termSwipeLocked ? _neighborTab(peekDir) : null;
    final peekReady = _termSwipeDx.abs() >= 44;
    final translateX = !_termSwipeLocked
        ? 0.0
        : (peekTarget != null
              ? (_termSwipeDx * 0.52).clamp(-78.0, 78.0)
              : (_termSwipeDx * 0.22).clamp(-28.0, 28.0));

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _onTermPointerDown(e, stageWidth),
      onPointerMove: _onTermPointerMove,
      onPointerUp: _onTermPointerEnd,
      onPointerCancel: _onTermPointerEnd,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Transform.translate(
            offset: Offset(translateX, 0),
            child: IndexedStack(
              index: _tabs.indexOf(active),
              sizing: StackFit.expand,
              children: [
                for (final tab in _tabs)
                  ExcludeFocus(
                    key: ObjectKey(tab),
                    excluding: tab != active,
                    child: _TerminalPane(
                      key: tab.pane,
                      host: tab.host,
                      store: widget.store,
                      settingsController: widget.settingsController,
                      tmuxSession: tab.tmuxSession,
                      isVisible:
                          widget.isVisible &&
                          tab == active &&
                          _pane == _WorkspacePane.term,
                      dockMinimized: _dockMinimized,
                      onSetDockMinimized: (min) =>
                          setState(() => _dockMinimized = min),
                      onOpenMonitor: _openMonitorSheet,
                      onOpenSftp: () => _setPane(_WorkspacePane.sftp),
                      onEditHost: widget.onEditHost == null
                          ? null
                          : () {
                              widget.onShowHosts();
                              widget.onEditHost!(tab.host);
                            },
                      prompt: _prompt,
                      findLiveLease: (host) => _findLiveConnection(host)?.lease,
                      readSessionCredentials: _readSessionCredentials,
                      saveSessionCredentials: (host, credentials) =>
                          _hostCredentials[host.id] = (
                            host: host,
                            credentials: credentials,
                          ),
                      clearSessionCredentials: () =>
                          _hostCredentials.remove(tab.host.id),
                      onStatusChanged: (status) =>
                          _onPaneStatusChanged(tab, status),
                      onCloseTab: () => _close(tab),
                    ),
                  ),
              ],
            ),
          ),
          // ─── LIVE PEEKING SESSION BADGE DURING HORIZONTAL SWIPE ───
          if (_termSwipeLocked && peekTarget != null)
            Positioned(
              top: 0,
              bottom: 0,
              left: peekDir < 0 ? 14 : null,
              right: peekDir > 0 ? 14 : null,
              child: Center(
                child: _SessionPeekPill(
                  tab: peekTarget,
                  direction: peekDir,
                  ready: peekReady,
                  chrome: chrome,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SessionMicroDots extends StatelessWidget {
  const _SessionMicroDots({
    required this.tabs,
    required this.active,
    required this.chrome,
  });

  final List<_TerminalTab> tabs;
  final _TerminalTab active;
  final TermxTerminalChrome chrome;

  @override
  Widget build(BuildContext context) {
    if (tabs.length > 5) {
      final idx = tabs.indexOf(active).clamp(0, tabs.length - 1);
      return Text(
        '${idx + 1}/${tabs.length}',
        style: TermxTypography.mono(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: chrome.chromeMuted.withValues(alpha: 0.8),
          tabular: true,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < tabs.length; i++) ...[
          if (i > 0) const SizedBox(width: 3),
          AnimatedContainer(
            duration: TermxMotion.fast,
            curve: TermxMotion.spring,
            width: tabs[i] == active ? 10 : 4,
            height: 4,
            decoration: BoxDecoration(
              color: tabs[i] == active
                  ? chrome.accent
                  : chrome.chromeMuted.withValues(alpha: 0.36),
              borderRadius: TermxRadius.brPill,
            ),
          ),
        ],
      ],
    );
  }
}

class _SessionPeekPill extends StatelessWidget {
  const _SessionPeekPill({
    required this.tab,
    required this.direction,
    required this.ready,
    required this.chrome,
  });

  final _TerminalTab tab;
  final int direction;
  final bool ready;
  final TermxTerminalChrome chrome;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final fg = ready ? Colors.white : chrome.chrome;
    return AnimatedContainer(
      duration: TermxMotion.fast,
      curve: TermxMotion.spring,
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 13),
      decoration: BoxDecoration(
        color: ready ? null : chrome.pillBg,
        gradient: ready ? palette.accentGradient : null,
        borderRadius: TermxRadius.brPill,
        boxShadow: ready ? palette.accentShadow : chrome.pillShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (direction < 0) ...[
            Text(
              '←',
              style: TermxTypography.mono(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (tab.status == _TerminalState.connected) ...[
            Container(
              width: TermxSizes.liveDot,
              height: TermxSizes.liveDot,
              decoration: BoxDecoration(
                color: ready ? Colors.white : palette.live,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            tab.sessionLabel,
            style: TermxTypography.mono(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
          if (direction > 0) ...[
            const SizedBox(width: 6),
            Text(
              '→',
              style: TermxTypography.mono(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Cross-Host × Session Switcher Bottom Sheet (`.sheet-switcher`).
class _WorkspaceSwitcherSheet extends StatelessWidget {
  const _WorkspaceSwitcherSheet({
    required this.hosts,
    required this.tabs,
    required this.activeTab,
    required this.onSelectTab,
    required this.onCloseTab,
    required this.onConnectHost,
    required this.onNewSessionForHost,
    this.onAddHost,
  });

  final List<HostProfile> hosts;
  final List<_TerminalTab> tabs;
  final _TerminalTab activeTab;
  final void Function(_TerminalTab tab) onSelectTab;
  final void Function(_TerminalTab tab) onCloseTab;
  final void Function(HostProfile host) onConnectHost;
  final void Function(HostProfile host) onNewSessionForHost;
  final VoidCallback? onAddHost;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final allHosts = <HostProfile>[...hosts];
    for (final tab in tabs) {
      if (!allHosts.any((h) => h.id == tab.host.id)) {
        allHosts.insert(0, tab.host);
      }
    }

    return TermxSheetFrame(
      title: '切换主机与会话',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < allHosts.length; i++) ...[
            if (i > 0) const SizedBox(height: TermxSpacing.stackGap),
            _buildHostCard(palette, allHosts[i]),
          ],
          if (onAddHost != null) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            TermxSecondaryButton(
              label: '添加新主机',
              icon: Icons.add_rounded,
              onPressed: onAddHost,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHostCard(TermxPalette palette, HostProfile host) {
    final hostTabs = tabs.where((t) => t.host.id == host.id).toList();
    final isLive = hostTabs.any((t) => t.status == _TerminalState.connected);
    final isIdle = hostTabs.isEmpty;

    if (isIdle) {
      return Material(
        color: palette.cardIdle,
        borderRadius: TermxRadius.brXl,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onConnectHost(host),
          child: Container(
            padding: TermxSpacing.cardPadding,
            decoration: BoxDecoration(
              borderRadius: TermxRadius.brXl,
              border: palette.hairlineBorder,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        host.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TermxTypography.body(
                          palette.ink2,
                          weight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        host.address,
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
                const SizedBox(width: TermxSpacing.s2),
                Container(
                  height: TermxSizes.ctrl,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: palette.isDark ? palette.accentSoft : palette.card,
                    borderRadius: TermxRadius.brPill,
                    boxShadow: palette.isDark ? null : palette.cardShadow,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '连接',
                    style: TermxTypography.sub(
                      palette.accent,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: TermxSpacing.cardPadding,
      decoration: BoxDecoration(
        color: isLive ? palette.sheetGroup : palette.cardIdle,
        borderRadius: TermxRadius.brXl,
        border: isLive ? palette.cardBorder : palette.hairlineBorder,
        boxShadow: isLive ? palette.cardShadow : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (isLive) ...[
                const TermxLiveDot(),
                const SizedBox(width: 7),
              ],
              Expanded(
                child: Text(
                  host.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TermxTypography.body(
                    isLive ? palette.ink : palette.ink2,
                    weight: isLive ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              Text(
                host.endpoint,
                style: TermxTypography.mono(
                  fontSize: TermxTypography.metaSize,
                  color: palette.ink3,
                ),
              ),
            ],
          ),
          const SizedBox(height: TermxSpacing.s3),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final tab in hostTabs)
                _SwitcherSessionChip(
                  tab: tab,
                  isCurrent: identical(tab, activeTab),
                  onIdleCard: !isLive,
                  onTap: () => onSelectTab(tab),
                  onClose: () => onCloseTab(tab),
                ),
              Tooltip(
                message: '打开会话',
                child: Material(
                  color: palette.accentSoft,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onNewSessionForHost(host),
                    child: SizedBox(
                      width: TermxSizes.sessionChipHeight,
                      height: TermxSizes.sessionChipHeight,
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
        ],
      ),
    );
  }
}

class _SwitcherSessionChip extends StatelessWidget {
  const _SwitcherSessionChip({
    required this.tab,
    required this.isCurrent,
    required this.onIdleCard,
    required this.onTap,
    required this.onClose,
  });

  final _TerminalTab tab;
  final bool isCurrent;
  final bool onIdleCard;
  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final live = tab.status == _TerminalState.connected;
    final bg = isCurrent
        ? null
        : (!palette.isDark && onIdleCard ? palette.card : palette.chipBg);

    return Container(
      height: TermxSizes.sessionChipHeight,
      decoration: BoxDecoration(
        color: bg,
        gradient: isCurrent ? palette.accentGradient : null,
        borderRadius: TermxRadius.brPill,
        boxShadow: isCurrent
            ? palette.accentShadow
            : (!palette.isDark && onIdleCard ? palette.cardShadow : null),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: TermxRadius.brPill,
        clipBehavior: Clip.antiAlias,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.only(left: 11, right: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (live || isCurrent) ...[
                      Container(
                        width: TermxSizes.smallDot,
                        height: TermxSizes.smallDot,
                        decoration: BoxDecoration(
                          color: isCurrent ? Colors.white : palette.live,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      tab.sessionLabel,
                      style: TermxTypography.mono(
                        fontSize: 12,
                        fontWeight: (live || isCurrent)
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: isCurrent
                            ? Colors.white
                            : (live ? palette.ink : palette.ink2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Tooltip(
              message: '关闭标签',
              child: InkWell(
                onTap: onClose,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(2, 4, 8, 4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: isCurrent
                        ? Colors.white.withValues(alpha: 0.85)
                        : palette.ink3,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Session Actions Sheet (long-press topbar pill or workspace menu).
class _SessionActionsSheet extends StatefulWidget {
  const _SessionActionsSheet({
    required this.tab,
    required this.onRename,
    required this.onDetach,
    required this.onKill,
  });

  final _TerminalTab tab;
  final Future<void> Function(String newName) onRename;
  final VoidCallback onDetach;
  final Future<void> Function() onKill;

  @override
  State<_SessionActionsSheet> createState() => _SessionActionsSheetState();
}

class _SessionActionsSheetState extends State<_SessionActionsSheet> {
  late final _renameCtrl = TextEditingController(
    text: widget.tab.tmuxSession ?? '',
  );
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _renameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitRename() async {
    final name = _renameCtrl.text.trim();
    final err = name.isEmpty
        ? '请输入新的会话名称'
        : validateTmuxSessionName(name);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onRename(name);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '重命名失败，请确认 tmux 会话在线。';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final isTmux = widget.tab.tmuxSession != null;

    return TermxSheetFrame(
      title: widget.tab.sessionLabel,
      subtitle: widget.tab.host.address,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isTmux) ...[
            TermxSettingsGroup(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TermxSpacing.cardP,
                    vertical: TermxSpacing.s2,
                  ),
                  child: Row(
                    children: [
                      Text('重命名', style: TermxTypography.body(palette.ink)),
                      const SizedBox(width: TermxSpacing.s3),
                      Expanded(
                        child: TextField(
                          controller: _renameCtrl,
                          enabled: !_busy,
                          textAlign: TextAlign.right,
                          autocorrect: false,
                          style: TermxTypography.mono(
                            fontSize: TermxTypography.subSize,
                            color: palette.ink,
                          ),
                          decoration: const InputDecoration(
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            isDense: true,
                          ),
                          onSubmitted: (_) => unawaited(_submitRename()),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      TermxSpacing.cardP,
                      0,
                      TermxSpacing.cardP,
                      TermxSpacing.s3,
                    ),
                    child: Text(
                      _error!,
                      style: TermxTypography.sub(palette.danger),
                    ),
                  ),
                TermxSettingsRow(
                  label: _busy ? '保存中…' : '保存会话名称',
                  accentLabel: true,
                  onTap: _busy ? null : () => unawaited(_submitRename()),
                ),
              ],
            ),
            const SizedBox(height: TermxSpacing.stackGap),
          ],
          TermxSettingsGroup(
            children: [
              TermxSettingsRow(
                label: isTmux ? '分离并关闭标签（远端继续运行）' : '关闭标签',
                onTap: widget.onDetach,
              ),
            ],
          ),
          if (isTmux) ...[
            const SizedBox(height: TermxSpacing.stackGap),
            TermxDangerSoftButton(
              label: '结束远端 tmux 会话',
              onPressed: _busy ? null : () => unawaited(widget.onKill()),
            ),
          ],
        ],
      ),
    );
  }
}

enum _TerminalState { preparing, connecting, connected, disconnected }

typedef _Prompt = Future<T?> Function<T>(Future<T?> Function());

class _TerminalPane extends StatefulWidget {
  const _TerminalPane({
    super.key,
    required this.host,
    required this.store,
    required this.settingsController,
    required this.tmuxSession,
    required this.isVisible,
    required this.dockMinimized,
    required this.onSetDockMinimized,
    required this.onOpenMonitor,
    required this.onOpenSftp,
    required this.prompt,
    required this.findLiveLease,
    required this.readSessionCredentials,
    required this.saveSessionCredentials,
    required this.clearSessionCredentials,
    required this.onStatusChanged,
    required this.onCloseTab,
    this.onEditHost,
  });

  final HostProfile host;
  final HostStore store;
  final SettingsController settingsController;
  final String? tmuxSession;
  final bool isVisible;
  final bool dockMinimized;
  final ValueChanged<bool> onSetDockMinimized;
  final VoidCallback onOpenMonitor;
  final VoidCallback onOpenSftp;
  final VoidCallback? onEditHost;
  final _Prompt prompt;
  final SshClientLease? Function(HostProfile host) findLiveLease;
  final ConnectionCredentials? Function(HostProfile host)
  readSessionCredentials;
  final void Function(HostProfile host, ConnectionCredentials credentials)
  saveSessionCredentials;
  final VoidCallback clearSessionCredentials;
  final void Function(_TerminalState state) onStatusChanged;
  final VoidCallback onCloseTab;

  @override
  State<_TerminalPane> createState() => _TerminalPaneState();
}

class _TerminalPaneState extends State<_TerminalPane>
    with WidgetsBindingObserver {
  final _terminalViewKey = GlobalKey<TerminalViewState>();
  final _terminalController = TerminalController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();
  final _virtualKeyboard = VirtualKeyboardController();

  late Terminal _terminal = _createTerminal();
  SshConnection? _connection;
  _TerminalState _state = _TerminalState.preparing;
  SshConnectStage _stage = SshConnectStage.connectingSocket;
  String? _message;
  bool _hasSelection = false;
  bool _scrolledUp = false;
  bool _softKeyboardRequested = false;

  // Elapsed connecting clock
  int _connectingSeconds = 0;
  Timer? _connectingTimer;

  // Auto-reconnect & lifecycle state
  bool _appInBackground = false;
  bool _autoReconnectEligible = false;
  bool _verifyingAfterResume = false;
  bool _hasEverConnected = false;
  DateTime? _connectedAt;
  int _connectGeneration = 0;

  // Pinch-to-zoom state
  double? _scaleBaseFontSize;
  double? _zoomBadgeSize;
  Timer? _zoomBadgeTimer;

  SshConnection? get _connectedConnection =>
      _state == _TerminalState.connected ? _connection : null;

  /// Extracts up to the last 3 non-empty lines from xterm3 for Home's Living Jewel preview.
  List<String> extractPreviewLines({int maxLines = 3}) {
    final result = <String>[];
    final buf = _terminal.buffer;
    for (var i = buf.lines.length - 1; i >= 0 && result.length < maxLines; i--) {
      final line = buf.lines[i].getText().trimRight();
      if (line.trim().isNotEmpty) {
        result.add(line);
      }
    }
    return result.reversed.toList(growable: false);
  }

  void clearTerminal() {
    _terminal.buffer.clear();
    _terminal.setCursor(0, 0);
    _connection?.send('\x0c'); // Ctrl+L redraw prompt
  }

  void sendShellLine(String cmd) {
    _connection?.send('$cmd\r');
  }

  void closeSoftKeyboard() {
    _terminalViewKey.currentState?.closeKeyboard();
    _focusNode.unfocus();
    if (_softKeyboardRequested && mounted) {
      setState(() => _softKeyboardRequested = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _terminalController.addListener(_onSelectionChanged);
    _scrollController.addListener(_onScrollChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _connectGeneration == 0) unawaited(_connect());
    });
  }

  @override
  void didUpdateWidget(covariant _TerminalPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isVisible && widget.isVisible) {
      _recoverIfNeeded();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _appInBackground = true;
    } else if (state == AppLifecycleState.resumed) {
      _appInBackground = false;
      _recoverIfNeeded();
    }
  }

  void _startConnectingTimer() {
    _connectingTimer?.cancel();
    _connectingSeconds = 0;
    _connectingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _state == _TerminalState.connecting) {
        setState(() => _connectingSeconds++);
      }
    });
  }

  void _stopConnectingTimer() {
    _connectingTimer?.cancel();
    _connectingTimer = null;
  }

  void _recoverIfNeeded() {
    if (!mounted || !widget.isVisible || _appInBackground) return;
    if (_state == _TerminalState.connected) {
      unawaited(_verifyAndReconnectIfDead());
    } else if (_state == _TerminalState.disconnected && _autoReconnectEligible) {
      unawaited(_autoReconnect());
    }
  }

  Future<void> _verifyAndReconnectIfDead() async {
    if (_verifyingAfterResume) return;
    final connection = _connection;
    if (connection == null) return;
    _verifyingAfterResume = true;
    try {
      final alive = await connection.checkAlive();
      if (!alive &&
          mounted &&
          _connection == connection &&
          _state == _TerminalState.connected) {
        if (widget.isVisible && !_appInBackground) {
          unawaited(_autoReconnect());
        } else {
          _autoReconnectEligible = true;
          _finish('后台期间连接已中断，切回时将自动重连。');
        }
      }
    } finally {
      _verifyingAfterResume = false;
    }
  }

  Future<void> _autoReconnect() async {
    if (!mounted || _state == _TerminalState.connecting) return;
    _autoReconnectEligible = false;
    await _connect(
      forcePrompt: false,
      reuseLiveLease: true,
      allowPrompt: false,
      retryOnceOnNetworkError: true,
    );
  }

  void _onSelectionChanged() {
    final selected = _terminalController.selection != null;
    if (selected != _hasSelection && mounted) {
      setState(() => _hasSelection = selected);
    }
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final awayFromBottom = (pos.maxScrollExtent - pos.pixels) > 64;
    if (awayFromBottom != _scrolledUp && mounted) {
      setState(() => _scrolledUp = awayFromBottom);
    }
  }

  void _storeRemoteClipboard(String _, String text) {
    if (mounted &&
        widget.settingsController.settings.allowRemoteClipboard &&
        widget.isVisible &&
        _focusNode.hasPrimaryFocus &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        text.isNotEmpty &&
        text.length <= 1024 * 1024) {
      unawaited(Clipboard.setData(ClipboardData(text: text)));
    }
  }

  Terminal _createTerminal() => Terminal(
    maxLines: 5000,
    inputHandler: VirtualKeyboardInputHandler(_virtualKeyboard),
    onClipboardStore: _storeRemoteClipboard,
  )
    ..onOutput = (data) {
      final transformed = _virtualKeyboard.transformOutput(data);
      _connection?.send(transformed);
    }
    ..onReply = (data) {
      _connection?.send(data);
    }
    ..onResize = (columns, rows, width, height) {
      _connection?.resize(columns, rows, width, height);
    };

  void _setStateAndNotify(_TerminalState next, {String? message}) {
    if (next != _TerminalState.connecting) {
      _stopConnectingTimer();
    }
    setState(() {
      _state = next;
      if (message != null || next != _TerminalState.disconnected) {
        _message = message;
      }
    });
    widget.onStatusChanged(next);
  }

  void reconnect() {
    _autoReconnectEligible = false;
    _connectGeneration++;
    _closeConnection();
    unawaited(_connect(forcePrompt: false, reuseLiveLease: false));
  }

  void reconnectWithPrompt() {
    _autoReconnectEligible = false;
    widget.clearSessionCredentials();
    _connectGeneration++;
    _closeConnection();
    unawaited(_connect(forcePrompt: true, reuseLiveLease: false));
  }

  void disconnect() {
    _autoReconnectEligible = false;
    _connectGeneration++;
    _finish('连接已断开。');
  }

  void invalidateConnection() {
    _autoReconnectEligible = false;
    _connectGeneration++;
    _closeConnection();
    _stopConnectingTimer();
    setState(() {
      _state = _TerminalState.disconnected;
      _message = '连接配置已变更，请重新连接。';
    });
  }

  Future<void> _copySelection() async {
    final selection = _terminalController.selection;
    if (selection == null) return;
    final text = _terminal.buffer.getText(selection);
    if (text.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: text));
    }
    _terminalController.clearSelection();
    if (mounted) {
      showTermxToast(context, '已复制选中内容');
    }
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
  }

  void _toggleSoftKeyboard() {
    final viewState = _terminalViewKey.currentState;
    if (viewState == null) return;
    if (viewState.hasInputConnection || _softKeyboardRequested) {
      viewState.closeKeyboard();
      _focusNode.unfocus();
      setState(() => _softKeyboardRequested = false);
    } else {
      widget.onSetDockMinimized(false);
      viewState.requestKeyboard();
      setState(() => _softKeyboardRequested = true);
    }
  }

  Future<String?> _safeReadPrivateKey(HostProfile host) async {
    try {
      return await widget.store.readPrivateKey(host);
    } on NoSuchMethodError {
      return null;
    }
  }

  Future<String?> _safeReadPassword(HostProfile host) async {
    try {
      return await widget.store.readPassword(host);
    } catch (_) {
      return null;
    }
  }

  Future<ConnectionCredentials?> _tryAutoCredentials(
    HostProfile host, {
    required String? savedKey,
    required String? savedPassword,
  }) async {
    if (host.authMethod == AuthMethod.password) {
      if (savedPassword != null && savedPassword.isNotEmpty) {
        return ConnectionCredentials.password(savedPassword);
      }
      return null;
    }
    if (savedKey != null && savedKey.trim().isNotEmpty) {
      final pem = savedKey.trim().replaceAll('\r\n', '\n');
      try {
        if (!SSHKeyPair.isEncryptedPem(pem)) {
          final keys = await decodePrivateKeyPem(pem);
          if (keys.isNotEmpty) {
            return ConnectionCredentials.key(keys, null);
          }
        }
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  bool _isRetryableConnectionError(Object error) =>
      error is SocketException ||
      error is SSHSocketError ||
      error is TimeoutException;

  bool _wasStableConnection() {
    final connectedAt = _connectedAt;
    return connectedAt != null &&
        DateTime.now().difference(connectedAt) >= const Duration(seconds: 3);
  }

  Future<void> _connect({
    bool forcePrompt = false,
    bool reuseLiveLease = true,
    bool allowPrompt = true,
    bool retryOnceOnNetworkError = false,
    String? initialError,
  }) async {
    final generation = ++_connectGeneration;
    _closeConnection();
    _virtualKeyboard.resetAll();
    _setStateAndNotify(_TerminalState.preparing);

    final host = widget.host;
    final store = widget.store;

    if (!forcePrompt && reuseLiveLease) {
      final liveLease = widget.findLiveLease(host);
      if (liveLease != null && liveLease.isAlive) {
        final ok = await _openWithLease(liveLease, host.sshTarget, generation);
        if (ok || !mounted || generation != _connectGeneration) return;
      }
    }

    String? savedKey;
    String? savedPassword;
    try {
      if (host.authMethod == AuthMethod.privateKey) {
        savedKey = await _safeReadPrivateKey(host);
      } else {
        savedPassword = await _safeReadPassword(host);
      }
    } catch (_) {
      if (mounted && generation == _connectGeneration) {
        _autoReconnectEligible = false;
        _finish('无法读取设备上的凭据。');
      }
      return;
    }
    if (!mounted || generation != _connectGeneration) return;

    var usedAutoCredentials = false;
    ConnectionCredentials? credentials;
    if (!forcePrompt && initialError == null) {
      credentials =
          await _tryAutoCredentials(
            host,
            savedKey: savedKey,
            savedPassword: savedPassword,
          ) ??
          widget.readSessionCredentials(host);
      usedAutoCredentials = credentials != null;
    }
    if (!mounted || generation != _connectGeneration) return;

    if (credentials == null && !allowPrompt) {
      _autoReconnectEligible = false;
      _finish('后台期间连接已中断，点击重新连接。');
      return;
    }

    credentials ??= await widget.prompt(() async {
      if (!mounted || generation != _connectGeneration) return null;
      return showCredentialsSheet(
        context,
        host: host,
        savedPrivateKey: savedKey,
        savedPassword: savedPassword,
        initialError: initialError,
        allowRemember: !host.isTemporary,
      );
    });
    if (!mounted || generation != _connectGeneration) return;
    if (credentials == null) {
      _autoReconnectEligible = false;
      _finish('连接已取消。');
      return;
    }

    final connection = SshConnection();
    final columns = _terminal.viewWidth;
    final rows = _terminal.viewHeight;
    _startConnectingTimer();
    setState(() {
      _connection = connection;
      _stage = SshConnectStage.connectingSocket;
      _state = _TerminalState.connecting;
      _message = null;
    });
    widget.onStatusChanged(_TerminalState.connecting);

    String? verificationError;
    try {
      await connection.open(
        host: host,
        password: credentials.password,
        keys: credentials.keys,
        tmuxSession: widget.tmuxSession,
        enableTmuxMouse: true,
        pty: SSHPtyConfig(type: 'xterm-256color', width: columns, height: rows),
        onStage: (stage) {
          if (mounted && _connection == connection) {
            setState(() => _stage = stage);
          }
        },
        verifyHost: (type, fingerprint) async {
          if (!mounted || _connection != connection) return false;
          try {
            final knownFingerprint = await store.readFingerprint(host);
            if (!mounted || _connection != connection) return false;
            if (knownFingerprint != null) {
              if (knownFingerprint == fingerprint) return true;
              verificationError = '服务器指纹已变化，连接已阻止。请先核对服务器密钥。';
              return false;
            }
          } catch (_) {
            verificationError = '无法读取或保存服务器指纹，连接已取消。';
            return false;
          }
          if (!allowPrompt) {
            verificationError = '需要验证服务器指纹，请手动重新连接。';
            return false;
          }
          return await widget.prompt(() async {
                if (!mounted || _connection != connection) return false;
                try {
                  final rechecked = await store.readFingerprint(host);
                  if (!mounted || _connection != connection) return false;
                  if (rechecked != null) {
                    if (rechecked == fingerprint) return true;
                    verificationError = '服务器指纹已变化，连接已阻止。请先核对服务器密钥。';
                    return false;
                  }
                  final accepted = await _confirmFingerprint(type, fingerprint);
                  if (!mounted || _connection != connection) return false;
                  if (!accepted) {
                    verificationError = '未信任服务器指纹，连接已取消。';
                    return false;
                  }
                  await store.trustFingerprint(host, fingerprint);
                } catch (_) {
                  verificationError = '无法读取或保存服务器指纹，连接已取消。';
                  return false;
                }
                return mounted && _connection == connection;
              }) ??
              false;
        },
      );
      if (!mounted ||
          generation != _connectGeneration ||
          _connection != connection) {
        return;
      }

      widget.saveSessionCredentials(host, credentials);
      if (!host.isTemporary && credentials.pemToRemember != null) {
        unawaited(_rememberKey(host, credentials.pemToRemember!));
      }
      if (!host.isTemporary &&
          credentials.rememberPassword &&
          credentials.password != null) {
        unawaited(_rememberPassword(host, credentials.password!));
      }
      await _attachConnectedLoop(connection, generation);
    } catch (error) {
      if (!mounted ||
          generation != _connectGeneration ||
          _connection != connection) {
        return;
      }
      if (usedAutoCredentials && error is SSHAuthError) {
        widget.clearSessionCredentials();
        _autoReconnectEligible = false;
        _closeConnection();
        if (allowPrompt) {
          await _connect(
            forcePrompt: true,
            initialError: '已保存的凭据登录失败，请重新核对后连接。',
          );
        } else {
          _finish(_connectionError(error));
        }
        return;
      }
      if (retryOnceOnNetworkError &&
          verificationError == null &&
          _isRetryableConnectionError(error)) {
        _closeConnection();
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        if (!mounted || generation != _connectGeneration) return;
        if (_appInBackground || !widget.isVisible) {
          _autoReconnectEligible = true;
          _finish('后台期间连接已中断，切回时将自动重连。');
          return;
        }
        await _connect(
          forcePrompt: false,
          reuseLiveLease: true,
          allowPrompt: false,
          retryOnceOnNetworkError: false,
        );
        return;
      }
      _autoReconnectEligible =
          !allowPrompt &&
          verificationError == null &&
          _isRetryableConnectionError(error);
      _finish(verificationError ?? _connectionError(error));
    }
  }

  Future<bool> _openWithLease(
    SshClientLease lease,
    SshTarget target,
    int generation,
  ) async {
    final connection = SshConnection();
    final columns = _terminal.viewWidth;
    final rows = _terminal.viewHeight;
    _startConnectingTimer();
    setState(() {
      _connection = connection;
      _stage = SshConnectStage.openingSession;
      _state = _TerminalState.connecting;
      _message = null;
    });
    widget.onStatusChanged(_TerminalState.connecting);

    try {
      await connection.openOnLease(
        lease: lease,
        target: target,
        pty: SSHPtyConfig(type: 'xterm-256color', width: columns, height: rows),
        tmuxSession: widget.tmuxSession,
        enableTmuxMouse: true,
        onStage: (stage) {
          if (mounted && _connection == connection) {
            setState(() => _stage = stage);
          }
        },
      );
    } catch (_) {
      if (_connection == connection) {
        _closeConnection();
      }
      return false;
    }
    if (!mounted ||
        generation != _connectGeneration ||
        _connection != connection) {
      return true;
    }
    await _attachConnectedLoop(connection, generation);
    return true;
  }

  Future<void> _attachConnectedLoop(
    SshConnection connection,
    int generation,
  ) async {
    final columns = _terminal.viewWidth;
    final rows = _terminal.viewHeight;
    if (_hasEverConnected) {
      _terminalController.clearSelection();
      final nextTerminal = _createTerminal()..resize(columns, rows);
      setState(() {
        _terminal = nextTerminal;
        _scrolledUp = false;
      });
    } else {
      _hasEverConnected = true;
    }
    connection.resize(columns, rows, 0, 0);
    _connectedAt = DateTime.now();
    _autoReconnectEligible = true;
    _setStateAndNotify(_TerminalState.connected);

    try {
      await connection.readOutput((text) {
        if (_connection == connection) _terminal.write(text);
      });
      if (!mounted ||
          generation != _connectGeneration ||
          _connection != connection) {
        return;
      }
      final exitCode = connection.exitCode;
      final exitSignal = connection.exitSignal;
      final unexpectedDrop = exitCode == null && exitSignal == null;
      if (unexpectedDrop) {
        if (!_appInBackground && widget.isVisible && _wasStableConnection()) {
          unawaited(_autoReconnect());
          return;
        }
        if (_appInBackground || !widget.isVisible) {
          _autoReconnectEligible = true;
          _finish('后台期间连接已中断，切回时将自动重连。');
        } else {
          _autoReconnectEligible = false;
          _finish('SSH 连接已意外中断，请重试。');
        }
        return;
      }
      _autoReconnectEligible = false;
      if (exitSignal != null) {
        _finish('会话已终止（SIG${exitSignal.signalName}）。');
        return;
      }
      _finish(switch ((widget.tmuxSession, exitCode)) {
        (null, _) => 'SSH 会话已结束。',
        (_, 127) => '服务器找不到 tmux，请安装后重试。',
        (_, final code?) when code != 0 => 'tmux 已退出（状态 $code）。',
        _ => '已断开，可重新连接以恢复 tmux 会话。',
      });
    } catch (error) {
      if (!mounted ||
          generation != _connectGeneration ||
          _connection != connection) {
        return;
      }
      if (!_appInBackground && widget.isVisible && _wasStableConnection()) {
        unawaited(_autoReconnect());
        return;
      }
      _autoReconnectEligible = true;
      _finish(_connectionError(error));
    }
  }

  Future<bool> _confirmFingerprint(String type, String fingerprint) async {
    final palette = TermxPalette.of(context);
    final confirmed = await showTermxSheet<bool>(
      context,
      builder: (context) => TermxSheetFrame(
        title: '验证服务器指纹',
        subtitle: widget.host.endpoint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '首次连接该主机，请通过服务器控制台或管理员核对以下密钥指纹后再信任：',
              style: TermxTypography.sub(
                palette.ink2,
                height: TermxTypography.lhProse,
              ),
            ),
            const SizedBox(height: TermxSpacing.stackGap),
            Container(
              padding: TermxSpacing.cardPadding,
              decoration: BoxDecoration(
                color: palette.sheetInput,
                borderRadius: TermxRadius.brLg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        type,
                        style: TermxTypography.meta(
                          palette.accent,
                          weight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: () {
                          Clipboard.setData(
                            ClipboardData(text: '$type $fingerprint'),
                          );
                          showTermxToast(context, '已复制指纹');
                        },
                        child: Icon(
                          Icons.copy_rounded,
                          size: TermxSizes.iconMd,
                          color: palette.ink3,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: TermxSpacing.s1),
                  SelectableText(
                    fingerprint,
                    style: TermxTypography.mono(
                      fontSize: 12,
                      height: TermxTypography.lhProse,
                      color: palette.ink,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: TermxSpacing.s4),
            Row(
              children: [
                Expanded(
                  child: TermxSecondaryButton(
                    label: '取消',
                    onPressed: () => Navigator.pop(context, false),
                  ),
                ),
                const SizedBox(width: TermxSpacing.itemGap),
                Expanded(
                  flex: 2,
                  child: TermxPrimaryButton(
                    label: '信任并连接',
                    onPressed: () => Navigator.pop(context, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return confirmed == true;
  }

  Future<void> _rememberKey(HostProfile host, String pem) async {
    try {
      await widget.store.rememberPrivateKey(host, pem);
    } catch (_) {
      if (mounted) showTermxToast(context, '已连接，但无法在此设备保存私钥。');
    }
  }

  Future<void> _rememberPassword(HostProfile host, String password) async {
    try {
      await widget.store.rememberPassword(host, password);
    } catch (_) {
      if (mounted) showTermxToast(context, '已连接，但无法在此设备保存密码。');
    }
  }

  String _connectionError(Object error) => switch (error) {
    SSHAuthError() => '登录失败，请检查用户名、密码或服务器上的公钥。',
    SSHHostkeyError() => '无法验证服务器指纹。',
    TimeoutException() => '连接超时，请检查网络和服务器。',
    SocketException() || SSHSocketError() => '无法连接服务器，请检查地址、端口和网络。',
    _ => 'SSH 连接已中断，请重试。',
  };

  void _finish(String message) {
    _closeConnection();
    _setStateAndNotify(_TerminalState.disconnected, message: message);
  }

  void _closeConnection() {
    final connection = _connection;
    _connection = null;
    if (connection != null) {
      unawaited(connection.close().catchError((Object _) {}));
    }
  }

  void _handleScaleStart(ScaleStartDetails details) {
    if (details.pointerCount >= 2) {
      _scaleBaseFontSize = widget.settingsController.settings.fontSize;
    } else {
      _scaleBaseFontSize = null;
    }
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    final base = _scaleBaseFontSize;
    if (base == null || details.pointerCount < 2) return;
    final next = (base * details.scale).clamp(
      AppSettings.minFontSize,
      AppSettings.maxFontSize,
    );
    final snapped = (next * 2).round() / 2;
    if (snapped != widget.settingsController.settings.fontSize) {
      widget.settingsController.setFontSize(snapped);
      _showZoomBadge(snapped);
    }
  }

  void _handleScaleEnd(ScaleEndDetails details) {
    _scaleBaseFontSize = null;
  }

  void _showZoomBadge(double size) {
    _zoomBadgeTimer?.cancel();
    setState(() => _zoomBadgeSize = size);
    _zoomBadgeTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _zoomBadgeSize = null);
    });
  }

  @override
  void dispose() {
    _connectGeneration++;
    WidgetsBinding.instance.removeObserver(this);
    _connectingTimer?.cancel();
    _zoomBadgeTimer?.cancel();
    _terminalController.removeListener(_onSelectionChanged);
    _scrollController.removeListener(_onScrollChanged);
    _terminalController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    _virtualKeyboard.dispose();
    _closeConnection();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.settingsController,
      builder: (context, _) {
        final settings = widget.settingsController.settings;
        final palette = TermxPalette.of(context);
        final appBrightness = Theme.of(context).brightness;
        final termTheme = settings.terminalPalette.resolve(
          appBrightness,
          settings.colorway,
        );
        final chrome = settings.terminalPalette.resolveChrome(
          appBrightness,
          settings.colorway,
        );
        final connected = _state == _TerminalState.connected;
        final kbUp = MediaQuery.viewInsetsOf(context).bottom > 40;
        final showFloatingBrowseDock =
            connected && !kbUp && !widget.dockMinimized;
        final showRestoreCapsule = connected && !kbUp && widget.dockMinimized;

        return Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onScaleStart: _handleScaleStart,
                    onScaleUpdate: _handleScaleUpdate,
                    onScaleEnd: _handleScaleEnd,
                    child: TerminalView(
                      _terminal,
                      key: _terminalViewKey,
                      controller: _terminalController,
                      scrollController: _scrollController,
                      focusNode: _focusNode,
                      theme: termTheme,
                      textStyle: TerminalStyle(
                        fontSize: settings.fontSize,
                        height: 1.24,
                        fontFamily: 'monospace',
                        fontFamilyFallback: termxMonoFallback,
                      ),
                      cursorType: TerminalCursorType.block,
                      keyboardType: TextInputType.visiblePassword,
                      keyboardAppearance: chrome.brightness,
                      padding: EdgeInsets.fromLTRB(
                        TermxSpacing.s3,
                        TermxSpacing.s2,
                        TermxSpacing.s3,
                        showFloatingBrowseDock
                            ? 76
                            : (showRestoreCapsule ? 56 : TermxSpacing.s3),
                      ),
                      readOnly: !connected,
                      deleteDetection: true,
                      simulateScroll: true,
                    ),
                  ),
                  if (_state == _TerminalState.connecting)
                    Positioned.fill(
                      child: _ConnectingStateOverlay(
                        host: widget.host,
                        tmuxSession: widget.tmuxSession,
                        stageLabel: _stage.label,
                        elapsedSeconds: _connectingSeconds,
                        chrome: chrome,
                        onCancel: () {
                          _autoReconnectEligible = false;
                          _connectGeneration++;
                          _finish('连接已取消。');
                        },
                      ),
                    ),
                  if (_state == _TerminalState.disconnected)
                    Positioned(
                      left: TermxSpacing.s3,
                      right: TermxSpacing.s3,
                      bottom: TermxSpacing.s4,
                      child: _DisconnectedBanner(
                        message: _message ?? '连接已断开',
                        onReconnect: reconnect,
                        onReconnectWithPrompt: reconnectWithPrompt,
                        onClose: widget.onCloseTab,
                      ),
                    ),
                  if (_hasSelection)
                    Positioned(
                      right: TermxSpacing.s3,
                      bottom: showFloatingBrowseDock ? 68 : TermxSpacing.s4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: chrome.pillBg,
                          borderRadius: TermxRadius.brPill,
                          border: Border.all(color: chrome.pillRing),
                          boxShadow: chrome.pillShadow,
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton.icon(
                                onPressed: _copySelection,
                                icon: Icon(
                                  Icons.copy_rounded,
                                  size: TermxSizes.iconMd,
                                  color: chrome.accent,
                                ),
                                label: Text(
                                  '复制',
                                  style: TermxTypography.sub(
                                    chrome.chrome,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: '取消选择',
                                visualDensity: VisualDensity.compact,
                                onPressed: _terminalController.clearSelection,
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: TermxSizes.iconStd,
                                  color: chrome.chromeMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (_scrolledUp && !_hasSelection && connected)
                    Positioned(
                      right: TermxSpacing.s3,
                      bottom: showFloatingBrowseDock ? 68 : 62,
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: TermxRadius.brPill,
                        clipBehavior: Clip.antiAlias,
                        child: Ink(
                          decoration: BoxDecoration(
                            gradient: palette.accentGradient,
                            borderRadius: TermxRadius.brPill,
                            boxShadow: palette.accentShadow,
                          ),
                          child: InkWell(
                            onTap: _scrollToBottom,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: TermxSpacing.s3,
                                vertical: 7,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.arrow_downward_rounded,
                                    size: TermxSizes.iconSm,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: TermxSpacing.s1),
                                  Text(
                                    '回到底部',
                                    style: TermxTypography.meta(
                                      Colors.white,
                                      weight: FontWeight.w600,
                                    ).copyWith(fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_zoomBadgeSize != null)
                    Positioned(
                      top: TermxSpacing.s3,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            gradient: palette.accentGradient,
                            borderRadius: TermxRadius.brPill,
                            boxShadow: palette.accentShadow,
                          ),
                          child: Text(
                            '字号 ${_zoomBadgeSize!.toStringAsFixed(1)} pt',
                            style: TermxTypography.mono(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              tabular: true,
                            ),
                          ),
                        ),
                      ),
                    ),
                  // ─── FLOATING BROWSE DOCK (40px glass pill) ───
                  if (showFloatingBrowseDock)
                    Positioned(
                      left: TermxSpacing.s3,
                      right: TermxSpacing.s3,
                      bottom: TermxSpacing.s4,
                      child: ExtraKeysBar(
                        controller: _virtualKeyboard,
                        enabled: connected,
                        hapticsEnabled: settings.hapticFeedback,
                        terminalBrightness: chrome.brightness,
                        chrome: chrome,
                        keyboardUp: false,
                        showExtraKeys: settings.showExtraKeys,
                        onOpenMonitor: widget.onOpenMonitor,
                        onOpenSftp: widget.onOpenSftp,
                        onMinimizeDock: () {
                          widget.onSetDockMinimized(true);
                          showTermxToast(context, '已收起底栏，轻点右下角可恢复');
                        },
                        onSendKey: (key) {
                          _terminalViewKey.currentState?.commitComposing();
                          _terminal.keyInput(key);
                          _scrollToBottom();
                        },
                        onSendText: (text) {
                          _terminalViewKey.currentState?.commitComposing();
                          _terminal.textInput(text);
                          _scrollToBottom();
                        },
                        onToggleKeyboard: _toggleSoftKeyboard,
                      ),
                    ),
                  // ─── PURE READING MODE RESTORE CAPSULE ───
                  if (showRestoreCapsule)
                    Positioned(
                      right: 14,
                      bottom: TermxSpacing.s5,
                      child: GestureDetector(
                        onVerticalDragEnd: (d) {
                          if ((d.primaryVelocity ?? 0) < -140) {
                            widget.onSetDockMinimized(false);
                          }
                        },
                        child: Material(
                          color: chrome.pillBg,
                          borderRadius: TermxRadius.brPill,
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => widget.onSetDockMinimized(false),
                            child: Container(
                              height: TermxSizes.dockRestoreHeight,
                              padding: const EdgeInsets.symmetric(
                                horizontal: TermxSpacing.s3,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: TermxRadius.brPill,
                                border: Border.all(color: chrome.pillRing),
                                boxShadow: chrome.pillShadow,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.keyboard_arrow_up_rounded,
                                    size: TermxSizes.iconMd,
                                    color: chrome.chrome,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '控制栏',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: chrome.chrome,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // ─── KEYBOARD-UP FLUSH 18-KEY TYPING BAR ───
            if (kbUp && settings.showExtraKeys)
              ExtraKeysBar(
                controller: _virtualKeyboard,
                enabled: connected,
                hapticsEnabled: settings.hapticFeedback,
                terminalBrightness: chrome.brightness,
                chrome: chrome,
                keyboardUp: true,
                showExtraKeys: settings.showExtraKeys,
                onSendKey: (key) {
                  _terminalViewKey.currentState?.commitComposing();
                  _terminal.keyInput(key);
                  _scrollToBottom();
                },
                onSendText: (text) {
                  _terminalViewKey.currentState?.commitComposing();
                  _terminal.textInput(text);
                  _scrollToBottom();
                },
                onToggleKeyboard: _toggleSoftKeyboard,
              ),
          ],
        );
      },
    );
  }
}

class _ConnectingStateOverlay extends StatelessWidget {
  const _ConnectingStateOverlay({
    required this.host,
    required this.tmuxSession,
    required this.stageLabel,
    required this.elapsedSeconds,
    required this.chrome,
    required this.onCancel,
  });

  final HostProfile host;
  final String? tmuxSession;
  final String stageLabel;
  final int elapsedSeconds;
  final TermxTerminalChrome chrome;
  final VoidCallback onCancel;

  String get _elapsedText {
    final mm = (elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final ss = (elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: chrome.bg.withValues(alpha: 0.92),
      padding: const EdgeInsets.all(TermxSpacing.s6),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 40,
              height: 40,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: chrome.chrome,
                backgroundColor: chrome.line,
              ),
            ),
            const SizedBox(height: TermxSpacing.s4),
            Text(stageLabel, style: TermxTypography.title(chrome.chrome)),
            const SizedBox(height: TermxSpacing.s2),
            Text(
              tmuxSession == null
                  ? host.address
                  : '${host.address} · $tmuxSession',
              textAlign: TextAlign.center,
              style: TermxTypography.mono(
                fontSize: TermxTypography.subSize,
                color: chrome.chromeMuted,
              ),
            ),
            const SizedBox(height: TermxSpacing.s2),
            Text(
              _elapsedText,
              style: TermxTypography.mono(
                fontSize: TermxTypography.subSize,
                color: chrome.chromeMuted,
                tabular: true,
              ),
            ),
            const SizedBox(height: TermxSpacing.s3),
            TextButton(
              onPressed: onCancel,
              child: Text(
                '取消',
                style: TermxTypography.sub(
                  chrome.chromeMuted,
                  weight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DisconnectedBanner extends StatelessWidget {
  const _DisconnectedBanner({
    required this.message,
    required this.onReconnect,
    required this.onReconnectWithPrompt,
    required this.onClose,
  });

  final String message;
  final VoidCallback onReconnect;
  final VoidCallback onReconnectWithPrompt;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    return Container(
      padding: TermxSpacing.cardPadding,
      decoration: BoxDecoration(
        color: palette.sheetGroup,
        borderRadius: TermxRadius.brXl,
        border: palette.cardBorder,
        boxShadow: palette.floatShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: TermxSizes.ctrl,
                height: TermxSizes.ctrl,
                decoration: BoxDecoration(
                  color: palette.dangerSoft,
                  borderRadius: TermxRadius.brXs,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.link_off_rounded,
                  size: TermxSizes.iconMd,
                  color: palette.danger,
                ),
              ),
              const SizedBox(width: TermxSpacing.s3),
              Expanded(
                child: Text(
                  message,
                  style: TermxTypography.sub(
                    palette.ink,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: TermxSpacing.s3),
          Row(
            children: [
              TextButton(
                onPressed: onClose,
                child: Text('关闭', style: TermxTypography.sub(palette.ink2)),
              ),
              TextButton(
                onPressed: onReconnectWithPrompt,
                child: const Text('更换凭据'),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: onReconnect,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, TermxSizes.row),
                  padding: const EdgeInsets.symmetric(
                    horizontal: TermxSpacing.s4,
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: TermxSizes.iconMd),
                label: const Text('重新连接'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
