import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n/termx_l10n.dart';

final _sshTargetPattern = RegExp(
  r'^([^@\s]+)@(\[[^\]]+\]|[^:\s]+)(?::(\d{1,5}))?$',
);
final _tmuxInvalidNamePattern = RegExp(r'[.:\x00-\x1f\x7f]');
final _usernameInvalidPattern = RegExp(r'[\s\x00-\x1f\x7f@]');

typedef ParsedSshTarget = ({String username, String host, int? port});
typedef SshTarget = ({String username, String host, int port});

String quotePosixShellArgument(String value) =>
    "'${value.replaceAll("'", "'\"'\"'")}'";

String? normalizeHostAddress(String input) {
  final value = input.trim();
  final host = value.startsWith('[') && value.endsWith(']')
      ? value.substring(1, value.length - 1)
      : value;
  final ip = InternetAddress.tryParse(host);
  if (ip != null) return ip.address;
  final name = host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
  if (name.length > 253 || name.contains('..')) return null;
  return RegExp(r'^[a-z0-9_](?:[a-z0-9._-]*[a-z0-9_])?$').hasMatch(name)
      ? name
      : null;
}

ParsedSshTarget? parseSshTarget(String input) {
  final match = _sshTargetPattern.firstMatch(input.trim());
  if (match == null) return null;
  final username = match.group(1)!;
  final host = normalizeHostAddress(match.group(2)!);
  final rawPort = match.group(3);
  final port = rawPort == null ? null : int.tryParse(rawPort);
  if (host == null) return null;
  if (rawPort != null && (port == null || port < 1 || port > 65535)) {
    return null;
  }
  return (username: username, host: host, port: port);
}

String? validateSshUsername(String? value, {TermxL10n? l10n}) {
  final trimmed = (value ?? '').trim();
  if (trimmed.isEmpty) return l10n?.validateUsernameEmpty ?? '请输入用户名';
  if (_usernameInvalidPattern.hasMatch(trimmed)) {
    return l10n?.validateUsernameWhitespace ?? '用户名不能包含空白、@ 或控制字符';
  }
  return null;
}

String? validateTmuxSessionName(String? value, {TermxL10n? l10n}) {
  final name = value?.trim() ?? '';
  if (_tmuxInvalidNamePattern.hasMatch(name)) {
    return l10n?.validateTmuxChars ?? '会话名不能包含句点、冒号或控制字符';
  }
  return null;
}

enum AuthMethod { password, privateKey }

class HostProfile {
  const HostProfile({
    required this.id,
    required this.name,
    required this.host,
    required this.port,
    required this.username,
    required this.authMethod,
    this.useTmuxByDefault = false,
    this.defaultTmuxSession = 'termx',
    this.pinned = false,
    this.lastConnectedAt,
    this.note,
  });

  static String newId() {
    final random = Random.secure();
    return base64UrlEncode(List.generate(18, (_) => random.nextInt(256)));
  }

  factory HostProfile.fromJson(Map<String, dynamic> json) {
    final rawTmux = (json['defaultTmuxSession'] as String?)?.trim();
    final rawNote = (json['note'] as String?)?.trim();
    final rawLast = json['lastConnectedAt'] as String?;
    return HostProfile(
      id: json['id'] as String,
      name: json['name'] as String,
      host: json['host'] as String,
      port: json['port'] as int,
      username: json['username'] as String,
      authMethod: AuthMethod.values.byName(json['authMethod'] as String),
      useTmuxByDefault: json['useTmuxByDefault'] == true,
      defaultTmuxSession: (rawTmux == null || rawTmux.isEmpty)
          ? 'termx'
          : rawTmux,
      pinned: json['pinned'] == true,
      lastConnectedAt: rawLast == null ? null : DateTime.tryParse(rawLast),
      note: (rawNote == null || rawNote.isEmpty) ? null : rawNote,
    );
  }

  final String id;
  final String name;
  final String host;
  final int port;
  final String username;
  final AuthMethod authMethod;
  final bool useTmuxByDefault;
  final String defaultTmuxSession;
  final bool pinned;
  final DateTime? lastConnectedAt;
  final String? note;

  bool get isTemporary => id.startsWith('quick-');
  String get endpoint => host.contains(':') ? '[$host]:$port' : '$host:$port';
  String get address => '$username@$endpoint';
  SshTarget get sshTarget => (username: username, host: host, port: port);

  bool hasSameConnectionAs(HostProfile other) =>
      sshTarget == other.sshTarget && authMethod == other.authMethod;

  String get sshCommand =>
      'ssh -p $port '
      '-l ${quotePosixShellArgument(username)} -- ${quotePosixShellArgument(host)}';
  String get effectiveTmuxSession {
    final trimmed = defaultTmuxSession.trim();
    return trimmed.isEmpty ? 'termx' : trimmed;
  }

  HostProfile copyWith({
    String? id,
    String? name,
    String? host,
    int? port,
    String? username,
    AuthMethod? authMethod,
    bool? useTmuxByDefault,
    String? defaultTmuxSession,
    bool? pinned,
    DateTime? lastConnectedAt,
    bool clearLastConnectedAt = false,
    String? note,
    bool clearNote = false,
  }) => HostProfile(
    id: id ?? this.id,
    name: name ?? this.name,
    host: host ?? this.host,
    port: port ?? this.port,
    username: username ?? this.username,
    authMethod: authMethod ?? this.authMethod,
    useTmuxByDefault: useTmuxByDefault ?? this.useTmuxByDefault,
    defaultTmuxSession: defaultTmuxSession ?? this.defaultTmuxSession,
    pinned: pinned ?? this.pinned,
    lastConnectedAt: clearLastConnectedAt
        ? null
        : (lastConnectedAt ?? this.lastConnectedAt),
    note: clearNote ? null : (note ?? this.note),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'host': host,
    'port': port,
    'username': username,
    'authMethod': authMethod.name,
    'useTmuxByDefault': useTmuxByDefault,
    'defaultTmuxSession': effectiveTmuxSession,
    'pinned': pinned,
    if (lastConnectedAt != null)
      'lastConnectedAt': lastConnectedAt!.toIso8601String(),
    if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
  };
}

class HostStore {
  late final _preferences = SharedPreferencesAsync();
  final _secrets = const FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  Future<void> _pendingSecretWrite = Future.value();

  static const _hostsKey = 'termx.hosts';

  Future<List<HostProfile>> loadHosts() async {
    final entries = await _preferences.getStringList(_hostsKey) ?? [];
    return [
      for (final entry in entries)
        HostProfile.fromJson(jsonDecode(entry) as Map<String, dynamic>),
    ];
  }

  Future<void> saveHosts(List<HostProfile> hosts) => _preferences.setStringList(
    _hostsKey,
    hosts.map((host) => jsonEncode(host.toJson())).toList(),
  );

  Future<String?> readPrivateKey(HostProfile host) async {
    await _pendingSecretWrite;
    return _secrets.read(key: _credentialKey('private-key', host));
  }

  Future<void> rememberPrivateKey(HostProfile host, String pem) =>
      _writeSecret(_credentialKey('private-key', host), pem);

  Future<void> forgetPrivateKey(HostProfile host) =>
      _forgetCredential('private-key', host);

  Future<String?> readPassword(HostProfile host) async {
    await _pendingSecretWrite;
    return _secrets.read(key: _credentialKey('password', host));
  }

  Future<void> rememberPassword(HostProfile host, String password) =>
      _writeSecret(_credentialKey('password', host), password);

  Future<void> forgetPassword(HostProfile host) =>
      _forgetCredential('password', host);

  String _credentialKey(String kind, HostProfile host) {
    final scope = jsonEncode([
      host.id,
      host.host,
      host.port,
      host.username,
      host.authMethod.name,
    ]);
    return 'termx.credentials.v2.$kind.${base64Url.encode(utf8.encode(scope))}';
  }

  Future<void> _forgetCredential(String kind, HostProfile host) async {
    await Future.wait([
      _writeSecret(_credentialKey(kind, host), null),
      _writeSecret('termx.$kind.${host.id}', null),
    ]);
  }

  String _fingerprintKey(HostProfile host) =>
      'termx.host-key.${host.endpoint.toLowerCase()}';

  Future<String?> readFingerprint(HostProfile host) async {
    await _pendingSecretWrite;
    return _secrets.read(key: _fingerprintKey(host));
  }

  Future<void> trustFingerprint(HostProfile host, String fingerprint) =>
      _writeSecret(_fingerprintKey(host), fingerprint);

  Future<void> forgetFingerprint(HostProfile host) =>
      _writeSecret(_fingerprintKey(host), null);

  Future<void> _writeSecret(String key, String? value) {
    final write = _pendingSecretWrite.then(
      (_) => _secrets.write(key: key, value: value),
    );
    _pendingSecretWrite = write.catchError((Object _) {});
    return write;
  }
}
