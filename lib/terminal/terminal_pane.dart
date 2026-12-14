import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm3/xterm.dart';

import '../host_connections.dart';
import '../host_store.dart';
import '../l10n/termx_l10n.dart';
import '../platform/terminal_platform.dart';
import '../settings_store.dart';
import '../ssh_connection.dart';
import '../theme/terminal_palettes.dart';
import '../theme/termx_theme.dart';
import '../ui/common_widgets.dart';
import 'extra_keys_bar.dart';
import 'terminal_overlays.dart';
import 'terminal_osc.dart';
import 'virtual_keyboard.dart';

enum TerminalPaneStatus { preparing, connecting, connected, disconnected }

/// Single live SSH / tmux terminal session pane.
class TerminalPane extends StatefulWidget {
  const TerminalPane({
    super.key,
    required this.host,
    required this.connections,
    required this.settingsController,
    required this.tmuxSession,
    required this.isVisible,
    required this.keepConnectionActive,
    required this.onStatusChanged,
    required this.onCloseTab,
    this.onOpenPlainShell,
    this.focusOnConnect = false,
    this.keyboardVisible,
    this.onTitleChanged,
    this.onDirectoryChanged,
    this.onShellCommandChanged,
    this.onTaskProgress,
    this.onTaskAlert,
  });

  final HostProfile host;
  final HostConnections connections;
  final SettingsController settingsController;
  final String? tmuxSession;
  final bool isVisible;
  final bool keepConnectionActive;
  final bool focusOnConnect;
  final bool? keyboardVisible;
  final ValueChanged<TerminalPaneStatus> onStatusChanged;
  final VoidCallback onCloseTab;
  final VoidCallback? onOpenPlainShell;
  final ValueChanged<String>? onTitleChanged;
  final VoidCallback? onDirectoryChanged;
  final void Function(bool running, int? exitCode)? onShellCommandChanged;
  final ValueChanged<TerminalProgressReport>? onTaskProgress;
  final void Function(String title, String body)? onTaskAlert;

  @override
  State<TerminalPane> createState() => TerminalPaneState();
}

class TerminalPaneState extends State<TerminalPane>
    with WidgetsBindingObserver {
  final _terminalViewKey = GlobalKey<TerminalViewState>();
  final _terminalController = TerminalController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();
  final _virtualKeyboard = VirtualKeyboardController();

  late Terminal _terminal = _createTerminal();
  SshConnection? _connection;
  TerminalPaneStatus _state = TerminalPaneStatus.preparing;
  SshConnectStage _stage = SshConnectStage.connectingSocket;
  String? _message;
  bool _hasSelection = false;
  bool _scrolledUp = false;

  int _connectingSeconds = 0;
  Timer? _connectingTimer;

  bool _appInBackground = false;
  bool _autoReconnectEligible = false;
  bool _verifyingAfterResume = false;
  bool _hasEverConnected = false;
  bool _initialConnectionFailed = false;
  bool _tmuxMissing = false;
  DateTime? _connectedAt;
  int _connectGeneration = 0;
  String? _reportedDirectory;

  double? _scaleBaseFontSize;
  double? _zoomBadgeSize;
  Timer? _zoomBadgeTimer;

  bool get hasSelection => _hasSelection;
  SshConnection? get connectedConnection =>
      _state == TerminalPaneStatus.connected ? _connection : null;
  String? get reportedDirectory => _reportedDirectory;

  void closeSoftKeyboard() {
    _terminalViewKey.currentState?.closeKeyboard();
    _focusNode.unfocus();
  }

  static const int _maxClipboardChars = 256 * 1024;

  Future<void> pasteClipboard() async {
    if (_state != TerminalPaneStatus.connected) return;
    ClipboardData? data;
    try {
      data = await Clipboard.getData(Clipboard.kTextPlain);
    } on PlatformException {
      if (mounted) showTermxToast(context, context.l10n.pasteFailed);
      return;
    }
    final text = data?.text;
    if (!mounted) return;
    if (text == null || text.isEmpty) {
      showTermxToast(context, context.l10n.clipboardEmpty);
      return;
    }
    if (text.length > _maxClipboardChars) {
      showTermxToast(context, context.l10n.pasteTooLarge);
      return;
    }
    _terminalViewKey.currentState?.commitComposing();
    _virtualKeyboard.runWithoutModifiers(() => _terminal.paste(text));
    _scrollToBottom();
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
  void didUpdateWidget(covariant TerminalPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.keepConnectionActive && widget.keepConnectionActive) {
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
      if (mounted && _state == TerminalPaneStatus.connecting) {
        setState(() => _connectingSeconds++);
      }
    });
  }

  void _stopConnectingTimer() {
    _connectingTimer?.cancel();
    _connectingTimer = null;
  }

  void _recoverIfNeeded() {
    if (!mounted || !widget.keepConnectionActive || _appInBackground) return;
    if (_state == TerminalPaneStatus.connected) {
      unawaited(_verifyAndReconnectIfDead());
    } else if (_state == TerminalPaneStatus.disconnected &&
        _autoReconnectEligible) {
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
          _state == TerminalPaneStatus.connected) {
        if (widget.keepConnectionActive && !_appInBackground) {
          unawaited(_autoReconnect());
        } else {
          _autoReconnectEligible = true;
          _finish(context.l10n.disconnectedInBackground, expected: true);
        }
      }
    } finally {
      _verifyingAfterResume = false;
    }
  }

  Future<void> _autoReconnect() async {
    if (!mounted || _state == TerminalPaneStatus.connecting) return;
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
    if (!mounted ||
        !widget.settingsController.settings.allowRemoteClipboard ||
        !widget.isVisible ||
        !_focusNode.hasPrimaryFocus ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        !(ModalRoute.isCurrentOf(context) ?? true) ||
        text.isEmpty ||
        text.length > _maxClipboardChars) {
      return;
    }
    final sanitized = text.replaceAll('\x00', '');
    if (sanitized.isEmpty) return;
    unawaited(
      Clipboard.setData(ClipboardData(text: sanitized))
          .catchError((Object _) {}),
    );
  }

  Terminal _createTerminal() =>
      Terminal(
          maxLines: 5000,
          inputHandler: VirtualKeyboardInputHandler(_virtualKeyboard),
          onClipboardStore: _storeRemoteClipboard,
          onTitleChange: (value) {
            widget.onTitleChanged?.call(terminalOscText(value, limit: 120));
          },
          onCurrentDirectoryChange: (value) {
            final path = terminalOscDirectory(value);
            if (path == _reportedDirectory) return;
            _reportedDirectory = path;
            widget.onDirectoryChanged?.call();
          },
          onProgressReport: (report) => widget.onTaskProgress?.call(report),
          onNotification: (title, body) => widget.onTaskAlert?.call(
            terminalOscText(title, limit: 120),
            terminalOscText(body, limit: 500),
          ),
          onPrivateOSC: (code, args) {
            if ((code != '133' && code != '633') || args.isEmpty) return;
            switch (args.first) {
              case 'C':
                widget.onShellCommandChanged?.call(true, null);
              case 'D':
                final exitCode = args.length > 1 ? int.tryParse(args[1]) : null;
                widget.onShellCommandChanged?.call(false, exitCode);
            }
          },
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

  Future<void> _openTerminalLink(String value) async {
    final uri = terminalOscLink(value);
    if (uri == null) return;
    final opened = await TerminalPlatform.openLink(uri);
    if (!opened && mounted) {
      showTermxToast(context, context.l10n.cannotOpenTerminalLink);
    }
  }

  void _setStateAndNotify(TerminalPaneStatus next, {String? message}) {
    if (next != TerminalPaneStatus.connecting) _stopConnectingTimer();
    setState(() {
      _state = next;
      if (message != null || next != TerminalPaneStatus.disconnected) {
        _message = message;
      }
    });
    widget.onStatusChanged(next);
  }

  void reconnect() {
    _autoReconnectEligible = false;
    unawaited(_connect(forcePrompt: false, reuseLiveLease: false));
  }

  void reconnectWithPrompt() {
    _autoReconnectEligible = false;
    widget.connections.clear(widget.host.id);
    unawaited(_connect(forcePrompt: true, reuseLiveLease: false));
  }

  void invalidateConnection() {
    _autoReconnectEligible = false;
    _hasEverConnected = false;
    _initialConnectionFailed = false;
    _tmuxMissing = false;
    _connectGeneration++;
    _closeConnection();
    _stopConnectingTimer();
    _terminalController.clearSelection();
    final columns = _terminal.viewWidth;
    final rows = _terminal.viewHeight;
    final nextTerminal = _createTerminal()..resize(columns, rows);
    setState(() {
      _terminal = nextTerminal;
      _scrolledUp = false;
      _state = TerminalPaneStatus.disconnected;
      _message = mounted ? context.l10n.disconnected : null;
    });
    widget.onStatusChanged(TerminalPaneStatus.disconnected);
  }

  Future<void> _copySelection() async {
    final selection = _terminalController.selection;
    if (selection == null) return;
    final text = _terminal.buffer.getText(selection);
    _terminalController.clearSelection();
    if (text.isEmpty) return;
    await copyTermxText(context, text);
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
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
  }) async {
    final generation = ++_connectGeneration;
    _closeConnection();
    _virtualKeyboard.resetAll();
    _tmuxMissing = false;
    _setStateAndNotify(TerminalPaneStatus.preparing);

    final host = widget.host;
    final connection = _connection = widget.connections.create();
    bool current() =>
        mounted &&
        generation == _connectGeneration &&
        _connection == connection;
    void stage(SshConnectStage value) {
      if (!current()) return;
      if (_state != TerminalPaneStatus.connecting) {
        _startConnectingTimer();
        _setStateAndNotify(TerminalPaneStatus.connecting);
      }
      setState(() => _stage = value);
    }

    try {
      await widget.connections.connect(
        context,
        host,
        connection,
        forcePrompt: forcePrompt,
        reuse: reuseLiveLease,
        allowPrompt: allowPrompt,
        onStage: stage,
      );
      if (!current()) return;
      await connection.openTerminal(
        pty: SSHPtyConfig(
          type: 'xterm-256color',
          width: _terminal.viewWidth,
          height: _terminal.viewHeight,
        ),
        tmuxSession: widget.tmuxSession,
        enableOscPassthrough: host.remoteNotifications,
        onStage: stage,
      );
      if (current()) await _attachConnectedLoop(connection, generation);
    } catch (error) {
      if (!mounted || !current()) return;
      if (retryOnceOnNetworkError && _isRetryableConnectionError(error)) {
        _closeConnection();
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        if (!mounted || generation != _connectGeneration) return;
        if (_appInBackground || !widget.keepConnectionActive) {
          _autoReconnectEligible = true;
          _finish(context.l10n.disconnectedInBackground, expected: true);
          return;
        }
        await _connect(allowPrompt: false, reuseLiveLease: false);
        return;
      }
      _autoReconnectEligible =
          !allowPrompt && _isRetryableConnectionError(error);
      _finish(
        HostConnections.describe(context.l10n, error),
        expected: error is LoginFailure && error.cancelled,
      );
    }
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
      if (widget.focusOnConnect) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              widget.isVisible &&
              !_appInBackground &&
              _connection == connection &&
              _state == TerminalPaneStatus.connected &&
              ModalRoute.isCurrentOf(context) == true) {
            _terminalViewKey.currentState?.requestKeyboard();
          }
        });
      }
    }
    connection.resize(columns, rows, 0, 0);
    _connectedAt = DateTime.now();
    _autoReconnectEligible = true;
    _setStateAndNotify(TerminalPaneStatus.connected);

    try {
      await connection.readOutput((text) {
        if (_connection == connection) _terminal.write(text);
      });
      if (!mounted ||
          generation != _connectGeneration ||
          _connection != connection) {
        return;
      }
      final l10n = context.l10n;
      final exitCode = connection.exitCode;
      final exitSignal = connection.exitSignal;
      final unexpectedDrop = exitCode == null && exitSignal == null;
      if (unexpectedDrop) {
        if (!_appInBackground &&
            widget.keepConnectionActive &&
            _wasStableConnection()) {
          unawaited(_autoReconnect());
          return;
        }
        if (_appInBackground || !widget.keepConnectionActive) {
          _autoReconnectEligible = true;
          _finish(l10n.disconnectedInBackground, expected: true);
        } else {
          _autoReconnectEligible = false;
          _finish(l10n.disconnected, expected: true);
        }
        return;
      }
      _autoReconnectEligible = false;
      if (exitSignal != null) {
        _finish(l10n.sessionSignaled('SIG${exitSignal.signalName}'));
        return;
      }
      if (widget.tmuxSession != null && exitCode == 127) {
        _tmuxMissing = true;
        _finish(l10n.tmuxNotFound);
        return;
      }
      _finish(switch ((widget.tmuxSession, exitCode)) {
        (null, _) => l10n.sessionEnded,
        (_, final code?) when code != 0 => l10n.sessionExited(code),
        _ => l10n.disconnected,
      });
    } catch (error) {
      if (!mounted ||
          generation != _connectGeneration ||
          _connection != connection) {
        return;
      }
      if (!_appInBackground &&
          widget.keepConnectionActive &&
          _wasStableConnection()) {
        unawaited(_autoReconnect());
        return;
      }
      _autoReconnectEligible = true;
      _finish(HostConnections.describe(context.l10n, error));
    }
  }

  void _finish(String message, {bool expected = false}) {
    _initialConnectionFailed = !_hasEverConnected && !expected;
    _closeConnection();
    _setStateAndNotify(TerminalPaneStatus.disconnected, message: message);
  }

  void _closeConnection() {
    _reportedDirectory = null;
    final connection = _connection;
    _connection = null;
    if (connection != null) {
      unawaited(connection.close().catchError((Object _) {}));
    }
  }

  void _handleScaleStart(ScaleStartDetails details) {
    _scaleBaseFontSize = details.pointerCount >= 2
        ? widget.settingsController.settings.fontSize
        : null;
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

  void _showZoomBadge(double size) {
    _zoomBadgeTimer?.cancel();
    setState(() => _zoomBadgeSize = size);
    _zoomBadgeTimer = Timer(TermxMotion.badge, () {
      if (mounted) setState(() => _zoomBadgeSize = null);
    });
  }

  void _sendTerminalKey(TerminalKey key) {
    _terminalViewKey.currentState?.commitComposing();
    _terminal.keyInput(key);
    _scrollToBottom();
  }

  void _sendTerminalText(String text) {
    _terminalViewKey.currentState?.commitComposing();
    _terminal.textInput(text);
    _scrollToBottom();
  }

  Widget _buildExtraKeysBar({
    required AppSettings settings,
    required TermxTerminalChrome chrome,
    required bool connected,
    required bool keyboardVisible,
    required double bottomInset,
  }) => ExtraKeysBar(
    controller: _virtualKeyboard,
    enabled: connected,
    hapticsEnabled: settings.hapticFeedback,
    terminalBrightness: chrome.brightness,
    chrome: chrome,
    bottomInset: bottomInset,
    keyboardVisible: keyboardVisible,
    onPaste: pasteClipboard,
    onToggleKeyboard: () {
      if (keyboardVisible) {
        closeSoftKeyboard();
      } else {
        _terminalViewKey.currentState?.requestKeyboard();
      }
    },
    onSendKey: _sendTerminalKey,
    onSendText: _sendTerminalText,
  );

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
        final l10n = context.l10n;
        final appBrightness = Theme.of(context).brightness;
        final termTheme = settings.terminalPalette.resolve(
          appBrightness,
          settings.colorway,
        );
        final chrome = settings.terminalPalette.resolveChrome(
          appBrightness,
          settings.colorway,
        );
        final connected = _state == TerminalPaneStatus.connected;
        final kbUp =
            widget.keyboardVisible ??
            (MediaQuery.viewInsetsOf(context).bottom > 0);
        final bottomInset = MediaQuery.paddingOf(context).bottom;
        final showExtraKeysBar = connected && settings.showExtraKeys;
        final disconnectedBottom = bottomInset > 0
            ? bottomInset + TermxSpacing.s2
            : TermxSpacing.s3;
        final disconnected = _state == TerminalPaneStatus.disconnected;
        final showFailure = disconnected && _initialConnectionFailed;
        // Give selection controls the bottom edge while copying scrollback.
        final showDisconnectedPill =
            disconnected && !_initialConnectionFailed && !_hasSelection;
        final overlayBottom = showExtraKeysBar || kbUp
            ? TermxSpacing.s3
            : bottomInset + TermxSpacing.s4;
        final accentFg = chrome.onAccent;

        return Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  ClipRect(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onScaleStart: _handleScaleStart,
                      onScaleUpdate: _handleScaleUpdate,
                      onScaleEnd: (_) => _scaleBaseFontSize = null,
                      child: TerminalView(
                        _terminal,
                        onHyperlinkTap: _openTerminalLink,
                        key: _terminalViewKey,
                        controller: _terminalController,
                        scrollController: _scrollController,
                        focusNode: _focusNode,
                        theme: termTheme,
                        textStyle: TerminalStyle(
                          fontSize: settings.fontSize,
                          height: TermxTypography.lhTight,
                          fontFamily: TermxTypography.monoPrimary,
                          fontFamilyFallback: TermxTypography.monoFallback,
                        ),
                        cursorType: TerminalCursorType.block,
                        keyboardType: TextInputType.text,
                        keyboardAppearance: chrome.brightness,
                        padding: EdgeInsets.fromLTRB(
                          TermxSpacing.s2,
                          TermxSpacing.s05,
                          TermxSpacing.s2,
                          showExtraKeysBar || kbUp
                              ? TermxSpacing.s05
                              : bottomInset + TermxSpacing.s05,
                        ),
                        readOnly: !connected,
                        deleteDetection: true,
                        simulateScroll: true,
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring:
                          _state != TerminalPaneStatus.connecting &&
                          !showFailure,
                      child: AnimatedSwitcher(
                        duration: TermxMotion.of(context, TermxMotion.fast),
                        switchInCurve: TermxMotion.ease,
                        switchOutCurve: TermxMotion.ease,
                        child: _state == TerminalPaneStatus.connecting
                            ? ConnectingStateOverlay(
                                key: const ValueKey('connecting'),
                                host: widget.host,
                                tmuxSession: widget.tmuxSession,
                                stageLabel: _stage.labelOf(l10n),
                                elapsedSeconds: _connectingSeconds,
                                chrome: chrome,
                                onCancel: () {
                                  _autoReconnectEligible = false;
                                  _connectGeneration++;
                                  _finish(l10n.disconnected, expected: true);
                                },
                              )
                            : showFailure
                            ? ConnectionFailedOverlay(
                                key: const ValueKey('failed'),
                                message: _message ?? l10n.disconnected,
                                chrome: chrome,
                                onRetry: reconnect,
                                onChangeCredentials: reconnectWithPrompt,
                                onClose: widget.onCloseTab,
                              )
                            : const SizedBox.shrink(key: ValueKey('none')),
                      ),
                    ),
                  ),
                  Positioned(
                    left: TermxSpacing.s3,
                    right: TermxSpacing.s3,
                    bottom: disconnectedBottom,
                    child: IgnorePointer(
                      ignoring: !showDisconnectedPill,
                      child: AnimatedSwitcher(
                        duration: TermxMotion.of(context, TermxMotion.med),
                        reverseDuration: TermxMotion.of(
                          context,
                          TermxMotion.fast,
                        ),
                        switchInCurve: TermxMotion.ease,
                        switchOutCurve: TermxMotion.ease,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.28),
                              end: Offset.zero,
                            ).animate(anim),
                            child: child,
                          ),
                        ),
                        child: showDisconnectedPill
                            ? DisconnectedPill(
                                key: const ValueKey('disconnected-pill'),
                                message: _message ?? l10n.disconnected,
                                chrome: chrome,
                                onReconnect: reconnect,
                                onReconnectWithPrompt: reconnectWithPrompt,
                                onClose: widget.onCloseTab,
                                onOpenPlainShell: _tmuxMissing
                                    ? widget.onOpenPlainShell
                                    : null,
                              )
                            : const SizedBox.shrink(key: ValueKey('no-pill')),
                      ),
                    ),
                  ),
                  Positioned(
                    right: TermxSpacing.s3,
                    bottom: overlayBottom,
                    child: IgnorePointer(
                      ignoring: !_hasSelection && !(_scrolledUp && connected),
                      child: AnimatedSwitcher(
                        duration: TermxMotion.of(context, TermxMotion.fast),
                        switchInCurve: TermxMotion.ease,
                        switchOutCurve: TermxMotion.ease,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: ScaleTransition(
                            scale: Tween<double>(
                              begin: 0.92,
                              end: 1.0,
                            ).animate(anim),
                            alignment: Alignment.bottomRight,
                            child: child,
                          ),
                        ),
                        child: _hasSelection
                            ? Theme(
                                key: const ValueKey('selection-bar'),
                                data: Theme.of(context)
                                    .copyWith(brightness: chrome.brightness),
                                child: Container(
                                  height: TermxSizes.row,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: TermxSpacing.s15,
                                  ),
                                  decoration: BoxDecoration(
                                    color: chrome.pillBg,
                                    borderRadius: TermxRadius.brPill,
                                    border: Border.all(color: chrome.pillRing),
                                    boxShadow: chrome.pillShadow,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Material(
                                        color: chrome.pillKey,
                                        borderRadius: TermxRadius.brPill,
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                          onTap: _copySelection,
                                          child: Container(
                                            height: TermxSizes.ctrl,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: TermxSpacing.s3,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.content_copy_rounded,
                                                  size: TermxSizes.iconSm,
                                                  color: chrome.accent,
                                                ),
                                                const SizedBox(
                                                  width: TermxSpacing.s15,
                                                ),
                                                Text(
                                                  l10n.copy,
                                                  style: TermxTypography.sub(
                                                    chrome.chrome,
                                                    weight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: TermxSpacing.s05),
                                      Tooltip(
                                        message: l10n.close,
                                        child: Material(
                                          color: Colors.transparent,
                                          shape: const CircleBorder(),
                                          clipBehavior: Clip.antiAlias,
                                          child: InkWell(
                                            onTap: _terminalController
                                                .clearSelection,
                                            child: SizedBox(
                                              width: TermxSizes.touchMin,
                                              height: TermxSizes.touchMin,
                                              child: Icon(
                                                Icons.close_rounded,
                                                size: TermxSizes.iconMd,
                                                color: chrome.chromeMuted,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : (_scrolledUp && connected)
                            ? Theme(
                                key: const ValueKey('scroll-bottom'),
                                data: Theme.of(context)
                                    .copyWith(brightness: chrome.brightness),
                                child: Material(
                                  color: Colors.transparent,
                                  borderRadius: TermxRadius.brPill,
                                  clipBehavior: Clip.antiAlias,
                                  child: Ink(
                                    decoration: BoxDecoration(
                                      color: chrome.accent,
                                      borderRadius: TermxRadius.brPill,
                                      boxShadow: chrome.pillShadow,
                                    ),
                                    child: InkWell(
                                      onTap: _scrollToBottom,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: TermxSpacing.s3,
                                          vertical: TermxSpacing.s2,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.arrow_downward_rounded,
                                              size: TermxSizes.iconSm,
                                              color: accentFg,
                                            ),
                                            const SizedBox(
                                              width: TermxSpacing.s1,
                                            ),
                                            Text(
                                              l10n.scrollToBottom,
                                              style: TermxTypography.caption(
                                                accentFg,
                                                weight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(key: ValueKey('no-action')),
                      ),
                    ),
                  ),
                  Positioned(
                    top: TermxSpacing.s3,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: TermxMotion.of(context, TermxMotion.fast),
                          switchInCurve: TermxMotion.ease,
                          switchOutCurve: TermxMotion.ease,
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: ScaleTransition(
                              scale: Tween<double>(
                                begin: 0.9,
                                end: 1.0,
                              ).animate(anim),
                              child: child,
                            ),
                          ),
                          child: _zoomBadgeSize != null
                              ? Container(
                                  key: const ValueKey('zoom-badge'),
                                  padding: TermxSpacing.pillPadding,
                                  decoration: BoxDecoration(
                                    color: chrome.accent,
                                    borderRadius: TermxRadius.brPill,
                                    boxShadow: chrome.pillShadow,
                                  ),
                                  child: Text(
                                    '${_zoomBadgeSize!.toStringAsFixed(1)} pt',
                                    style: TermxTypography.mono(
                                      fontWeight: FontWeight.w700,
                                      color: accentFg,
                                      tabular: true,
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(
                                  key: ValueKey('no-zoom-badge'),
                                ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (showExtraKeysBar)
              _buildExtraKeysBar(
                settings: settings,
                chrome: chrome,
                connected: connected,
                keyboardVisible: kbUp,
                bottomInset: kbUp ? 0 : bottomInset,
              ),
          ],
        );
      },
    );
  }
}
