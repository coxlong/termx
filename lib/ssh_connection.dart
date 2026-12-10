import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import 'host_store.dart';
import 'l10n/termx_l10n.dart';

enum SshConnectStage {
  connectingSocket,
  verifyingHost,
  authenticating,
  openingSession;

  String labelOf(TermxL10n l10n) => switch (this) {
    SshConnectStage.connectingSocket => l10n.sshStageConnecting,
    SshConnectStage.verifyingHost => l10n.sshStageVerifying,
    SshConnectStage.authenticating => l10n.sshStageAuthenticating,
    SshConnectStage.openingSession => l10n.sshStageOpeningShell,
  };
}

class TmuxSessionInfo {
  const TmuxSessionInfo({
    required this.id,
    required this.name,
    this.windows = 1,
    this.attached = false,
  });

  final String id;
  final String name;
  final int windows;
  final bool attached;
}

final _tmuxSessionId = RegExp(r'^\$[0-9]+$');

String _escapeTmuxTrailingSemicolon(String name) =>
    // tmux interprets a trailing semicolon as a separator even in a quoted shell argument.
    name.endsWith(';') ? '${name.substring(0, name.length - 1)}\\;' : name;

/// Builds a command guaranteed to avoid shell injection across POSIX sh,
/// bash, zsh, fish, csh, and tcsh by transporting non-trivial arguments in
/// base64 (`[A-Za-z0-9+/=]`) into an explicit POSIX `sh -c`.
String buildShellSafeSingleArgCommand({
  required String commandPrefix,
  required String argument,
  String commandSuffix = '',
}) {
  if (isUniversalShellLiteral(argument) && !argument.startsWith('-')) {
    return '$commandPrefix ${quotePosixShellArgument(argument)}$commandSuffix';
  }
  final b64 = base64Encode(utf8.encode(argument));
  final script =
      'a=\$(printf %s "\$1" | (base64 -d 2>/dev/null || base64 -D)); $commandPrefix "\$a"$commandSuffix';
  return "exec sh -c '$script' _ $b64";
}

String buildTmuxCommand(
  String name, {
  bool enableMouse = true,
  bool enableOscPassthrough = false,
}) {
  final argument = _escapeTmuxTrailingSemicolon(name);
  final commands = [
    '',
    if (enableMouse) 'set-option -q mouse on',
    if (enableOscPassthrough) 'set-option -qw allow-passthrough on',
  ];
  if (isUniversalShellLiteral(argument) && !argument.startsWith('-')) {
    final quoted = quotePosixShellArgument(argument);
    return 'exec tmux new-session -A -s $quoted${commands.join(" ';' ")}';
  }
  final b64 = base64Encode(utf8.encode(argument));
  final suffix = commands.join(' ";" ');
  final script =
      's=\$(printf %s "\$1" | (base64 -d 2>/dev/null || base64 -D)); exec tmux new-session -A -s "\$s"$suffix';
  return "exec sh -c '$script' _ $b64";
}

/// Reference-counted SSH client wrapper so multiple tabs on the same host
/// can multiplex sessions over one authenticated SSH transport.
class SshClientLease {
  SshClientLease(this.client, {required this.target});

  final SSHClient client;
  final SshTarget target;
  int _refCount = 1;
  bool _disposed = false;
  bool _dead = false;

  bool get isAlive => !_disposed && !_dead && _refCount > 0 && !client.isClosed;

  bool retain() {
    if (!isAlive) return false;
    _refCount++;
    return true;
  }

  void markDead() {
    if (_dead) return;
    _dead = true;
    if (!client.isClosed) {
      unawaited(client.close().catchError((Object _) {}));
    }
  }

  Future<void> release() async {
    if (_disposed) return;
    _refCount--;
    if (_refCount <= 0) {
      _disposed = true;
      if (!client.isClosed) {
        await client.close();
      }
    }
  }

  Future<bool> checkAlive() async {
    if (!isAlive) return false;
    try {
      await client.ping().timeout(const Duration(milliseconds: 2500));
      if (client.isClosed) {
        markDead();
        return false;
      }
      return true;
    } catch (_) {
      markDead();
      return false;
    }
  }
}

/// Owns one SSH exec channel, including a channel that opens after cancellation.
class SshCommand {
  SshCommand(this.client, this.command);

  final SSHClient client;
  final String command;
  final _cancelled = Completer<void>();
  final _subscriptions = <StreamSubscription<Object?>>[];
  SSHSession? _session;
  bool _started = false;

  Future<SSHRunResult> run({
    Duration? timeout,
    void Function(String)? onOutput,
  }) async {
    if (_started || _cancelled.isCompleted) {
      throw StateError('SSH command has already run or been cancelled');
    }
    _started = true;
    final stdout = BytesBuilder(copy: false);
    final stderr = BytesBuilder(copy: false);
    final output = BytesBuilder(copy: false);
    Future<void> read(Stream<Uint8List> stream, BytesBuilder target) {
      final done = Completer<void>();
      final subscription = onOutput != null
          ? const Utf8Decoder(allowMalformed: true)
                .bind(stream)
                .listen(
                  (chunk) {
                    try {
                      onOutput(chunk);
                    } catch (error, stack) {
                      if (!done.isCompleted) done.completeError(error, stack);
                    }
                  },
                  onDone: () {
                    if (!done.isCompleted) done.complete();
                  },
                  onError: (Object error, StackTrace stack) {
                    if (!done.isCompleted) done.completeError(error, stack);
                  },
                  cancelOnError: true,
                )
          : stream.listen(
              (chunk) {
                if (output.length + chunk.length > 1024 * 1024) {
                  if (!done.isCompleted) {
                    done.completeError(
                      StateError('SSH command output limit exceeded'),
                    );
                  }
                  return;
                }
                output.add(chunk);
                target.add(chunk);
              },
              onDone: () {
                if (!done.isCompleted) done.complete();
              },
              onError: (Object error, StackTrace stack) {
                if (!done.isCompleted) done.completeError(error, stack);
              },
              cancelOnError: true,
            );
      _subscriptions.add(subscription);
      return done.future;
    }

    Future<SSHRunResult> execute() async {
      final session = await client
          .execute(command)
          .then((session) {
            if (_cancelled.isCompleted) {
              session.close();
              throw StateError('SSH command cancelled');
            }
            _session = session;
            return session;
          })
          .timeout(timeout ?? const Duration(seconds: 10));
      await Future.wait([
        read(session.stdout, stdout),
        read(session.stderr, stderr),
        session.done,
      ], eagerError: true);
      return SSHRunResult(
        output: output.takeBytes(),
        stdout: stdout.takeBytes(),
        stderr: stderr.takeBytes(),
        exitCode: session.exitCode,
        exitSignal: session.exitSignal,
      );
    }

    try {
      final result = Future.any<SSHRunResult>([
        execute(),
        _cancelled.future.then<SSHRunResult>((_) {
          throw StateError('SSH command cancelled');
        }),
      ]);
      return await (timeout == null ? result : result.timeout(timeout));
    } finally {
      close();
    }
  }

  void close({bool sendTerm = false}) {
    if (_cancelled.isCompleted) return;
    _cancelled.complete();
    for (final subscription in _subscriptions) {
      subscription.cancel().ignore();
    }
    _subscriptions.clear();
    final session = _session;
    _session = null;
    if (session != null) {
      if (sendTerm) {
        try {
          session.kill(SSHSignal.TERM);
        } catch (_) {}
      }
      session.close();
    }
  }
}

class SshConnection {
  SshClientLease? _lease;
  SSHSession? _session;
  final _commands = <SshCommand>{};
  bool _closed = false;

  int? get exitCode => _session?.exitCode;
  SSHSessionExitSignal? get exitSignal => _session?.exitSignal;
  SshClientLease? get lease => _lease?.isAlive == true ? _lease : null;
  bool get isConnected =>
      !_closed && _session != null && _lease?.isAlive == true;

  Future<void> open({
    required HostProfile host,
    required Future<bool> Function(String type, String fingerprint) verifyHost,
    required SSHPtyConfig pty,
    String? tmuxSession,
    bool enableTmuxMouse = true,
    String? password,
    List<SSHKeyPair>? keys,
    void Function(SshConnectStage stage)? onStage,
  }) async {
    if (_closed) return;
    if (_lease != null) {
      throw StateError('SSH connection is already open');
    }
    onStage?.call(SshConnectStage.connectingSocket);
    final socket = await SSHSocket.connect(
      host.host,
      host.port,
      timeout: const Duration(seconds: 12),
    );
    if (_closed) {
      socket.destroy();
      return;
    }
    var kbdInteractiveAttempted = false;
    final client = SSHClient(
      socket,
      username: host.username,
      onVerifyHostKey: (type, fingerprint) async {
        onStage?.call(SshConnectStage.verifyingHost);
        final accepted = await verifyHost(type, ascii.decode(fingerprint));
        if (accepted && !_closed) {
          onStage?.call(SshConnectStage.authenticating);
        }
        return accepted;
      },
      onPasswordRequest: password == null ? null : () => password,
      onUserInfoRequest: password == null
          ? null
          : (request) {
              if (request.prompts.isEmpty) return const <String>[];
              if (kbdInteractiveAttempted) return null;
              if (request.prompts.length == 1 && !request.prompts.first.echo) {
                kbdInteractiveAttempted = true;
                return <String>[password];
              }
              return null;
            },
      identities: keys,
      keepAliveInterval: const Duration(seconds: 15),
      handshakeTimeout: const Duration(seconds: 60),
      authTimeout: const Duration(seconds: 20),
      pipelineChannelRequests: true,
    );
    final lease = SshClientLease(client, target: host.sshTarget);
    _lease = lease;
    await client.authenticated;
    if (_closed) return;
    await _openChannel(
      client,
      pty: pty,
      tmuxSession: tmuxSession,
      enableTmuxMouse: enableTmuxMouse,
      enableOscPassthrough: host.remoteNotifications,
      onStage: onStage,
    );
  }

  Future<void> openOnLease({
    required SshClientLease lease,
    required SshTarget target,
    required SSHPtyConfig pty,
    String? tmuxSession,
    bool enableTmuxMouse = true,
    bool enableOscPassthrough = false,
    void Function(SshConnectStage stage)? onStage,
  }) async {
    if (_closed) return;
    if (_lease != null) {
      throw StateError('SSH connection is already open');
    }
    if (lease.target != target) {
      throw StateError('SSH transport belongs to a different target');
    }
    if (!lease.retain()) {
      throw StateError('SSH transport is closed');
    }
    _lease = lease;
    if (_closed) {
      await lease.release();
      _lease = null;
      return;
    }
    try {
      await _openChannel(
        lease.client,
        pty: pty,
        tmuxSession: tmuxSession,
        enableTmuxMouse: enableTmuxMouse,
        enableOscPassthrough: enableOscPassthrough,
        onStage: onStage,
      );
    } on TimeoutException {
      lease.markDead();
      rethrow;
    }
  }

  Future<void> _openChannel(
    SSHClient client, {
    required SSHPtyConfig pty,
    required String? tmuxSession,
    required bool enableTmuxMouse,
    required bool enableOscPassthrough,
    void Function(SshConnectStage stage)? onStage,
  }) async {
    onStage?.call(SshConnectStage.openingSession);
    var expired = false;
    final opening = tmuxSession == null
        ? client.shell(pty: pty)
        : client.execute(
            buildTmuxCommand(
              tmuxSession,
              enableMouse: enableTmuxMouse,
              enableOscPassthrough: enableOscPassthrough,
            ),
            pty: pty,
          );
    await opening
        .then((session) {
          if (_closed || expired) {
            session.close();
          } else {
            _session = session;
          }
        })
        .timeout(
          const Duration(seconds: 15),
          onTimeout: () {
            expired = true;
            throw TimeoutException('Opening SSH channel timed out');
          },
        );
  }

  Future<SSHRunResult> _runTmux(String command) async {
    final client = _lease?.client;
    if (client == null || !isConnected) {
      throw StateError('SSH connection is closed');
    }
    final request = SshCommand(client, command);
    _commands.add(request);
    try {
      return await request.run(timeout: const Duration(seconds: 5));
    } finally {
      _commands.remove(request);
    }
  }

  Future<List<TmuxSessionInfo>> listTmuxSessions() async {
    final result = await _runTmux(
      "exec env LC_ALL=C tmux list-sessions -F '#{session_id}\t#{session_windows}\t#{session_attached}\t#{session_name}'",
    );
    if (result.exitCode != 0) {
      final error = utf8.decode(result.stderr, allowMalformed: true);
      if (result.exitCode == 1 &&
          (error.startsWith('no server running on ') ||
              (error.startsWith('error connecting to ') &&
                  error.trimRight().endsWith('(No such file or directory)')))) {
        return [];
      }
      throw StateError('Unable to list tmux sessions');
    }
    final lines = const LineSplitter().convert(
      utf8.decode(result.stdout, allowMalformed: true),
    );
    return lines.map(_parseTmuxSessionLine).nonNulls.toList();
  }

  Future<void> killTmuxSession(String id) async {
    if (!_tmuxSessionId.hasMatch(id)) {
      throw ArgumentError.value(id, 'id', 'Invalid tmux session ID');
    }
    final result = await _runTmux(
      'exec tmux kill-session -t ${quotePosixShellArgument(id)}',
    );
    if (result.exitCode != 0 || result.exitSignal != null) {
      throw StateError('Unable to terminate tmux session');
    }
  }

  Future<void> killNamedTmuxSession(String name) async {
    final sessions = await listTmuxSessions();
    final session = sessions
        .where((session) => session.name == name)
        .firstOrNull;
    if (session == null) throw StateError('tmux session no longer exists');
    await killTmuxSession(session.id);
  }

  Future<void> renameTmuxSession(String currentName, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty || validateTmuxSessionName(trimmed) != null) {
      throw ArgumentError.value(
        newName,
        'newName',
        'Invalid tmux session name',
      );
    }
    final sessions = await listTmuxSessions();
    final session = sessions
        .where((session) => session.name == currentName)
        .firstOrNull;
    if (session == null || !_tmuxSessionId.hasMatch(session.id)) {
      throw StateError('tmux session no longer exists');
    }
    final safeNewName = _escapeTmuxTrailingSemicolon(trimmed);
    final String command;
    if (isUniversalShellLiteral(safeNewName) && !safeNewName.startsWith('-')) {
      command =
          'exec tmux rename-session -t ${quotePosixShellArgument(session.id)} -- ${quotePosixShellArgument(safeNewName)}';
    } else {
      final b64 = base64Encode(utf8.encode(safeNewName));
      command =
          "exec sh -c 'a=\$(printf %s \"\$1\" | (base64 -d 2>/dev/null || base64 -D)); exec tmux rename-session -t \"\$2\" -- \"\$a\"' _ $b64 ${quotePosixShellArgument(session.id)}";
    }
    final result = await _runTmux(command);
    if (result.exitCode != 0 || result.exitSignal != null) {
      throw StateError('Unable to rename tmux session');
    }
  }

  Future<bool> checkAlive() async {
    final lease = _lease;
    if (lease == null || _closed) return false;
    return lease.checkAlive();
  }

  Future<void> readOutput(void Function(String) write) async {
    final session = _session;
    if (session == null) return;
    const decoder = Utf8Decoder(allowMalformed: true);
    final subs = <StreamSubscription<String>>[];
    Future<void> pipe(Stream<Uint8List> stream) {
      final done = Completer<void>();
      final sub = decoder.bind(stream).listen(
        write,
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
        onError: (Object error, StackTrace stack) {
          if (!done.isCompleted) done.completeError(error, stack);
        },
        cancelOnError: true,
      );
      subs.add(sub);
      return done.future;
    }

    try {
      await Future.wait([
        pipe(session.stdout),
        pipe(session.stderr),
      ], eagerError: true);
    } finally {
      for (final sub in subs) {
        sub.cancel().ignore();
      }
    }
    // Wait for CHANNEL_CLOSE so exit-status / exit-signal sent after EOF arrives.
    await session.done.timeout(const Duration(seconds: 2), onTimeout: () {});
  }

  void send(String data) {
    final session = _session;
    if (!isConnected || session == null) return;
    try {
      session.write(utf8.encode(data));
    } on SSHError {
      // Channel or transport closed concurrently; read loop handles disconnect.
    } on StateError {
      // Stdin stream closed concurrently.
    }
  }

  void resize(int columns, int rows, int width, int height) {
    final session = _session;
    if (!isConnected || session == null || columns <= 0 || rows <= 0) return;
    try {
      session.resizeTerminal(columns, rows, width, height);
    } on SSHError {
      // Channel terminated concurrently; ignore stale layout resize.
    } on StateError {
      // Channel closed concurrently.
    }
  }

  Future<void> close() async {
    _closed = true;
    final session = _session;
    final lease = _lease;
    _session = null;
    _lease = null;
    for (final command in _commands) {
      command.close();
    }
    _commands.clear();
    try {
      session?.close();
    } finally {
      await lease?.release();
    }
  }
}

TmuxSessionInfo? _parseTmuxSessionLine(String line) {
  final parts = line.split('\t');
  if (parts.length < 4 || !_tmuxSessionId.hasMatch(parts[0])) return null;
  final windows = int.tryParse(parts[1]);
  final attached = int.tryParse(parts[2]);
  if (windows == null || attached == null) return null;
  return TmuxSessionInfo(
    id: parts[0],
    name: parts.skip(3).join('\t'),
    windows: windows,
    attached: attached != 0,
  );
}
