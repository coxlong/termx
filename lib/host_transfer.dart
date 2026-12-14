import 'dart:convert';

import 'host_store.dart';

/// Result of parsing a JSON or `~/.ssh/config` host import payload.
class HostImportPreview {
  const HostImportPreview({
    required this.added,
    required this.skippedDuplicates,
    required this.skippedInvalid,
  });

  final List<HostProfile> added;
  final int skippedDuplicates;
  final int skippedInvalid;

  bool get isEmpty => added.isEmpty;
}

/// Exports non-sensitive host metadata to pretty TermX JSON (excludes passwords,
/// private keys, and device-local IDs).
String exportHostsToJson(List<HostProfile> hosts) {
  final saved = hosts.where((h) => !h.isTemporary).toList(growable: false);
  final payload = <String, Object?>{
    'app': 'TermX',
    'version': 1,
    'hosts': [
      for (final h in saved)
        <String, Object?>{
          'name': h.name,
          'host': h.host,
          'port': h.port,
          'username': h.username,
          'authMethod': h.authMethod.name,
          'useTmuxByDefault': h.useTmuxByDefault,
          'defaultTmuxSession': h.effectiveTmuxSession,
          'pinned': h.pinned,
          if (h.note != null && h.note!.trim().isNotEmpty)
            'note': h.note!.trim(),
        },
    ],
  };
  return const JsonEncoder.withIndent('  ').convert(payload);
}

/// Exports non-sensitive host metadata to standard OpenSSH `~/.ssh/config` format.
String exportHostsToSshConfig(List<HostProfile> hosts) {
  final saved = hosts.where((h) => !h.isTemporary).toList(growable: false);
  final buf = StringBuffer();
  for (var i = 0; i < saved.length; i++) {
    final h = saved[i];
    if (i > 0) buf.writeln();
    final alias = _sanitizeSshAlias(h.name, fallback: h.host);
    buf.writeln('Host $alias');
    buf.writeln('  HostName ${h.host}');
    buf.writeln('  User ${h.username}');
    if (h.port != 22) {
      buf.writeln('  Port ${h.port}');
    }
  }
  return buf.toString().trimRight();
}

String _sanitizeSshAlias(String name, {required String fallback}) {
  final cleaned = name
      .trim()
      .replaceAll(RegExp(r'[\s*?#!]+'), '-')
      .replaceAll(RegExp(r'-{2,}'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return cleaned.isEmpty ? fallback : cleaned;
}

/// Parses either a TermX JSON export or an OpenSSH `~/.ssh/config` file and
/// deduplicates against [existing] by `(username, normalizedHost, port)`.
HostImportPreview parseImportedHosts(
  String raw, {
  List<HostProfile> existing = const [],
}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return const HostImportPreview(
      added: [],
      skippedDuplicates: 0,
      skippedInvalid: 0,
    );
  }

  final seenTargets = <String>{
    for (final h in existing) _targetKey(h.username, h.host, h.port),
  };

  final (
    candidates,
    invalidCount,
  ) = trimmed.startsWith('{') || trimmed.startsWith('[')
      ? _parseJsonHosts(trimmed)
      : _parseSshConfigHosts(trimmed);

  final added = <HostProfile>[];
  var dupes = 0;
  for (final candidate in candidates) {
    final key = _targetKey(candidate.username, candidate.host, candidate.port);
    if (seenTargets.contains(key)) {
      dupes++;
      continue;
    }
    seenTargets.add(key);
    added.add(candidate);
  }

  return HostImportPreview(
    added: added,
    skippedDuplicates: dupes,
    skippedInvalid: invalidCount,
  );
}

String _targetKey(String username, String host, int port) =>
    '$username@${host.toLowerCase()}:$port';

(List<HostProfile>, int) _parseJsonHosts(String raw) {
  final results = <HostProfile>[];
  var invalid = 0;
  try {
    final decoded = jsonDecode(raw);
    final List<Object?> items;
    if (decoded is List) {
      items = decoded;
    } else if (decoded is Map<String, dynamic> && decoded['hosts'] is List) {
      items = decoded['hosts'] as List<Object?>;
    } else {
      return (const [], 1);
    }
    for (final entry in items) {
      if (entry is! Map<String, dynamic>) {
        invalid++;
        continue;
      }
      const textKeys = [
        'host',
        'username',
        'name',
        'authMethod',
        'defaultTmuxSession',
        'note',
      ];
      if (textKeys.any((key) => entry[key] != null && entry[key] is! String)) {
        invalid++;
        continue;
      }
      final rawHost = (entry['host'] as String?)?.trim() ?? '';
      final normalizedHost = normalizeHostAddress(rawHost);
      final username = (entry['username'] as String?)?.trim() ?? '';
      final rawPort = entry['port'];
      final port = rawPort is int
          ? rawPort
          : (rawPort == null ? 22 : int.tryParse('$rawPort') ?? -1);
      if (normalizedHost == null ||
          validateSshUsername(username) != null ||
          port < 1 ||
          port > 65535) {
        invalid++;
        continue;
      }
      final rawName = (entry['name'] as String?)?.trim() ?? '';
      final authRaw = (entry['authMethod'] as String?)?.trim();
      final authMethod = authRaw == AuthMethod.privateKey.name
          ? AuthMethod.privateKey
          : AuthMethod.password;
      final rawTmux = (entry['defaultTmuxSession'] as String?)?.trim() ?? '';
      final validTmux =
          rawTmux.isNotEmpty && validateTmuxSessionName(rawTmux) == null
          ? rawTmux
          : 'termx';
      final rawNote = (entry['note'] as String?)?.trim();
      results.add(
        HostProfile(
          id: HostProfile.newId(),
          name: rawName.isEmpty ? normalizedHost : rawName,
          host: normalizedHost,
          port: port,
          username: username,
          authMethod: authMethod,
          useTmuxByDefault: entry['useTmuxByDefault'] == true,
          defaultTmuxSession: validTmux,
          pinned: entry['pinned'] == true,
          note: (rawNote == null || rawNote.isEmpty) ? null : rawNote,
        ),
      );
    }
  } catch (_) {
    return (const [], 1);
  }
  return (results, invalid);
}

class _SshBlock {
  _SshBlock(this.patterns);

  final List<String> patterns;
  String? hostName;
  String? user;
  int? port;
  bool hasIdentityFile = false;
}

(List<HostProfile>, int) _parseSshConfigHosts(String raw) {
  final blocks = <_SshBlock>[];
  _SshBlock? current;
  final defaults = _SshBlock(const ['*']);

  for (final rawLine in const LineSplitter().convert(raw)) {
    final line = _stripComment(rawLine).trim();
    if (line.isEmpty) continue;
    final (key, value) = _splitDirective(line);
    if (key == null || value == null || value.isEmpty) continue;
    final lowerKey = key.toLowerCase();
    if (lowerKey == 'host') {
      final patterns = _splitPatterns(value);
      if (patterns.length == 1 && patterns.first == '*') {
        current = defaults;
      } else {
        current = _SshBlock(patterns);
        blocks.add(current);
      }
      continue;
    }
    if (lowerKey == 'match') {
      current = null;
      continue;
    }
    final target = current ?? defaults;
    switch (lowerKey) {
      case 'hostname':
        target.hostName ??= _unquote(value);
      case 'user':
        target.user ??= _unquote(value);
      case 'port':
        target.port ??= int.tryParse(_unquote(value));
      case 'identityfile':
        target.hasIdentityFile = true;
    }
  }

  final results = <HostProfile>[];
  var invalid = 0;

  for (final block in blocks) {
    final concreteAliases = block.patterns
        .where(
          (p) => !p.startsWith('!') && !p.contains('*') && !p.contains('?'),
        )
        .toList();
    if (concreteAliases.isEmpty) continue;

    for (final alias in concreteAliases) {
      final rawHost = block.hostName ?? alias;
      final normalizedHost = normalizeHostAddress(rawHost);
      final user = block.user ?? defaults.user ?? 'root';
      final port = block.port ?? defaults.port ?? 22;
      if (normalizedHost == null ||
          validateSshUsername(user) != null ||
          port < 1 ||
          port > 65535) {
        invalid++;
        continue;
      }
      results.add(
        HostProfile(
          id: HostProfile.newId(),
          name: alias,
          host: normalizedHost,
          port: port,
          username: user,
          authMethod: (block.hasIdentityFile || defaults.hasIdentityFile)
              ? AuthMethod.privateKey
              : AuthMethod.password,
          useTmuxByDefault: true,
        ),
      );
    }
  }

  return (results, invalid);
}

String _stripComment(String line) {
  var inQuote = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (ch == '"') {
      inQuote = !inQuote;
    } else if (ch == '#' && !inQuote) {
      return line.substring(0, i);
    }
  }
  return line;
}

(String?, String?) _splitDirective(String line) {
  final match = RegExp(r'^([^\s=]+)(?:\s*=\s*|\s+)(.+)$').firstMatch(line);
  if (match == null) return (null, null);
  return (match.group(1), match.group(2)?.trim());
}

List<String> _splitPatterns(String value) => value
    .split(RegExp(r'\s+'))
    .map(_unquote)
    .where((s) => s.isNotEmpty)
    .toList();

String _unquote(String value) {
  final trimmed = value.trim();
  if (trimmed.length >= 2 &&
      ((trimmed.startsWith('"') && trimmed.endsWith('"')) ||
          (trimmed.startsWith("'") && trimmed.endsWith("'")))) {
    return trimmed.substring(1, trimmed.length - 1);
  }
  return trimmed;
}
