import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';

import '../l10n/termx_l10n.dart';
import '../ssh_connection.dart';

enum SftpEntryKind { dir, code, log, image, archive, file }

enum SftpSortMode { name, size }

class SftpEntry {
  const SftpEntry({
    required this.name,
    required this.fullPath,
    required this.kind,
    required this.sizeBytes,
    required this.permissions,
    this.modifiedAt,
  });

  final String name;
  final String fullPath;
  final SftpEntryKind kind;
  final int sizeBytes;
  final String permissions;
  final DateTime? modifiedAt;

  bool get isDirectory => kind == SftpEntryKind.dir;
  bool get isHidden => name.startsWith('.');
  String get sizeLabel => isDirectory ? '' : formatFileSize(sizeBytes);
  String modifiedLabel(TermxL10n l10n) =>
      formatLocalizedMtime(modifiedAt, l10n);
}

class SftpReadResult {
  const SftpReadResult({
    required this.bytes,
    required this.totalBytes,
    required this.truncated,
  });

  final Uint8List bytes;
  final int totalBytes;
  final bool truncated;
}

class PickedLocalFile {
  const PickedLocalFile({
    required this.name,
    required this.file,
    required this.sizeBytes,
  });

  final String name;
  final File file;
  final int sizeBytes;
}

/// Native platform bridge for local file picking and saving to public Downloads.
class DeviceFileTransfer {
  static const _channel = MethodChannel('io.github.coxlong.termx/files');

  static Future<PickedLocalFile?> pickLocalFile() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('pickFile');
      if (raw == null) return null;
      final name = raw['name'] as String?;
      final path = raw['path'] as String?;
      final size = (raw['size'] as num?)?.toInt() ?? 0;
      if (name == null || path == null) return null;
      return PickedLocalFile(name: name, file: File(path), sizeBytes: size);
    } on MissingPluginException {
      return null;
    }
  }

  static Future<String> saveDownloadedFile(
    File tempFile,
    String fileName,
  ) async {
    try {
      final location = await _channel.invokeMethod<String>('saveToDownloads', {
        'sourcePath': tempFile.path,
        'fileName': fileName,
      });
      try {
        if (await tempFile.exists()) await tempFile.delete();
      } catch (_) {}
      return location ?? 'Downloads/TermX';
    } on MissingPluginException {
      final safeName = fileName.replaceAll(RegExp(r'[/\\]'), '_');
      final dir = Directory('${Directory.systemTemp.path}/termx-downloads');
      if (!await dir.exists()) await dir.create(recursive: true);
      final dest = File('${dir.path}/$safeName');
      await tempFile.copy(dest.path);
      try {
        if (await tempFile.exists()) await tempFile.delete();
      } catch (_) {}
      return 'termx-downloads';
    }
  }
}

/// Abstract SFTP session interface for real SSH or in-memory test fakes.
class SftpDestinationExists implements Exception {
  const SftpDestinationExists();
}

class SftpSafeReplaceUnavailable implements Exception {
  const SftpSafeReplaceUnavailable();
}

abstract class SftpBackend {
  Future<String> resolveInitialPath();
  Future<List<SftpEntry>> listDirectory(String path);
  Future<SftpReadResult> readFilePreview(
    String path, {
    int maxBytes = 512 * 1024,
    void Function(double progress)? onProgress,
  });
  Future<void> downloadToFile(
    String remotePath,
    File destination, {
    void Function(double progress)? onProgress,
  });
  Future<void> createFileBytes(
    String path,
    Uint8List bytes, {
    void Function(double progress)? onProgress,
  });
  Future<void> writeFileBytes(
    String path,
    Uint8List bytes, {
    void Function(double progress)? onProgress,
  });
  Future<void> uploadFromFile(
    File source,
    String remotePath, {
    void Function(double progress)? onProgress,
  });
  Future<void> makeDirectory(String path);
  Future<void> rename(String oldPath, String newPath);
  Future<void> remove(String path, {required bool isDirectory});
  Future<void> close();
}

/// Real SFTP backend multiplexed over an authenticated [SshClientLease].
class SshSftpBackend implements SftpBackend {
  SshSftpBackend(this.lease);

  final SshClientLease lease;
  SftpClient? _client;
  SftpClient? _openingClient;
  Future<SftpClient>? _opening;
  bool _closed = false;

  Future<SftpClient> _ensureClient() async {
    if (_closed || !lease.isAlive) throw StateError('SSH connection is closed');
    if (_client case final client?) return client;
    final opening = _opening ??= _openClient();
    try {
      return await opening;
    } finally {
      if (identical(_opening, opening)) _opening = null;
    }
  }

  Future<SftpClient> _openClient() async {
    var expired = false;
    SftpClient? openingClient;
    try {
      final client = await lease.client
          .sftp()
          .then((client) async {
            if (_closed || expired) {
              client.close().ignore();
              throw StateError('SFTP channel opening was cancelled');
            }
            openingClient = _openingClient = client;
            await client.handshake;
            return client;
          })
          .timeout(const Duration(seconds: 10));
      if (_closed) throw StateError('SFTP channel is closed');
      return _client = client;
    } catch (_) {
      expired = true;
      openingClient?.close().ignore();
      rethrow;
    } finally {
      if (identical(_openingClient, openingClient)) _openingClient = null;
    }
  }

  Future<T> _request<T>(
    SftpClient client,
    Future<T> request, [
    Duration timeout = const Duration(seconds: 8),
  ]) async {
    try {
      return await request.timeout(timeout);
    } on TimeoutException {
      _resetClient(client);
      rethrow;
    } on SftpAbortError {
      _resetClient(client);
      rethrow;
    }
  }

  void _resetClient(SftpClient client) {
    if (identical(_client, client)) _client = null;
    client.close().ignore();
  }

  @override
  Future<String> resolveInitialPath() async {
    final sftp = await _ensureClient();
    try {
      return normalizeRemotePath(await _request(sftp, sftp.absolute('.')));
    } on SftpStatusError {
      return '/';
    }
  }

  @override
  Future<List<SftpEntry>> listDirectory(String path) async {
    final sftp = await _ensureClient();
    final norm = normalizeRemotePath(path);
    final raw = await _request(
      sftp,
      sftp.listdir(norm),
      const Duration(seconds: 10),
    );
    final entries = <SftpEntry>[];
    for (final item in raw) {
      final name = item.filename;
      if (!isRemoteFileName(name)) continue;
      final full = joinRemotePath(norm, name);
      final isDir = item.attr.isDirectory;
      final size = item.attr.size ?? 0;
      final perms = formatPermissions(item.attr.mode, isDirectory: isDir);
      final mtimeSec = item.attr.modifyTime;
      final mtime = mtimeSec != null
          ? DateTime.fromMillisecondsSinceEpoch(mtimeSec * 1000)
          : null;
      entries.add(
        SftpEntry(
          name: name,
          fullPath: full,
          kind: isDir ? SftpEntryKind.dir : classifyFileKind(name),
          sizeBytes: size,
          permissions: perms,
          modifiedAt: mtime,
        ),
      );
    }
    return entries;
  }

  @override
  Future<SftpReadResult> readFilePreview(
    String path, {
    int maxBytes = 512 * 1024,
    void Function(double progress)? onProgress,
  }) async {
    final sftp = await _ensureClient();
    final file = await _request(sftp, sftp.open(path));
    try {
      final stat = await _request(sftp, file.stat());
      final total = stat.size ?? 0;
      final limit = maxBytes + 1;
      final toRead = total > 0 && total < limit ? total : limit;
      final builder = BytesBuilder(copy: false);
      await for (final chunk
          in file
              .read(
                length: toRead,
                onProgress: (bytesRead) {
                  if (toRead > 0) {
                    onProgress?.call((bytesRead / toRead).clamp(0.0, 1.0));
                  }
                },
              )
              .timeout(const Duration(seconds: 30))) {
        builder.add(chunk);
        if (builder.length >= limit) break;
      }
      onProgress?.call(1.0);
      final raw = builder.takeBytes();
      final truncated =
          raw.length > maxBytes || (total > 0 && total > maxBytes);
      final bytes = raw.length > maxBytes
          ? Uint8List.sublistView(raw, 0, maxBytes)
          : raw;
      return SftpReadResult(
        bytes: bytes,
        totalBytes: total > 0 ? total : bytes.length,
        truncated: truncated,
      );
    } on TimeoutException {
      _resetClient(sftp);
      rethrow;
    } finally {
      await _closeFile(sftp, file);
    }
  }

  @override
  Future<void> downloadToFile(
    String remotePath,
    File destination, {
    void Function(double progress)? onProgress,
  }) async {
    final sftp = await _ensureClient();
    final file = await _request(sftp, sftp.open(remotePath));
    final sink = destination.openWrite();
    try {
      final stat = await _request(sftp, file.stat());
      final total = stat.size ?? 0;
      var received = 0;
      await for (final chunk in file.read().timeout(
        const Duration(seconds: 30),
      )) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress?.call((received / total).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
      onProgress?.call(1.0);
    } on TimeoutException {
      _resetClient(sftp);
      rethrow;
    } finally {
      try {
        await sink.close();
      } finally {
        await _closeFile(sftp, file);
      }
    }
  }

  @override
  Future<void> createFileBytes(
    String path,
    Uint8List bytes, {
    void Function(double progress)? onProgress,
  }) async {
    final sftp = await _ensureClient();
    await _createExclusive(sftp, path, (file) async {
      await _request(sftp, file.writeBytes(bytes), const Duration(seconds: 30));
    });
    onProgress?.call(1.0);
  }

  @override
  Future<void> writeFileBytes(
    String path,
    Uint8List bytes, {
    void Function(double progress)? onProgress,
  }) async {
    final sftp = await _ensureClient();
    final handshake = await sftp.handshake;
    final original = await _request(sftp, sftp.stat(path, followLink: false));
    final mode = original.mode;
    if (handshake.extensions['posix-rename@openssh.com'] != '1' ||
        mode == null ||
        mode.type != SftpFileType.regularFile ||
        (mode.value & 0xc00) != 0) {
      throw const SftpSafeReplaceUnavailable();
    }

    final suffix = List.generate(
      16,
      (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final temporaryPath = joinRemotePath(
      parentRemotePath(path),
      '.termx-$suffix',
    );
    await _createExclusive(sftp, temporaryPath, (file) async {
      await _request(
        sftp,
        file.setStat(SftpFileAttrs(mode: const SftpFileMode.value(0x180))),
      );
      await _request(sftp, file.writeBytes(bytes), const Duration(seconds: 30));
      final temporary = await _request(sftp, file.stat());
      if (temporary.userID != original.userID ||
          temporary.groupID != original.groupID) {
        await _request(
          sftp,
          file.setStat(
            SftpFileAttrs(userID: original.userID, groupID: original.groupID),
          ),
        );
      }
      await _request(sftp, file.setStat(SftpFileAttrs(mode: mode)));
    });
    try {
      final current = await _request(sftp, sftp.stat(path, followLink: false));
      if (current.mode?.value != mode.value ||
          current.modifyTime != original.modifyTime ||
          current.size != original.size ||
          current.userID != original.userID ||
          current.groupID != original.groupID) {
        throw const SftpSafeReplaceUnavailable();
      }
      await _request(sftp, sftp.rename(temporaryPath, path));
    } catch (_) {
      await _removeIncompleteFile(temporaryPath);
      rethrow;
    }
    onProgress?.call(1.0);
  }

  static final _random = Random.secure();
  static final _exclusiveWrite =
      SftpFileOpenMode.create |
      SftpFileOpenMode.write |
      SftpFileOpenMode.exclusive;

  @override
  Future<void> uploadFromFile(
    File source,
    String remotePath, {
    void Function(double progress)? onProgress,
  }) async {
    final sftp = await _ensureClient();
    final total = await source.length();
    await _createExclusive(sftp, remotePath, (file) async {
      final stalled = Completer<void>();
      Timer? timer;
      void resetTimeout() {
        timer?.cancel();
        timer = Timer(const Duration(seconds: 30), () {
          stalled.completeError(TimeoutException('SFTP upload stalled'));
        });
      }

      final writer = file.write(
        source.openRead().map(Uint8List.fromList),
        onProgress: (sent) {
          resetTimeout();
          if (total > 0) onProgress?.call((sent / total).clamp(0.0, 1.0));
        },
      );
      try {
        resetTimeout();
        await Future.any([writer.done, stalled.future]);
      } on TimeoutException {
        _resetClient(sftp);
        writer.abort().ignore();
        rethrow;
      } finally {
        timer?.cancel();
      }
    });
    onProgress?.call(1.0);
  }

  Future<void> _createExclusive(
    SftpClient sftp,
    String path,
    Future<void> Function(SftpFile file) write,
  ) async {
    final SftpFile file;
    try {
      file = await _request(sftp, sftp.open(path, mode: _exclusiveWrite));
    } on SftpStatusError catch (error, stack) {
      // SFTP v3 servers may report only a generic failure for an existing path.
      try {
        await _request(sftp, sftp.stat(path, followLink: false));
      } on SftpStatusError {
        Error.throwWithStackTrace(error, stack);
      }
      throw const SftpDestinationExists();
    }
    try {
      try {
        await write(file);
      } finally {
        await _closeFile(sftp, file, reportFailure: true);
      }
    } catch (_) {
      await _removeIncompleteFile(path);
      rethrow;
    }
  }

  Future<void> _closeFile(
    SftpClient sftp,
    SftpFile file, {
    bool reportFailure = false,
  }) async {
    try {
      await _request(sftp, file.close());
    } catch (_) {
      if (reportFailure) rethrow;
    }
  }

  Future<void> _removeIncompleteFile(String path) async {
    try {
      final sftp = await _ensureClient();
      await _request(sftp, sftp.remove(path));
    } catch (_) {
      // The original write or replacement failure remains the reported error.
    }
  }

  @override
  Future<void> makeDirectory(String path) async {
    final sftp = await _ensureClient();
    await _request(sftp, sftp.mkdir(path));
  }

  @override
  Future<void> rename(String oldPath, String newPath) async {
    final sftp = await _ensureClient();
    var exists = false;
    try {
      await _request(sftp, sftp.stat(newPath, followLink: false));
      exists = true;
    } on SftpStatusError {
      exists = false;
    }
    if (exists) throw const SftpDestinationExists();
    await _request(sftp, sftp.rename(oldPath, newPath));
  }

  @override
  Future<void> remove(String path, {required bool isDirectory}) async {
    final sftp = await _ensureClient();
    if (isDirectory) {
      await _request(sftp, sftp.rmdir(path));
    } else {
      await _request(sftp, sftp.remove(path));
    }
  }

  @override
  Future<void> close() async {
    _closed = true;
    _openingClient?.close().ignore();
    final client = _client;
    if (client != null) _resetClient(client);
  }
}

/// Filters hidden Unix dotfiles unless [showHidden] is enabled, then returns
/// directories first followed by files sorted by [sortMode].
List<SftpEntry> sortAndFilterSftpEntries(
  List<SftpEntry> entries, {
  required bool showHidden,
  required SftpSortMode sortMode,
}) {
  final visible = entries
      .where((e) => showHidden || !e.isHidden)
      .toList(growable: false);
  final dirs = visible.where((e) => e.isDirectory).toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  final files = visible.where((e) => !e.isDirectory).toList()
    ..sort((a, b) {
      if (sortMode == SftpSortMode.size) {
        final bySize = b.sizeBytes.compareTo(a.sizeBytes);
        if (bySize != 0) return bySize;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  return [...dirs, ...files];
}

bool isRemoteFileName(String name) =>
    name.isNotEmpty &&
    name != '.' &&
    name != '..' &&
    !name.contains('/') &&
    !name.contains(String.fromCharCode(0));

String normalizeRemotePath(String path) {
  if (path.isEmpty) return '/';
  var result = path.startsWith('/') ? path : '/$path';
  while (result.length > 1 && result.endsWith('/')) {
    result = result.substring(0, result.length - 1);
  }
  return result;
}

String joinRemotePath(String dir, String child) {
  final norm = normalizeRemotePath(dir);
  if (norm.endsWith('/')) return '$norm$child';
  return '$norm/$child';
}

String parentRemotePath(String path) {
  final norm = normalizeRemotePath(path);
  if (norm == '/') return '/';
  final idx = norm.lastIndexOf('/');
  if (idx <= 0) return '/';
  return norm.substring(0, idx);
}

List<({String label, String path})> buildBreadcrumbs(String path) {
  final norm = normalizeRemotePath(path);
  final crumbs = <({String label, String path})>[(label: '/', path: '/')];
  if (norm == '/') return crumbs;
  final parts = norm.substring(1).split('/');
  var acc = '';
  for (final part in parts) {
    if (part.isEmpty) continue;
    acc = '$acc/$part';
    crumbs.add((label: part, path: acc));
  }
  return crumbs;
}

SftpEntryKind classifyFileKind(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.log') || lower.contains('.log.')) {
    return SftpEntryKind.log;
  }
  if (_endsWithAny(lower, const [
    '.png',
    '.jpg',
    '.jpeg',
    '.gif',
    '.webp',
    '.bmp',
    '.ico',
  ])) {
    return SftpEntryKind.image;
  }
  if (_endsWithAny(lower, const [
    '.tar',
    '.gz',
    '.tgz',
    '.zip',
    '.xz',
    '.bz2',
    '.7z',
    '.rar',
    '.zst',
  ])) {
    return SftpEntryKind.archive;
  }
  if (_endsWithAny(lower, const [
        '.yml',
        '.yaml',
        '.json',
        '.toml',
        '.ini',
        '.conf',
        '.cfg',
        '.env',
        '.sh',
        '.bash',
        '.zsh',
        '.py',
        '.dart',
        '.js',
        '.ts',
        '.tsx',
        '.jsx',
        '.go',
        '.rs',
        '.java',
        '.kt',
        '.c',
        '.h',
        '.cpp',
        '.md',
        '.txt',
        '.xml',
        '.html',
        '.css',
        '.sql',
        '.service',
        '.dockerfile',
      ]) ||
      lower == 'dockerfile' ||
      lower == 'makefile' ||
      lower == '.env' ||
      lower == '.bashrc' ||
      lower == '.zshrc' ||
      lower == '.profile') {
    return SftpEntryKind.code;
  }
  return SftpEntryKind.file;
}

bool _endsWithAny(String s, List<String> suffixes) {
  for (final suffix in suffixes) {
    if (s.endsWith(suffix)) return true;
  }
  return false;
}

String formatPermissions(SftpFileMode? mode, {required bool isDirectory}) {
  if (mode == null) return isDirectory ? 'drwxr-xr-x' : '-rw-r--r--';
  final bits = mode.value & 0x1FF;
  final buf = StringBuffer(isDirectory ? 'd' : '-');
  const flags = [
    (0x100, 'r'),
    (0x080, 'w'),
    (0x040, 'x'),
    (0x020, 'r'),
    (0x010, 'w'),
    (0x008, 'x'),
    (0x004, 'r'),
    (0x002, 'w'),
    (0x001, 'x'),
  ];
  for (final (mask, ch) in flags) {
    buf.write((bits & mask) != 0 ? ch : '-');
  }
  return buf.toString();
}

String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String formatLocalizedMtime(DateTime? dt, TermxL10n l10n) {
  if (dt == null) return '';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(dt.year, dt.month, dt.day);
  final diff = today.difference(day).inDays;
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  if (diff == 0) return '$hh:$mm';
  if (diff == 1) return l10n.yesterday;
  if (dt.year == now.year) return l10n.formatMonthDay(dt.month, dt.day);
  return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}
