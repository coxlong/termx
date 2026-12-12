import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm3/xterm.dart';

import '../connection_credentials.dart';
import '../host_store.dart';
import '../key_vault.dart';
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
import 'terminal_sheets.dart';
import 'virtual_keyboard.dart';

enum TerminalPaneStatus { preparing, connecting, connected, disconnected }

/// Single live SSH / tmux terminal session pane.
class TerminalPane extends StatefulWidget {
  const TerminalPane({
    super.key,
    required this.host,
    required this.store,
    required this.settingsController,
    required this.tmuxSession,
    required this.isVisible,
    required this.keepConnectionActive,
    required this.onStatusChanged,
    required this.onCloseTab,
    required this.prompt,
    required this.findLiveLease,
    required this.readSessionCredentials,
    required this.saveSessionCredentials,
    required this.clearSessionCredentials,
    this.keyVault,
    this.consumePendingPrivateKey,
    this.onOpenPlainShell,
    this.onTitleChanged,
    this.onShellCommandChanged,
    this.onTaskProgress,
    this.onTaskAlert,
  });

  final HostProfile host;
  final HostStore store;
  final KeyVault? keyVault;
  final SettingsController settingsController;
  final String? tmuxSession;
  final bool isVisible;
  final bool keepConnectionActive;
  final ValueChanged<TerminalPaneStatus> onStatusChanged;
  final VoidCallback onCloseTab;
  final Future<T?> Function<T>(Future<T?> Function() show) prompt;
  final SshClientLease? Function(HostProfile host) findLiveLease;
  final ConnectionCredentials? Function(HostProfile host)
  readSessionCredentials;
  final void Function(HostProfile host, ConnectionCredentials credentials)
  saveSessionCredentials;
  final VoidCallback clearSessionCredentials;
  final String? Function(HostProfile host)? consumePendingPrivateKey;
  final VoidCallback? onOpenPlainShell;
  final ValueChanged<String>? onTitleChanged;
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

  /// Read one logical line, including continuations wrapped by the terminal.
  String? get latestOutput {
    final lines = _terminal.buffer.lines;
    final first = (lines.length - _terminal.viewHeight).clamp(0, lines.length);
    for (var end = lines.length - 1; end >= first; end--) {
      final text = lines[end].getText().trimRight();
      if (text.isEmpty) continue;
      var start = end;
      while (start > first && lines[start].isWrapped) {
        start--;
      }
      final output = StringBuffer();
      for (var i = start; i < end; i++) {
        output.write(lines[i].getText());
      }
      return (output..write(text)).toString();
    }
    return null;
  }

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
    } catch (_) {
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
      Clipboard.setData(ClipboardData(text: sanitized)).catchError((Object _) {}),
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
          onCurrentDirectoryChange: (value) =>
              _reportedDirectory = terminalOscDirectory(value),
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

  SshConnection _beginAttempt(SshConnectStage initialStage) {
    _reportedDirectory = null;
    final connection = SshConnection();
    _startConnectingTimer();
    setState(() {
      _connection = connection;
      _stage = initialStage;
      _state = TerminalPaneStatus.connecting;
      _message = null;
    });
    widget.onStatusChanged(TerminalPaneStatus.connecting);
    return connection;
  }

  void reconnect() {
    _autoReconnectEligible = false;
    unawaited(_connect(forcePrompt: false, reuseLiveLease: false));
  }

  void reconnectWithPrompt() {
    _autoReconnectEligible = false;
    widget.clearSessionCredentials();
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
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showTermxToast(context, context.l10n.copied);
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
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
          if (keys.isNotEmpty) return ConnectionCredentials.key(keys, null);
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
    _tmuxMissing = false;
    _setStateAndNotify(TerminalPaneStatus.preparing);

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
        if (host.keyId != null && widget.keyVault != null) {
          savedKey = await widget.keyVault!.readKeyPem(host.keyId!);
        }
        savedKey ??=
            await store.readPrivateKey(host) ??
            widget.consumePendingPrivateKey?.call(host);
      } else {
        savedPassword = await store.readPassword(host);
      }
    } catch (_) {
      if (mounted && generation == _connectGeneration) {
        _autoReconnectEligible = false;
        _finish(context.l10n.connectionFailed);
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
      _finish(context.l10n.disconnectedInBackground, expected: true);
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
      _finish(context.l10n.disconnected, expected: true);
      return;
    }

    final connection = _beginAttempt(SshConnectStage.connectingSocket);
    String? verificationError;
    try {
      await connection.open(
        host: host,
        password: credentials.password,
        keys: credentials.keys,
        tmuxSession: widget.tmuxSession,
        enableTmuxMouse: true,
        pty: SSHPtyConfig(
          type: 'xterm-256color',
          width: _terminal.viewWidth,
          height: _terminal.viewHeight,
        ),
        onStage: (stage) {
          if (mounted && _connection == connection) {
            setState(() => _stage = stage);
          }
        },
        verifyHost: (type, fingerprint) async {
          if (!mounted || _connection != connection) return false;
          final l10n = context.l10n;
          String? known;
          try {
            known = await store.readFingerprint(host);
            if (!mounted || _connection != connection) return false;
            if (known == fingerprint) return true;
          } catch (_) {
            verificationError = l10n.hostKeyRejected;
            return false;
          }
          if (!allowPrompt) {
            verificationError = known != null
                ? l10n.hostKeyChangedWarning
                : l10n.hostKeyRejected;
            return false;
          }
          return await widget.prompt(() async {
                if (!mounted || _connection != connection) return false;
                try {
                  final recheck = await store.readFingerprint(host);
                  if (!mounted || _connection != connection) return false;
                  if (recheck == fingerprint) return true;
                  final accepted = recheck != null
                      ? await showHostKeyMismatchSheet(
                          context,
                          endpoint: host.endpoint,
                          savedFingerprint: recheck,
                          receivedFingerprint: fingerprint,
                          algorithm: type,
                        )
                      : await showHostKeyVerifySheet(
                          context,
                          endpoint: host.endpoint,
                          algorithm: type,
                          fingerprint: fingerprint,
                        );
                  if (!mounted || _connection != connection) return false;
                  if (!accepted) {
                    verificationError = recheck != null
                        ? l10n.hostKeyChangedWarning
                        : l10n.hostKeyRejected;
                    return false;
                  }
                  await store.trustFingerprint(host, fingerprint);
                } catch (_) {
                  verificationError = l10n.hostKeyRejected;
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
      } else if (!host.isTemporary && credentials.forgetSavedPassword) {
        unawaited(store.forgetPassword(host).catchError((Object _) {}));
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
            initialError: context.l10n.authFailed,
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
        if (_appInBackground || !widget.keepConnectionActive) {
          _autoReconnectEligible = true;
          _finish(context.l10n.disconnectedInBackground, expected: true);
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
    final connection = _beginAttempt(SshConnectStage.openingSession);
    try {
      await connection.openOnLease(
        lease: lease,
        target: target,
        pty: SSHPtyConfig(
          type: 'xterm-256color',
          width: _terminal.viewWidth,
          height: _terminal.viewHeight,
        ),
        tmuxSession: widget.tmuxSession,
        enableTmuxMouse: true,
        enableOscPassthrough: widget.host.remoteNotifications,
        onStage: (stage) {
          if (mounted && _connection == connection) {
            setState(() => _stage = stage);
          }
        },
      );
    } catch (_) {
      if (_connection == connection) _closeConnection();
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
        if (!_appInBackground && widget.keepConnectionActive && _wasStableConnection()) {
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
      if (!_appInBackground && widget.keepConnectionActive && _wasStableConnection()) {
        unawaited(_autoReconnect());
        return;
      }
      _autoReconnectEligible = true;
      _finish(_connectionError(error));
    }
  }

  Future<void> _rememberKey(HostProfile host, String pem) async {
    try {
      await widget.store.rememberPrivateKey(host, pem);
    } catch (_) {
      if (mounted) showTermxToast(context, context.l10n.saveFailed);
    }
  }

  Future<void> _rememberPassword(HostProfile host, String password) async {
    try {
      await widget.store.rememberPassword(host, password);
    } catch (_) {
      if (mounted) showTermxToast(context, context.l10n.saveFailed);
    }
  }

  String _connectionError(Object error) {
    final l10n = context.l10n;
    return switch (error) {
      SSHAuthError() => l10n.authFailed,
      SSHHostkeyError() => l10n.hostKeyRejected,
      TimeoutException() => l10n.connectionTimedOut,
      SocketException() || SSHSocketError() => l10n.connectionFailed,
      _ => l10n.disconnected,
    };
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
    required double bottomInset,
  }) => ExtraKeysBar(
    controller: _virtualKeyboard,
    enabled: connected,
    hapticsEnabled: settings.hapticFeedback,
    terminalBrightness: chrome.brightness,
    chrome: chrome,
    bottomInset: bottomInset,
    onPaste: pasteClipboard,
    onToggleKeyboard: () {
      if (MediaQuery.viewInsetsOf(context).bottom > 0) {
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
        final kbUp = MediaQuery.viewInsetsOf(context).bottom > 40;
        final bottomInset = MediaQuery.paddingOf(context).bottom;
        final showExtraKeysBar = connected && settings.showExtraKeys;
        final disconnectedBottom = bottomInset > 0
            ? bottomInset + TermxSpacing.s2
            : TermxSpacing.s3;
        final disconnected = _state == TerminalPaneStatus.disconnected;
        final showFailure = disconnected && _initialConnectionFailed;
        final showDisconnectedPill = disconnected && !_initialConnectionFailed;
        final overlayBottom = showDisconnectedPill
            ? disconnectedBottom + TermxSizes.row + TermxSpacing.s2
            : (showExtraKeysBar || kbUp
                  ? TermxSpacing.s3
                  : bottomInset + TermxSpacing.s4);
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
                      reverseDuration: TermxMotion.of(context, TermxMotion.fast),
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
                              data: Theme.of(
                                context,
                              ).copyWith(brightness: chrome.brightness),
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
                              data: Theme.of(
                                context,
                              ).copyWith(brightness: chrome.brightness),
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
                bottomInset: kbUp ? 0 : bottomInset,
              ),
          ],
        );
      },
    );
  }
}
