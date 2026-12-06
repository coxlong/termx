import 'dart:async';
import 'dart:io';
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
  String modifiedLabel(TermxL10n l10n) => formatLocalizedMtime(modifiedAt, l10n);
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
  Future<SftpClient>? _opening;

  Future<SftpClient> _ensureClient() async {
    if (!lease.isAlive) throw StateError('SSH connection is closed');
    if (_client != null) return _client!;
    return _opening ??= lease.client.sftp().then((sftp) {
      _client = sftp;
      return sftp;
    });
  }

  @override
  Future<String> resolveInitialPath() async {
    final sftp = await _ensureClient();
    try {
      final path = await sftp.absolute('.').timeout(const Duration(seconds: 6));
      return normalizeRemotePath(path);
    } catch (_) {
      return '/';
    }
  }

  @override
  Future<List<SftpEntry>> listDirectory(String path) async {
    final sftp = await _ensureClient();
    final norm = normalizeRemotePath(path);
    final raw = await sftp.listdir(norm).timeout(const Duration(seconds: 10));
    final entries = <SftpEntry>[];
    for (final item in raw) {
      final name = item.filename;
      if (name == '.' || name == '..') continue;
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
    final file = await sftp
        .open(path, mode: SftpFileOpenMode.read)
        .timeout(const Duration(seconds: 8));
    try {
      final stat = await file.stat();
      final total = stat.size ?? 0;
      final limit = maxBytes + 1;
      final toRead = total > 0 && total < limit ? total : limit;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in file.read(
        length: toRead,
        onProgress: (bytesRead) {
          if (toRead > 0) {
            onProgress?.call((bytesRead / toRead).clamp(0.0, 1.0));
          }
        },
      )) {
        builder.add(chunk);
        if (builder.length >= limit) break;
      }
      onProgress?.call(1.0);
      final raw = builder.takeBytes();
      final truncated = raw.length > maxBytes || (total > 0 && total > maxBytes);
      final bytes = raw.length > maxBytes
          ? Uint8List.sublistView(raw, 0, maxBytes)
          : raw;
      return SftpReadResult(
        bytes: bytes,
        totalBytes: total > 0 ? total : bytes.length,
        truncated: truncated,
      );
    } finally {
      await file.close();
    }
  }

  @override
  Future<void> downloadToFile(
    String remotePath,
    File destination, {
    void Function(double progress)? onProgress,
  }) async {
    final sftp = await _ensureClient();
    final file = await sftp
        .open(remotePath, mode: SftpFileOpenMode.read)
        .timeout(const Duration(seconds: 8));
    final sink = destination.openWrite();
    try {
      final stat = await file.stat();
      final total = stat.size ?? 0;
      var received = 0;
      await for (final chunk in file.read()) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress?.call((received / total).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
      onProgress?.call(1.0);
    } finally {
      await sink.close();
      await file.close();
    }
  }

  @override
  Future<void> writeFileBytes(
    String path,
    Uint8List bytes, {
    void Function(double progress)? onProgress,
  }) async {
    final sftp = await _ensureClient();
    final file = await sftp
        .open(
          path,
          mode:
              SftpFileOpenMode.create |
              SftpFileOpenMode.write |
              SftpFileOpenMode.truncate,
        )
        .timeout(const Duration(seconds: 8));
    try {
      onProgress?.call(0.18);
      await file.writeBytes(bytes).timeout(const Duration(seconds: 30));
      onProgress?.call(1.0);
    } finally {
      await file.close();
    }
  }

  @override
  Future<void> uploadFromFile(
    File source,
    String remotePath, {
    void Function(double progress)? onProgress,
  }) async {
    final sftp = await _ensureClient();
    final total = await source.length();
    final file = await sftp
        .open(
          remotePath,
          mode:
              SftpFileOpenMode.create |
              SftpFileOpenMode.write |
              SftpFileOpenMode.truncate,
        )
        .timeout(const Duration(seconds: 8));
    try {
      final stream = source.openRead().map(Uint8List.fromList);
      await file.write(
        stream,
        onProgress: (sent) {
          if (total > 0) {
            onProgress?.call((sent / total).clamp(0.0, 1.0));
          }
        },
      );
      onProgress?.call(1.0);
    } finally {
      await file.close();
    }
  }

  @override
  Future<void> makeDirectory(String path) async {
    final sftp = await _ensureClient();
    await sftp.mkdir(path).timeout(const Duration(seconds: 8));
  }

  @override
  Future<void> rename(String oldPath, String newPath) async {
    final sftp = await _ensureClient();
    await sftp.rename(oldPath, newPath).timeout(const Duration(seconds: 8));
  }

  @override
  Future<void> remove(String path, {required bool isDirectory}) async {
    final sftp = await _ensureClient();
    if (isDirectory) {
      await sftp.rmdir(path).timeout(const Duration(seconds: 8));
    } else {
      await sftp.remove(path).timeout(const Duration(seconds: 8));
    }
  }

  @override
  Future<void> close() async {
    final client = _client;
    _client = null;
    _opening = null;
    if (client != null) {
      try {
        await client.close();
      } catch (_) {}
    }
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

String normalizeRemotePath(String path) {
  final trimmed = path.trim();
  if (trimmed.isEmpty || trimmed == '/') return '/';
  final collapsed = trimmed.replaceAll(RegExp(r'/+'), '/');
  if (collapsed.length > 1 && collapsed.endsWith('/')) {
    return collapsed.substring(0, collapsed.length - 1);
  }
  return collapsed.startsWith('/') ? collapsed : '/$collapsed';
}

String joinRemotePath(String dir, String child) {
  final norm = normalizeRemotePath(dir);
  if (norm == '/') return '/$child';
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
