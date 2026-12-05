import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm3/xterm.dart';

import 'connection_credentials.dart';
import 'host_store.dart';
import 'settings_sheet.dart';
import 'settings_store.dart';
import 'ssh_connection.dart';
import 'terminal/extra_keys_bar.dart';
import 'terminal/virtual_keyboard.dart';
import 'theme/termx_theme.dart';
import 'tmux_session_dialog.dart';
import 'ui/common_widgets.dart';

enum _TerminalMenuAction {
  settings,
  reconnect,
  disconnect,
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
  });

  final HostStore store;
  final List<HostProfile> hosts;
  final SettingsController settingsController;
  final VoidCallback onShowHosts;
  final bool isVisible;
  final VoidCallback? onTabsChanged;
  final void Function(HostProfile host)? onHostConnected;

  @override
  State<TerminalWorkspace> createState() => TerminalWorkspaceState();
}

class _TerminalTab {
  _TerminalTab(this.host, this.tmuxSession);

  HostProfile host;
  final String? tmuxSession;
  final pane = GlobalKey<_TerminalPaneState>();
  final chip = GlobalKey();
  _TerminalState status = _TerminalState.preparing;
}

class TerminalWorkspaceState extends State<TerminalWorkspace> {
  final _tabs = <_TerminalTab>[];
  final _hostCredentials =
      <String, ({HostProfile host, ConnectionCredentials credentials})>{};
  _TerminalTab? _active;
  Future<void> _pendingPrompt = Future.value();

  bool get hasTabs => _tabs.isNotEmpty;
  int get tabCount => _tabs.length;
  String? get activeHostName => _active?.host.name;
  String? get activeSessionLabel => _active == null
      ? null
      : _active!.tmuxSession != null
      ? 'tmux · ${_active!.tmuxSession}'
      : 'SSH';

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
    _hostCredentials.clear();
    super.dispose();
  }

  void _notifyTabsChanged() => widget.onTabsChanged?.call();

  void openHost(HostProfile host) => _open(
    host,
    host.useTmuxByDefault ? host.effectiveTmuxSession : null,
    reuseSshTab: true,
  );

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
        useTmux: host.useTmuxByDefault,
        localNames: localNames,
        baseSessionName: host.effectiveTmuxSession,
        loadSessions: connection?.listTmuxSessions,
        onKillSession: connection?.killTmuxSession,
      );
    });
    if (!mounted) return;
    if (selection != null && _isCurrentHost(host)) {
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = tab.chip.currentContext;
      if (context != null && identical(_active, tab)) {
        unawaited(Scrollable.ensureVisible(context, alignment: 0.5));
      }
    });
  }

  void _close(_TerminalTab tab) {
    final index = _tabs.indexOf(tab);
    if (index == -1) return;
    _tabs.removeAt(index);
    if (!_tabs.any((other) => other.host.id == tab.host.id)) {
      _hostCredentials.remove(tab.host.id);
    }
    if (_tabs.isEmpty) {
      setState(() => _active = null);
      _notifyTabsChanged();
      widget.onShowHosts();
    } else {
      _select(
        _active == tab ? _tabs[index.clamp(0, _tabs.length - 1)] : _active!,
      );
      _notifyTabsChanged();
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

  Future<void> _addSession(_TerminalTab current) async {
    final host =
        widget.hosts
            .where((host) => _sameHost(host, current.host))
            .firstOrNull ??
        current.host;
    final sameHost = _tabs.where((tab) => _sameHost(tab.host, current.host));
    final localNames = sameHost.map((tab) => tab.tmuxSession).nonNulls.toSet();
    final connection = _findLiveConnection(host, preferred: current);
    final selection = await _prompt(() {
      if (!mounted || !_isCurrentHost(host)) {
        return Future<TmuxSessionSelection?>.value();
      }
      return showTmuxSessionSheet(
        context,
        useTmux: host.useTmuxByDefault,
        localNames: localNames,
        baseSessionName: host.effectiveTmuxSession,
        loadSessions: connection?.listTmuxSessions,
        onKillSession: connection?.killTmuxSession,
      );
    });
    if (mounted && selection != null && _isCurrentHost(host)) {
      _open(host, selection.name);
    }
  }

  void _handleMenuAction(_TerminalTab active, _TerminalMenuAction action) {
    final pane = active.pane.currentState;
    switch (action) {
      case _TerminalMenuAction.settings:
        showSettingsSheet(context, controller: widget.settingsController);
      case _TerminalMenuAction.reconnect:
        pane?.reconnect();
      case _TerminalMenuAction.disconnect:
        pane?.disconnect();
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
        final palette = TermxPalette.of(context);
        final appBrightness = Theme.of(context).brightness;
        final termTheme = settings.terminalPalette.resolve(appBrightness);
        final termBrightness = settings.terminalPalette.resolvedBrightness(
          appBrightness,
        );
        final isTermDark = termBrightness == Brightness.dark;
        final barPalette = isTermDark ? TermxPalette.dark : TermxPalette.light;
        final activeState = active.status;

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: isTermDark
                ? Brightness.light
                : Brightness.dark,
            statusBarBrightness: isTermDark
                ? Brightness.dark
                : Brightness.light,
            systemNavigationBarColor: settings.showExtraKeys
                ? (isTermDark
                      ? const Color(0xFF1F1D26)
                      : const Color(0xFFECE9F4))
                : termTheme.background,
            systemNavigationBarIconBrightness: isTermDark
                ? Brightness.light
                : Brightness.dark,
          ),
          child: Scaffold(
            backgroundColor: termTheme.background,
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 48,
                    color: termTheme.background,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: '返回主机列表',
                          visualDensity: VisualDensity.compact,
                          color: barPalette.textPrimary,
                          onPressed: widget.onShowHosts,
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            size: 20,
                          ),
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 2,
                            ),
                            child: Row(
                              children: [
                                for (final tab in _tabs)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: _buildTabChip(
                                      context,
                                      tab: tab,
                                      isActive: tab == active,
                                      barPalette: barPalette,
                                      isTermDark: isTermDark,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: '打开会话',
                          visualDensity: VisualDensity.compact,
                          color: barPalette.textPrimary,
                          onPressed: () => _addSession(active),
                          icon: const Icon(Icons.add_rounded, size: 21),
                        ),
                        PopupMenuButton<_TerminalMenuAction>(
                          tooltip: '终端选项',
                          icon: Icon(
                            Icons.more_vert_rounded,
                            size: 20,
                            color: barPalette.textPrimary,
                          ),
                          padding: EdgeInsets.zero,
                          onSelected: (action) =>
                              _handleMenuAction(active, action),
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: _TerminalMenuAction.settings,
                              child: PopupMenuItemRow(
                                icon: Icons.tune_rounded,
                                label: '设置',
                              ),
                            ),
                            const PopupMenuDivider(),
                            const PopupMenuItem(
                              value: _TerminalMenuAction.reconnect,
                              child: PopupMenuItemRow(
                                icon: Icons.refresh_rounded,
                                label: '重新连接',
                              ),
                            ),
                            if (activeState != _TerminalState.disconnected)
                              PopupMenuItem(
                                value: _TerminalMenuAction.disconnect,
                                child: PopupMenuItemRow(
                                  icon: Icons.link_off_rounded,
                                  label: '断开连接',
                                  color: palette.disconnected,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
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
                              isVisible: widget.isVisible && tab == active,
                              prompt: _prompt,
                              findLiveLease: (host) =>
                                  _findLiveConnection(host)?.lease,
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
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTabChip(
    BuildContext context, {
    required _TerminalTab tab,
    required bool isActive,
    required TermxPalette barPalette,
    required bool isTermDark,
  }) {
    final statusColor = switch (tab.status) {
      _TerminalState.connected =>
        isTermDark ? barPalette.mint : barPalette.connected,
      _TerminalState.preparing || _TerminalState.connecting =>
        isTermDark ? barPalette.lime : barPalette.connecting,
      _TerminalState.disconnected => barPalette.disconnected,
    };

    return InputChip(
      key: tab.chip,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
      labelPadding: const EdgeInsets.only(left: 2, right: 2),
      backgroundColor: Colors.transparent,
      selectedColor: isTermDark
          ? const Color(0xFF282534)
          : barPalette.lavenderSoft,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      avatar: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: isActive ? statusColor : statusColor.withValues(alpha: 0.65),
          shape: BoxShape.circle,
        ),
      ),
      label: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 180),
        child: Text(
          '${tab.host.name} · ${tab.tmuxSession ?? 'SSH'}',
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
            color: isActive
                ? barPalette.textPrimary
                : barPalette.textSecondary,
          ),
        ),
      ),
      selected: isActive,
      onSelected: (_) => _select(tab),
      onDeleted: () => _close(tab),
      deleteIcon: Icon(
        Icons.close_rounded,
        size: 15,
        color: isActive ? barPalette.textPrimary : barPalette.textMuted,
      ),
      deleteButtonTooltipMessage: '关闭标签',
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
    required this.prompt,
    required this.findLiveLease,
    required this.readSessionCredentials,
    required this.saveSessionCredentials,
    required this.clearSessionCredentials,
    required this.onStatusChanged,
    required this.onCloseTab,
  });

  final HostProfile host;
  final HostStore store;
  final SettingsController settingsController;
  final String? tmuxSession;
  final bool isVisible;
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已复制选中内容')));
    }
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
  }

  void _toggleSoftKeyboard() {
    final viewState = _terminalViewKey.currentState;
    if (viewState == null) return;
    if (viewState.hasInputConnection) {
      viewState.closeKeyboard();
      _focusNode.unfocus();
    } else {
      viewState.requestKeyboard();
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

    // 1. Multiplex instantly over an existing authenticated SSH client on the same host.
    if (!forcePrompt && reuseLiveLease) {
      final liveLease = widget.findLiveLease(host);
      if (liveLease != null && liveLease.isAlive) {
        final ok = await _openWithLease(liveLease, host.sshTarget, generation);
        if (ok || !mounted || generation != _connectGeneration) return;
      }
    }

    // 2. Read saved credentials from secure storage.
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

    // 3. Auto-connect with saved credentials or in-memory session credentials.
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
      // If silent auto-connect failed auth, clear cached credentials.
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
      // Mobile radios often need ~1s to wake up right after returning from background.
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
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SheetDragHandle(),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: palette.connecting.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    Icons.verified_user_outlined,
                    size: 20,
                    color: palette.connecting,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '验证服务器指纹',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      Text(
                        widget.host.endpoint,
                        style: termxMonoStyle(
                          fontSize: 12.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              '首次连接该主机，请通过服务器控制台或管理员核对以下密钥指纹后再信任：',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.surfaceSubtle,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        type,
                        style: termxMonoStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: palette.accent,
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: () {
                          Clipboard.setData(
                            ClipboardData(text: '$type $fingerprint'),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('已复制指纹')),
                          );
                        },
                        child: Icon(
                          Icons.copy_rounded,
                          size: 16,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    fingerprint,
                    style: termxMonoStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: palette.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('信任并连接'),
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
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已连接，但无法在此设备保存私钥。')));
    }
  }

  Future<void> _rememberPassword(HostProfile host, String password) async {
    try {
      await widget.store.rememberPassword(host, password);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已连接，但无法在此设备保存密码。')));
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
        final termTheme = settings.terminalPalette.resolve(appBrightness);
        final termBrightness = settings.terminalPalette.resolvedBrightness(
          appBrightness,
        );
        final connected = _state == _TerminalState.connected;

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
                      keyboardAppearance: termBrightness,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      readOnly: !connected,
                      deleteDetection: true,
                      simulateScroll: true,
                    ),
                  ),
                  if (_state == _TerminalState.connecting)
                    Center(
                      child: _ConnectingCard(
                        host: widget.host,
                        tmuxSession: widget.tmuxSession,
                        stageLabel: _stage.label,
                        onCancel: () {
                          _autoReconnectEligible = false;
                          _connectGeneration++;
                          _finish('连接已取消。');
                        },
                      ),
                    ),
                  if (_state == _TerminalState.disconnected)
                    Positioned(
                      left: 14,
                      right: 14,
                      bottom: 14,
                      child: _DisconnectedBanner(
                        message: _message ?? '连接已断开',
                        onReconnect: reconnect,
                        onReconnectWithPrompt: reconnectWithPrompt,
                        onClose: widget.onCloseTab,
                      ),
                    ),
                  if (_hasSelection)
                    Positioned(
                      right: 14,
                      bottom: 14,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: palette.surfaceElevated,
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: appBrightness == Brightness.dark
                                    ? 0.36
                                    : 0.12,
                              ),
                              blurRadius: 16,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton.icon(
                                onPressed: _copySelection,
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                label: const Text('复制'),
                              ),
                              IconButton(
                                tooltip: '取消选择',
                                visualDensity: VisualDensity.compact,
                                onPressed: _terminalController.clearSelection,
                                icon: const Icon(Icons.close_rounded, size: 18),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (_scrolledUp && !_hasSelection && connected)
                    Positioned(
                      right: 14,
                      bottom: 14,
                      child: Container(
                        decoration: BoxDecoration(
                          color: palette.lavender,
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: appBrightness == Brightness.dark
                                    ? 0.34
                                    : 0.12,
                              ),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: _scrollToBottom,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.arrow_downward_rounded,
                                    size: 15,
                                    color: palette.inkOnPastel,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '回到底部',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: palette.inkOnPastel,
                                    ),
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
                      top: 14,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: palette.lime,
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.24),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Text(
                            '字号 ${_zoomBadgeSize!.toStringAsFixed(1)} pt',
                            style: termxMonoStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: palette.inkOnPastel,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (settings.showExtraKeys)
              ExtraKeysBar(
                controller: _virtualKeyboard,
                enabled: connected,
                hapticsEnabled: settings.hapticFeedback,
                terminalBrightness: termBrightness,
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

class _ConnectingCard extends StatelessWidget {
  const _ConnectingCard({
    required this.host,
    required this.tmuxSession,
    required this.stageLabel,
    required this.onCancel,
  });

  final HostProfile host;
  final String? tmuxSession;
  final String stageLabel;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final palette = TermxPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 28),
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
      constraints: const BoxConstraints(maxWidth: 320),
      decoration: BoxDecoration(
        color: palette.surfaceElevated.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.12),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.6,
              color: isDark ? palette.lime : palette.obsidian,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            stageLabel,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tmuxSession == null
                ? host.address
                : '${host.address} · tmux/$tmuxSession',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: termxMonoStyle(fontSize: 12, color: palette.textSecondary),
          ),
          const SizedBox(height: 12),
          TextButton(onPressed: onCancel, child: const Text('取消')),
        ],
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: palette.surfaceElevated.withValues(alpha: 0.98),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.12),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: palette.disconnected.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.link_off_rounded,
                      size: 16,
                      color: palette.disconnected,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      message,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  TextButton(
                    onPressed: onClose,
                    child: Text(
                      '关闭',
                      style: TextStyle(color: palette.textSecondary),
                    ),
                  ),
                  TextButton(
                    onPressed: onReconnectWithPrompt,
                    child: const Text('更换凭据'),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: onReconnect,
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: const Text('重新连接'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
