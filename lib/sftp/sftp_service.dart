import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart' show listEquals;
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
    this.isSymlink = false,
    this.isSpecialFile = false,
  });

  final String name;
  final String fullPath;
  final SftpEntryKind kind;
  final int sizeBytes;
  final String permissions;
  final DateTime? modifiedAt;
  final bool isSymlink;
  final bool isSpecialFile;

  bool get isDirectory => kind == SftpEntryKind.dir;
  bool get isHidden => name.startsWith('.');
  String get sizeLabel =>
      isDirectory || isSpecialFile ? '' : formatFileSize(sizeBytes);
  String modifiedLabel(TermxL10n l10n) =>
      formatLocalizedMtime(modifiedAt, l10n);
}

class SftpFileVersion {
  const SftpFileVersion({
    required this.modeValue,
    required this.modifyTime,
    required this.size,
    required this.userID,
    required this.groupID,
    this.contents,
  });

  final int? modeValue;
  final int? modifyTime;
  final int? size;
  final int? userID;
  final int? groupID;
  final Uint8List? contents;
}

class SftpReadResult {
  const SftpReadResult({
    required this.bytes,
    required this.totalBytes,
    required this.truncated,
    this.version,
  });

  final Uint8List bytes;
  final int totalBytes;
  final bool truncated;
  final SftpFileVersion? version;
}

class SftpCancelToken {
  bool _cancelled = false;
  final _listeners = <void Function()>[];

  bool get isCancelled => _cancelled;

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
    _listeners.clear();
  }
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

class SftpTransferCancelled implements Exception {
  const SftpTransferCancelled();
}

class SftpDirectoryNotEmpty implements Exception {
  const SftpDirectoryNotEmpty();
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
    SftpCancelToken? cancelToken,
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
    SftpFileVersion? expectedVersion,
  });
  Future<void> uploadFromFile(
    File source,
    String remotePath, {
    void Function(double progress)? onProgress,
    bool allowOverwrite = false,
    SftpCancelToken? cancelToken,
  });
  Future<void> makeDirectory(String path);
  Future<void> rename(String oldPath, String newPath);
  Future<void> remove(
    String path, {
    required bool isDirectory,
    bool isSymlink = false,
  });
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

  static const int maxSymlinkStatConcurrency = 8;

  @override
  Future<List<SftpEntry>> listDirectory(String path) async {
    final sftp = await _ensureClient();
    final norm = normalizeRemotePath(path);
    final raw = await _request(
      sftp,
      sftp.listdir(norm),
      const Duration(seconds: 10),
    );
    final validItems = <({SftpName item, String full})>[
      for (final item in raw)
        if (isRemoteFileName(item.filename))
          (item: item, full: joinRemotePath(norm, item.filename)),
    ];
    final symlinkIndices = <int>[
      for (var i = 0; i < validItems.length; i++)
        if (validItems[i].item.attr.isSymbolicLink) i,
    ];
    final resolvedAttrs = List<SftpFileAttrs>.generate(
      validItems.length,
      (i) => validItems[i].item.attr,
      growable: false,
    );
    if (symlinkIndices.isNotEmpty) {
      await runWithConcurrencyLimit<int>(
        symlinkIndices,
        concurrency: maxSymlinkStatConcurrency,
        task: (index) async {
          if (_closed || !lease.isAlive) return;
          try {
            resolvedAttrs[index] = await sftp
                .stat(validItems[index].full, followLink: true)
                .timeout(const Duration(seconds: 3));
          } catch (_) {
            // Keep lstat attributes for dangling or unreadable symlinks.
          }
        },
      );
    }
    final entries = <SftpEntry>[];
    for (var i = 0; i < validItems.length; i++) {
      final item = validItems[i].item;
      final full = validItems[i].full;
      final isSymlink = item.attr.isSymbolicLink;
      final effectiveAttr = resolvedAttrs[i];
      final isDir = effectiveAttr.isDirectory;
      final type = effectiveAttr.mode?.type;
      final isSpecial =
          type == SftpFileType.pipe ||
          type == SftpFileType.socket ||
          type == SftpFileType.blockDevice ||
          type == SftpFileType.characterDevice ||
          type == SftpFileType.whiteout ||
          (isSymlink && effectiveAttr.isSymbolicLink);
      final size = effectiveAttr.size ?? 0;
      final perms = formatPermissions(
        item.attr.mode,
        isDirectory: isDir,
        isSymlink: isSymlink,
      );
      final mtimeSec = effectiveAttr.modifyTime;
      final mtime = mtimeSec != null
          ? DateTime.fromMillisecondsSinceEpoch(mtimeSec * 1000)
          : null;
      entries.add(
        SftpEntry(
          name: item.filename,
          fullPath: full,
          kind: isDir
              ? SftpEntryKind.dir
              : isSpecial
              ? SftpEntryKind.file
              : classifyFileKind(item.filename),
          sizeBytes: size,
          permissions: perms,
          modifiedAt: mtime,
          isSymlink: isSymlink,
          isSpecialFile: isSpecial,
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
    final lstat = await _request(sftp, sftp.stat(path, followLink: false));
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
        version: SftpFileVersion(
          modeValue: lstat.mode?.value,
          modifyTime: lstat.modifyTime,
          size: lstat.size,
          userID: lstat.userID,
          groupID: lstat.groupID,
          contents: truncated ? null : bytes,
        ),
      );
    } on TimeoutException {
      _resetClient(sftp);
      rethrow;
    } on SftpAbortError {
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
    SftpCancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) throw const SftpTransferCancelled();
    final sftp = await _ensureClient();
    final file = await _request(sftp, sftp.open(remotePath));
    RandomAccessFile? output;
    try {
      final stat = await _request(sftp, file.stat());
      final type = stat.mode?.type;
      if (type == SftpFileType.pipe ||
          type == SftpFileType.socket ||
          type == SftpFileType.blockDevice ||
          type == SftpFileType.characterDevice) {
        throw StateError('Cannot download special file');
      }
      final total = stat.size ?? 0;
      var received = 0;
      output = await destination.open(mode: FileMode.write);
      final chunks = StreamIterator(
        file.read().timeout(const Duration(seconds: 30)),
      );
      void stopReading() => chunks.cancel().ignore();
      cancelToken?.addListener(stopReading);
      try {
        while (await chunks.moveNext()) {
          final chunk = chunks.current;
          await output.writeFrom(chunk);
          received += chunk.length;
          if (total > 0) onProgress?.call((received / total).clamp(0.0, 1.0));
        }
        if (cancelToken?.isCancelled == true) {
          throw const SftpTransferCancelled();
        }
      } finally {
        cancelToken?.removeListener(stopReading);
        await chunks.cancel();
      }
      onProgress?.call(1.0);
    } on TimeoutException {
      _resetClient(sftp);
      rethrow;
    } on SftpAbortError {
      _resetClient(sftp);
      rethrow;
    } finally {
      try {
        await output?.close();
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
    onProgress?.call(0.25);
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
    SftpFileVersion? expectedVersion,
  }) async {
    final sftp = await _ensureClient();
    await _replaceRegularFile(sftp, path, (file) async {
      await _request(sftp, file.writeBytes(bytes), const Duration(seconds: 30));
    }, expectedVersion: expectedVersion);
    onProgress?.call(1);
  }

  Future<void> _replaceRegularFile(
    SftpClient sftp,
    String path,
    Future<void> Function(SftpFile) write, {
    SftpFileVersion? expectedVersion,
    SftpCancelToken? cancelToken,
  }) async {
    final handshake = await sftp.handshake;
    final original = await _request(sftp, sftp.stat(path, followLink: false));
    final mode = original.mode;
    if (handshake.extensions['posix-rename@openssh.com'] != '1' ||
        mode == null ||
        mode.type != SftpFileType.regularFile ||
        (mode.value & 0xc00) != 0) {
      throw const SftpSafeReplaceUnavailable();
    }
    if (expectedVersion != null &&
        (original.mode?.value != expectedVersion.modeValue ||
            original.modifyTime != expectedVersion.modifyTime ||
            original.size != expectedVersion.size ||
            original.userID != expectedVersion.userID ||
            original.groupID != expectedVersion.groupID)) {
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
      await write(file);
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
      final expectedContents = expectedVersion?.contents;
      if (expectedContents != null) {
        // SFTP v3 timestamps have one-second precision. Editors can otherwise
        // miss a same-size change made during that second.
        final currentContents = await readFilePreview(
          path,
          maxBytes: expectedContents.length,
        );
        if (currentContents.truncated ||
            !listEquals(currentContents.bytes, expectedContents)) {
          throw const SftpSafeReplaceUnavailable();
        }
      }
      final current = await _request(sftp, sftp.stat(path, followLink: false));
      if (current.mode?.value != mode.value ||
          current.modifyTime != original.modifyTime ||
          current.size != original.size ||
          current.userID != original.userID ||
          current.groupID != original.groupID) {
        throw const SftpSafeReplaceUnavailable();
      }
      if (cancelToken?.isCancelled == true) throw const SftpTransferCancelled();
      await _request(sftp, sftp.rename(temporaryPath, path));
    } catch (_) {
      await _removeIncompleteFile(temporaryPath);
      rethrow;
    }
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
    bool allowOverwrite = false,
    SftpCancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) throw const SftpTransferCancelled();
    final sftp = await _ensureClient();
    final total = await source.length();

    Future<void> streamInto(SftpFile file) async {
      final aborted = Completer<void>();
      Timer? timer;
      void resetTimeout() {
        timer?.cancel();
        timer = Timer(const Duration(seconds: 30), () {
          if (!aborted.isCompleted) {
            aborted.completeError(TimeoutException('SFTP upload stalled'));
          }
        });
      }

      void cancelWriter() {
        if (!aborted.isCompleted) {
          aborted.completeError(const SftpTransferCancelled());
        }
      }

      cancelToken?.addListener(cancelWriter);

      final writer = file.write(
        source.openRead().map(Uint8List.fromList),
        onProgress: (sent) {
          resetTimeout();
          if (total > 0) onProgress?.call((sent / total).clamp(0.0, 1.0));
        },
      );
      try {
        resetTimeout();
        await Future.any([writer.done, aborted.future]);
      } on TimeoutException {
        _resetClient(sftp);
        writer.abort().ignore();
        rethrow;
      } on SftpTransferCancelled {
        writer.abort().ignore();
        rethrow;
      } finally {
        cancelToken?.removeListener(cancelWriter);
        timer?.cancel();
      }
    }

    if (allowOverwrite) {
      await _replaceRegularFile(
        sftp,
        remotePath,
        streamInto,
        cancelToken: cancelToken,
      );
    } else {
      await _createExclusive(sftp, remotePath, streamInto);
    }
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
    var channelBroken = false;
    try {
      try {
        await write(file);
      } catch (error) {
        channelBroken = error is TimeoutException || error is SftpAbortError;
        rethrow;
      } finally {
        if (!channelBroken) {
          await _closeFile(sftp, file, reportFailure: true);
        }
      }
    } catch (_) {
      if (!channelBroken) {
        await _removeIncompleteFile(path);
      }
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
    try {
      await _request(sftp, sftp.mkdir(path));
    } on SftpStatusError catch (error, stack) {
      try {
        await _request(sftp, sftp.stat(path, followLink: false));
      } on SftpStatusError {
        Error.throwWithStackTrace(error, stack);
      }
      throw const SftpDestinationExists();
    }
  }

  @override
  Future<void> rename(String oldPath, String newPath) async {
    final sftp = await _ensureClient();
    var exists = false;
    try {
      await _request(sftp, sftp.stat(newPath, followLink: false));
      exists = true;
    } on SftpStatusError catch (error) {
      if (error.code != SftpStatusCode.noSuchFile) rethrow;
    }
    if (exists) throw const SftpDestinationExists();
    await _request(sftp, sftp.rename(oldPath, newPath));
  }

  @override
  Future<void> remove(
    String path, {
    required bool isDirectory,
    bool isSymlink = false,
  }) async {
    final sftp = await _ensureClient();
    if (isDirectory && !isSymlink) {
      try {
        await _request(sftp, sftp.rmdir(path));
      } on SftpStatusError catch (error, stack) {
        try {
          final children = await _request(sftp, sftp.listdir(path));
          final hasContent = children.any((c) => isRemoteFileName(c.filename));
          if (hasContent) throw const SftpDirectoryNotEmpty();
        } on SftpDirectoryNotEmpty {
          rethrow;
        } catch (_) {}
        Error.throwWithStackTrace(error, stack);
      }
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

/// Runs [task] over [items] with at most [concurrency] in-flight operations.
Future<void> runWithConcurrencyLimit<T>(
  List<T> items, {
  required Future<void> Function(T item) task,
  int concurrency = 8,
}) async {
  if (items.isEmpty) return;
  final workerCount = min(max(1, concurrency), items.length);
  var nextIndex = 0;
  Future<void> worker() async {
    while (nextIndex < items.length) {
      final current = items[nextIndex++];
      await task(current);
    }
  }

  await Future.wait(List.generate(workerCount, (_) => worker()));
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
    name.trim().isNotEmpty &&
    name != '.' &&
    name != '..' &&
    !name.contains('/') &&
    !RegExp(r'[\x00-\x1f\x7f]').hasMatch(name);

String normalizeRemotePath(String path) {
  final parts = <String>[];
  for (final segment in path.split('/')) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else {
      parts.add(segment);
    }
  }
  return '/${parts.join('/')}';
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

String formatPermissions(
  SftpFileMode? mode, {
  required bool isDirectory,
  bool isSymlink = false,
}) {
  if (mode == null) return '';
  final bits = mode.value & 0xFFF;
  final prefix = switch (mode.type) {
    SftpFileType.symbolicLink => 'l',
    SftpFileType.directory => 'd',
    SftpFileType.pipe => 'p',
    SftpFileType.socket => 's',
    SftpFileType.characterDevice => 'c',
    SftpFileType.blockDevice => 'b',
    _ => isSymlink ? 'l' : (isDirectory ? 'd' : '-'),
  };
  final buf = StringBuffer(prefix);
  buf.write((bits & 0x100) != 0 ? 'r' : '-');
  buf.write((bits & 0x080) != 0 ? 'w' : '-');
  buf.write(
    (bits & 0x800) != 0
        ? ((bits & 0x040) != 0 ? 's' : 'S')
        : ((bits & 0x040) != 0 ? 'x' : '-'),
  );
  buf.write((bits & 0x020) != 0 ? 'r' : '-');
  buf.write((bits & 0x010) != 0 ? 'w' : '-');
  buf.write(
    (bits & 0x400) != 0
        ? ((bits & 0x008) != 0 ? 's' : 'S')
        : ((bits & 0x008) != 0 ? 'x' : '-'),
  );
  buf.write((bits & 0x004) != 0 ? 'r' : '-');
  buf.write((bits & 0x002) != 0 ? 'w' : '-');
  buf.write(
    (bits & 0x200) != 0
        ? ((bits & 0x001) != 0 ? 't' : 'T')
        : ((bits & 0x001) != 0 ? 'x' : '-'),
  );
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
  final todayUtc = DateTime.utc(now.year, now.month, now.day);
  final dayUtc = DateTime.utc(dt.year, dt.month, dt.day);
  final diff = todayUtc.difference(dayUtc).inDays;
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  if (diff == 0) return '$hh:$mm';
  if (diff == 1) return l10n.yesterday;
  if (dt.year == now.year) return l10n.formatMonthDay(dt.month, dt.day);
  return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}
