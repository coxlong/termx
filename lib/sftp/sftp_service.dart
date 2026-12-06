import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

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
  String get modifiedLabel => formatLocalizedMtime(modifiedAt);
}

/// Abstract SFTP session interface so UI can talk to real SSH or in-memory test fakes.
abstract class SftpBackend {
  Future<String> resolveInitialPath();
  Future<List<SftpEntry>> listDirectory(String path);
  Future<Uint8List> readFileBytes(
    String path, {
    int maxBytes = 512 * 1024,
    void Function(double progress)? onProgress,
  });
  Future<void> writeFileBytes(
    String path,
    Uint8List bytes, {
    void Function(double progress)? onProgress,
  });
  Future<void> makeDirectory(String path);
  Future<void> close();
}

/// Real SFTP backend multiplexed over an authenticated [SshClientLease].
class SshSftpBackend implements SftpBackend {
  SshSftpBackend(this.lease);

  final SshClientLease lease;
  SftpClient? _client;
  Future<SftpClient>? _opening;

  Future<SftpClient> _ensureClient() async {
    if (!lease.isAlive) {
      throw StateError('SSH connection is closed');
    }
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
  Future<Uint8List> readFileBytes(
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
      final toRead = total > 0 && total < maxBytes ? total : maxBytes;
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
        if (builder.length >= maxBytes) break;
      }
      onProgress?.call(1.0);
      return builder.takeBytes();
    } finally {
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
      await file.writeBytes(bytes).timeout(const Duration(seconds: 20));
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

/// Saves downloaded bytes into the system temp folder under `termx-downloads/`.
Future<File> saveDownloadedBytes(String fileName, Uint8List bytes) async {
  final safeName = fileName.replaceAll(RegExp(r'[/\\]'), '_');
  final dir = Directory('${Directory.systemTemp.path}/termx-downloads');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  final out = File('${dir.path}/$safeName');
  return out.writeAsBytes(bytes, flush: true);
}

/// Filters hidden Unix dotfiles unless [showHidden] is enabled, then returns
/// directories first (alphabetical) followed by files sorted by [sortMode].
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

SftpEntryKind classifyFileKind(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.log') || lower.contains('.log.')) {
    return SftpEntryKind.log;
  }
  const imgExts = ['.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp', '.svg'];
  if (imgExts.any(lower.endsWith)) return SftpEntryKind.image;
  const arcExts = [
    '.tar.gz',
    '.tgz',
    '.tar.xz',
    '.tar.bz2',
    '.zip',
    '.gz',
    '.xz',
    '.7z',
    '.rar',
    '.deb',
    '.rpm',
  ];
  if (arcExts.any(lower.endsWith)) return SftpEntryKind.archive;
  const codeExts = [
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
    '.go',
    '.rs',
    '.ts',
    '.tsx',
    '.js',
    '.jsx',
    '.java',
    '.kt',
    '.c',
    '.h',
    '.cpp',
    '.css',
    '.html',
    '.xml',
    '.sql',
    '.md',
    '.txt',
    '.service',
    '.dockerfile',
  ];
  if (codeExts.any(lower.endsWith) ||
      lower == 'dockerfile' ||
      lower == 'makefile' ||
      lower == 'head' ||
      lower == 'config' ||
      lower.startsWith('.env') ||
      lower.startsWith('.git') ||
      lower.startsWith('.ht')) {
    return SftpEntryKind.code;
  }
  return SftpEntryKind.file;
}

String formatPermissions(SftpFileMode? mode, {required bool isDirectory}) {
  if (mode == null) return isDirectory ? 'drwxr-xr-x' : '-rw-r--r--';
  final lead = isDirectory
      ? 'd'
      : mode.type == SftpFileType.symbolicLink
      ? 'l'
      : '-';
  final buf = StringBuffer(lead)
    ..write(mode.userRead ? 'r' : '-')
    ..write(mode.userWrite ? 'w' : '-')
    ..write(mode.userExecute ? 'x' : '-')
    ..write(mode.groupRead ? 'r' : '-')
    ..write(mode.groupWrite ? 'w' : '-')
    ..write(mode.groupExecute ? 'x' : '-')
    ..write(mode.otherRead ? 'r' : '-')
    ..write(mode.otherWrite ? 'w' : '-')
    ..write(mode.otherExecute ? 'x' : '-');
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

String formatLocalizedMtime(DateTime? dt, {DateTime? now}) {
  if (dt == null) return '—';
  final ref = now ?? DateTime.now();
  final today = DateTime(ref.year, ref.month, ref.day);
  final day = DateTime(dt.year, dt.month, dt.day);
  final diffDays = today.difference(day).inDays;
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  if (diffDays == 0) return '$hh:$mm';
  if (diffDays == 1) return '昨天';
  return '${dt.month}月${dt.day}日';
}

/// Decodes UTF-8 safely for code/log preview; returns null if binary data.
String? tryDecodeTextPreview(Uint8List bytes) {
  if (bytes.isEmpty) return '';
  final sampleLen = bytes.length < 4096 ? bytes.length : 4096;
  var nulCount = 0;
  for (var i = 0; i < sampleLen; i++) {
    if (bytes[i] == 0) nulCount++;
  }
  if (nulCount > 0) return null;
  return utf8.decode(bytes, allowMalformed: true);
}

/// Pure-Dart SHA-256 hex digest for archive/binary verification without extra packages.
String computeSha256Hex(Uint8List data) {
  const k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];

  int rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xffffffff;

  var h0 = 0x6a09e667;
  var h1 = 0xbb67ae85;
  var h2 = 0x3c6ef372;
  var h3 = 0xa54ff53a;
  var h4 = 0x510e527f;
  var h5 = 0x9b05688c;
  var h6 = 0x1f83d9ab;
  var h7 = 0x5be0cd19;

  final bitLen = data.length * 8;
  final padLen = ((data.length + 9 + 63) ~/ 64) * 64;
  final msg = Uint8List(padLen)
    ..setRange(0, data.length, data)
    ..[data.length] = 0x80;
  final bd = ByteData.sublistView(msg);
  bd.setUint32(padLen - 8, (bitLen ~/ 0x100000000) & 0xffffffff);
  bd.setUint32(padLen - 4, bitLen & 0xffffffff);

  final w = Uint32List(64);
  for (var offset = 0; offset < padLen; offset += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = bd.getUint32(offset + i * 4);
    }
    for (var i = 16; i < 64; i++) {
      final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }

    var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
    for (var i = 0; i < 64; i++) {
      final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final temp1 = (h + s1 + ch + k[i] + w[i]) & 0xffffffff;
      final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xffffffff;
      h = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xffffffff;
    }

    h0 = (h0 + a) & 0xffffffff;
    h1 = (h1 + b) & 0xffffffff;
    h2 = (h2 + c) & 0xffffffff;
    h3 = (h3 + d) & 0xffffffff;
    h4 = (h4 + e) & 0xffffffff;
    h5 = (h5 + f) & 0xffffffff;
    h6 = (h6 + g) & 0xffffffff;
    h7 = (h7 + h) & 0xffffffff;
  }

  final words = [h0, h1, h2, h3, h4, h5, h6, h7];
  return words.map((x) => x.toRadixString(16).padLeft(8, '0')).join();
}
