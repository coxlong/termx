import 'dart:convert';
import 'dart:math';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Non-secret metadata for a shared SSH private key stored in [KeyVault].
/// The actual PEM private key material is stored exclusively in secure storage.
class StoredKeyProfile {
  const StoredKeyProfile({
    required this.id,
    required this.name,
    required this.keyType,
    required this.encrypted,
    required this.createdAt,
  });

  static String newId() {
    final random = Random.secure();
    return 'key-${base64UrlEncode(List.generate(12, (_) => random.nextInt(256)))}';
  }

  factory StoredKeyProfile.fromJson(Map<String, dynamic> json) =>
      StoredKeyProfile(
        id: json['id'] as String,
        name: json['name'] as String,
        keyType: (json['keyType'] as String?)?.trim().isNotEmpty == true
            ? json['keyType'] as String
            : 'SSH',
        encrypted: json['encrypted'] == true,
        createdAt:
            DateTime.tryParse((json['createdAt'] as String?) ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );

  final String id;
  final String name;
  final String keyType;
  final bool encrypted;
  final DateTime createdAt;

  StoredKeyProfile copyWith({String? name}) => StoredKeyProfile(
    id: id,
    name: name ?? this.name,
    keyType: keyType,
    encrypted: encrypted,
    createdAt: createdAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'keyType': keyType,
    'encrypted': encrypted,
    'createdAt': createdAt.toIso8601String(),
  };

  /// Infers a concise human-readable key type label from a PEM header.
  static String detectKeyType(String pem) {
    final firstLine = pem.trim().split('\n').first.toUpperCase();
    if (firstLine.contains('OPENSSH')) return 'OpenSSH';
    if (firstLine.contains('RSA')) return 'RSA';
    if (firstLine.contains('EC ')) return 'ECDSA';
    if (firstLine.contains('DSA')) return 'DSA';
    if (firstLine.contains('ENCRYPTED')) return 'PKCS#8';
    return 'SSH';
  }
}

/// Global reusable SSH private key vault backed by [SharedPreferencesAsync]
/// (non-secret metadata) and [FlutterSecureStorage] (PEM secrets).
class KeyVault {
  KeyVault({FlutterSecureStorage? secrets})
    : _secrets =
          secrets ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(resetOnError: false),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.unlocked_this_device,
            ),
          );

  static const _keysMetaKey = 'termx.key-vault.v1';

  late final _preferences = SharedPreferencesAsync();
  final FlutterSecureStorage _secrets;
  Future<void> _pendingSecretWrite = Future.value();

  String _secretKey(String id) => 'termx.key-vault.pem.v1.$id';

  Future<List<StoredKeyProfile>> loadKeys() async {
    final entries = await _preferences.getStringList(_keysMetaKey) ?? [];
    final keys = <StoredKeyProfile>[];
    for (final entry in entries) {
      try {
        final decoded = jsonDecode(entry);
        if (decoded is Map<String, dynamic>) {
          keys.add(StoredKeyProfile.fromJson(decoded));
        }
      } catch (_) {
        // Skip corrupt metadata entries cleanly.
      }
    }
    return keys;
  }

  Future<void> saveKeys(List<StoredKeyProfile> keys) => _preferences
      .setStringList(
        _keysMetaKey,
        keys.map((k) => jsonEncode(k.toJson())).toList(),
      );

  Future<StoredKeyProfile> addKey({
    required String name,
    required String pem,
  }) async {
    final normalized = pem.trim().replaceAll('\r\n', '\n');
    final encrypted = SSHKeyPair.isEncryptedPem(normalized);
    final profile = StoredKeyProfile(
      id: StoredKeyProfile.newId(),
      name: name.trim(),
      keyType: StoredKeyProfile.detectKeyType(normalized),
      encrypted: encrypted,
      createdAt: DateTime.now(),
    );
    await _writeSecret(_secretKey(profile.id), normalized);
    final current = await loadKeys();
    await saveKeys([...current, profile]);
    return profile;
  }

  Future<List<StoredKeyProfile>> renameKey(String id, String nextName) async {
    final trimmed = nextName.trim();
    final current = await loadKeys();
    final updated = [
      for (final item in current)
        if (item.id == id) item.copyWith(name: trimmed) else item,
    ];
    await saveKeys(updated);
    return updated;
  }

  Future<String?> readKeyPem(String id) async {
    await _pendingSecretWrite;
    return _secrets.read(key: _secretKey(id));
  }

  Future<List<StoredKeyProfile>> deleteKey(String id) async {
    await _writeSecret(_secretKey(id), null);
    final current = await loadKeys();
    final updated = current.where((k) => k.id != id).toList();
    await saveKeys(updated);
    return updated;
  }

  Future<void> _writeSecret(String key, String? value) {
    final write = _pendingSecretWrite.then(
      (_) => _secrets.write(key: key, value: value),
    );
    _pendingSecretWrite = write.catchError((Object _) {});
    return write;
  }
}
