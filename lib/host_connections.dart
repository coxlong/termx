import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:material_ui/material_ui.dart';

import 'connection_credentials.dart';
import 'host_store.dart';
import 'key_vault.dart';
import 'l10n/termx_l10n.dart';
import 'ssh_connection.dart';
import 'terminal/terminal_sheets.dart';
import 'ui/common_widgets.dart';

class LoginFailure implements Exception {
  const LoginFailure(this.message, {this.cancelled = false});
  final String message;
  final bool cancelled;
}

typedef PromptQueue = Future<T?> Function<T>(Future<T?> Function() show);

/// One authentication policy for terminals, file browsers and transient probes.
/// The pool never owns a reference. Closing the last consumer closes the socket.
class HostConnections {
  HostConnections({
    required this.store,
    required this.prompt,
    this.keyVault,
    this.create = SshConnection.new,
  });

  final HostStore store;
  final KeyVault? keyVault;
  final PromptQueue prompt;
  final SshConnection Function() create;
  final _credentials =
      <String, ({HostProfile host, ConnectionCredentials value})>{};
  final _keys = <String, ({HostProfile host, String pem})>{};
  final _leases = <String, ({HostProfile host, SshClientLease lease})>{};
  final _opening = <String, Future<void>>{};

  void prime(HostProfile host, ConnectionCredentials value) {
    _credentials[host.id] = (host: host, value: value);
  }

  void primeKey(HostProfile host, String pem) {
    _keys[host.id] = (host: host, pem: pem);
  }

  bool hasCredentials(String id) =>
      _credentials.containsKey(id) || _keys.containsKey(id);

  void clear(String id) {
    _credentials.remove(id);
    _keys.remove(id);
    _leases.remove(id);
  }

  ConnectionCredentials? _read(HostProfile host) {
    final saved = _credentials[host.id];
    return saved != null && saved.host.hasSameConnectionAs(host)
        ? saved.value
        : null;
  }

  String? _consume(HostProfile host) {
    final saved = _keys.remove(host.id);
    return saved != null && saved.host.hasSameConnectionAs(host)
        ? saved.pem
        : null;
  }

  Future<void> connect(
    BuildContext context,
    HostProfile host,
    SshConnection connection, {
    bool allowPrompt = true,
    bool forcePrompt = false,
    bool reuse = true,
    bool cacheCredentials = true,
    ValueChanged<SshConnectStage>? onStage,
  }) async {
    // Queue concurrent opens for the same profile so they can share one login.
    while (_opening.containsKey(host.id)) {
      await _opening[host.id];
    }
    if (!context.mounted || connection.isClosed) return;
    final shared = _leases[host.id];
    if (reuse &&
        !forcePrompt &&
        shared != null &&
        shared.host.hasSameConnectionAs(host) &&
        shared.lease.isAlive) {
      connection.share(shared.lease, host.sshTarget);
      return;
    }
    final done = Completer<void>();
    _opening[host.id] = done.future;
    try {
      await _login(
        context,
        host,
        connection,
        allowPrompt,
        forcePrompt,
        cacheCredentials,
        onStage,
      );
      final lease = connection.lease;
      if (connection.isClosed || lease == null || !context.mounted) return;
      _leases[host.id] = (host: host, lease: lease);
      void forget() {
        if (identical(_leases[host.id]?.lease, lease)) _leases.remove(host.id);
      }

      unawaited(
        lease.client.done.then<void>(
          (_) => forget(),
          onError: (Object _) => forget(),
        ),
      );
    } finally {
      _opening.remove(host.id);
      done.complete();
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
          if (keys.isNotEmpty) return ConnectionCredentials.key(keys, null);
        }
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Future<void> _login(
    BuildContext context,
    HostProfile host,
    SshConnection connection,
    bool allowPrompt,
    bool forcePrompt,
    bool cacheCredentials,
    ValueChanged<SshConnectStage>? onStage, [
    String? initialError,
  ]) async {
    final l10n = context.l10n;
    String? savedKey;
    String? savedPassword;
    try {
      if (host.authMethod == AuthMethod.privateKey) {
        if (host.keyId != null && keyVault != null) {
          savedKey = await keyVault!.readKeyPem(host.keyId!);
        }
        savedKey ??= await store.readPrivateKey(host) ?? _consume(host);
      } else {
        savedPassword = await store.readPassword(host);
      }
    } catch (_) {
      throw LoginFailure(l10n.connectionFailed);
    }
    if (!context.mounted || connection.isClosed) return;

    var usedAutoCredentials = false;
    ConnectionCredentials? credentials;
    if (!forcePrompt && initialError == null) {
      credentials =
          await _tryAutoCredentials(
            host,
            savedKey: savedKey,
            savedPassword: savedPassword,
          ) ??
          _read(host);
      usedAutoCredentials = credentials != null;
    }
    if (!context.mounted || connection.isClosed) return;

    if (credentials == null && !allowPrompt) {
      throw LoginFailure(l10n.disconnectedInBackground, cancelled: true);
    }

    credentials ??= await prompt(() async {
      if (!context.mounted || connection.isClosed) return null;
      return showCredentialsSheet(
        context,
        host: host,
        savedPrivateKey: savedKey,
        savedPassword: savedPassword,
        initialError: initialError,
        allowRemember: !host.isTemporary,
      );
    });
    if (!context.mounted || connection.isClosed) return;
    if (credentials == null) {
      throw LoginFailure(l10n.disconnected, cancelled: true);
    }

    String? verificationError;
    try {
      await connection.authenticate(
        host: host,
        password: credentials.password,
        keys: credentials.keys,
        onStage: onStage,
        verifyHost: (type, fingerprint) async {
          if (!context.mounted || connection.isClosed) return false;

          String? known;
          try {
            known = await store.readFingerprint(host);
            if (!context.mounted || connection.isClosed) return false;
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
          return await prompt(() async {
                if (!context.mounted || connection.isClosed) return false;
                try {
                  final recheck = await store.readFingerprint(host);
                  if (!context.mounted || connection.isClosed) return false;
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
                  if (!context.mounted || connection.isClosed) return false;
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
                return context.mounted && !connection.isClosed;
              }) ??
              false;
        },
      );
      if (!context.mounted || connection.isClosed) {
        return;
      }

      if (cacheCredentials) prime(host, credentials);
      if (!host.isTemporary && credentials.pemToRemember != null) {
        unawaited(_rememberKey(context, host, credentials.pemToRemember!));
      }
      if (!host.isTemporary &&
          credentials.rememberPassword &&
          credentials.password != null) {
        unawaited(_rememberPassword(context, host, credentials.password!));
      } else if (!host.isTemporary && credentials.forgetSavedPassword) {
        unawaited(store.forgetPassword(host).catchError((Object _) {}));
      }
    } catch (error) {
      if (!context.mounted || connection.isClosed) return;
      if (verificationError != null) throw LoginFailure(verificationError!);
      if (usedAutoCredentials && error is SSHAuthError) {
        clear(host.id);
        if (allowPrompt) {
          return _login(
            context,
            host,
            connection,
            true,
            true,
            cacheCredentials,
            onStage,
            l10n.authFailed,
          );
        }
      }
      rethrow;
    }
  }

  Future<void> _rememberKey(
    BuildContext context,
    HostProfile host,
    String pem,
  ) async {
    try {
      await store.rememberPrivateKey(host, pem);
    } catch (_) {
      if (context.mounted) showTermxToast(context, context.l10n.saveFailed);
    }
  }

  Future<void> _rememberPassword(
    BuildContext context,
    HostProfile host,
    String password,
  ) async {
    try {
      await store.rememberPassword(host, password);
    } catch (_) {
      if (context.mounted) showTermxToast(context, context.l10n.saveFailed);
    }
  }

  static String describe(TermxL10n l10n, Object error) {
    return switch (error) {
      LoginFailure() => error.message,
      SSHAuthError() => l10n.authFailed,
      SSHHostkeyError() => l10n.hostKeyRejected,
      TimeoutException() => l10n.connectionTimedOut,
      SocketException() || SSHSocketError() => l10n.connectionFailed,
      _ => l10n.disconnected,
    };
  }
}
