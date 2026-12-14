import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../host_connections.dart';
import '../host_store.dart';
import '../l10n/termx_l10n.dart';
import '../ssh_connection.dart';
import '../ui/common_widgets.dart';
import 'file_session_scope.dart';
import 'log_page.dart';
import 'sftp_pane.dart';

/// Each open file session owns a navigation stack and an independent channel.
class FileSession extends StatefulWidget {
  const FileSession({
    super.key,
    required this.host,
    required this.label,
    required this.connections,
    required this.count,
    required this.onSwitch,
    required this.onCycle,
    required this.onActions,
    required this.onMenu,
    required this.onBack,
    required this.onDirectory,
    required this.onOffline,
    required this.onConnecting,
    required this.onCancelled,
    this.initialDirectory,
  });

  final HostProfile host;
  final String label;
  final HostConnections connections;
  final int count;
  final VoidCallback onSwitch;
  final ValueChanged<int> onCycle;
  final VoidCallback onActions;
  final VoidCallback onMenu;
  final VoidCallback onBack;
  final ValueChanged<String> onDirectory;
  final VoidCallback onOffline;
  final VoidCallback onConnecting;
  final VoidCallback onCancelled;
  final String? initialDirectory;

  @override
  State<FileSession> createState() => FileSessionState();
}

class FileSessionState extends State<FileSession> {
  final _navigator = GlobalKey<NavigatorState>();
  final _browser = GlobalKey<SftpPaneState>();
  final guard = FileGuard();
  SshConnection? _connection;
  StreamSubscription<void>? _disconnect;
  SshConnection? get connectedConnection =>
      _connecting || _connection?.lease == null ? null : _connection;
  bool _connecting = true;
  String? _error;
  late final _initial = widget.initialDirectory == null
      ? null
      : (path: widget.initialDirectory!, requestId: Object());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _connecting) unawaited(_connect());
    });
  }

  void _release() {
    _disconnect?.cancel().ignore();
    _disconnect = null;
    final previous = _connection;
    _connection = null;
    previous?.close().ignore();
  }

  void invalidate() {
    _release();
    setState(() {
      _connecting = false;
      _error = null;
    });
    widget.onOffline();
  }

  Future<void> _connect() async {
    _release();
    final connection = _connection = widget.connections.create();
    setState(() {
      _connecting = true;
      _error = null;
    });
    widget.onConnecting();
    try {
      await widget.connections.connect(context, widget.host, connection);
      if (!mounted || connection != _connection) return;
      final lease = connection.lease;
      if (lease == null) throw StateError('Disconnected');
      setState(() => _connecting = false);
      void disconnected() {
        if (mounted && connection == _connection) invalidate();
      }

      _disconnect = lease.client.done.asStream().listen(
        (_) => disconnected(),
        onError: (Object _) => disconnected(),
      );
    } catch (error) {
      if (!mounted || connection != _connection) return;
      _release();
      setState(() {
        _connecting = false;
        _error = HostConnections.describe(context.l10n, error);
      });
      widget.onOffline();
      if (error is LoginFailure && error.cancelled) widget.onCancelled();
    }
  }

  bool handleBack() {
    final navigator = _navigator.currentState;
    if (navigator != null && navigator.canPop()) {
      unawaited(navigator.maybePop());
      return true;
    }
    return _browser.currentState?.backInDirectoryHistory() ?? false;
  }

  bool get transferring => _browser.currentState?.transferring == true;

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FileSessionScope(
    guard: guard,
    onSwitch: widget.onSwitch,
    onCycle: widget.onCycle,
    onActions: widget.onActions,
    onMenu: widget.onMenu,
    count: widget.count,
    child: Navigator(
      key: _navigator,
      requestFocus: false,
      onDidRemovePage: (_) {},
      pages: [
        MaterialPage<void>(
          key: const ValueKey('directory'),
          child: SftpPane(
            key: _browser,
            host: widget.host,
            label: widget.label,
            lease: _connecting ? null : _connection?.lease,
            requestedDirectory: _initial,
            isConnecting: _connecting,
            errorMessage: _error,
            onDirectory: widget.onDirectory,
            onUnavailable: widget.onOffline,
            onBack: widget.onBack,
            onReconnect: _connect,
            onFollowLog: (path) {
              final lease = _connection?.lease;
              final pane = _browser.currentContext;
              if (pane == null) return;
              if (lease == null) {
                showTermxToast(context, context.l10n.sftpOfflineCannotTail);
                return;
              }
              unawaited(
                openLogTail(
                  pane,
                  hostName: widget.host.name,
                  lease: lease,
                  path: path,
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}
