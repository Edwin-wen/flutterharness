import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Key/value storage for secrets, backed by whatever the platform can protect.
///
/// Values are opaque strings; callers own their own JSON. Two slots are in use:
/// a Harness pairing (a launch token) and a direct endpoint credential (an API
/// key). Both are owner-privileged, so neither may sit in plain preferences.
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);

  /// How values are protected, for a settings surface to state plainly.
  String get protectionLabel;
}

/// Keychain on iOS, Keystore-backed storage on Android.
final class SecureSecretStore implements SecretStore {
  SecureSecretStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              // v11 defaults to AES-GCM data with RSA-OAEP key wrapping backed
              // by the Keystore; no opt-in flag remains.
              iOptions: IOSOptions(
                // The app reconnects from the background when a turn finishes;
                // first-unlock access is what makes that possible.
                accessibility: KeychainAccessibility.first_unlock,
              ),
            );

  final FlutterSecureStorage _storage;

  @override
  String get protectionLabel => '系统安全存储（Keychain / Keystore）';

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// App-private file, for platforms with no secure-storage plugin.
///
/// This is **not** hardware-protected: another process that can read the app's
/// sandbox can read this. It is still per-app private on a stock device, which
/// is why it is an acceptable fallback rather than a plain-text dump in a shared
/// directory. The UI states which tier is in use so the user is not misled.
final class FileSecretStore implements SecretStore {
  FileSecretStore({Directory? directory}) : _directory = directory ?? Directory.systemTemp;

  final Directory _directory;

  @override
  String get protectionLabel => '应用私有文件（本平台无系统安全存储）';

  File _file(String key) => File('${_directory.path}/$key.json');

  @override
  Future<String?> read(String key) async {
    final file = _file(key);
    if (!await file.exists()) return null;
    final raw = await file.readAsString();
    if (raw.isEmpty) return null;
    // Stored wrapped so a corrupted file is detectable before it reaches a
    // caller that expects structured JSON.
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, Object?> ? decoded['value'] as String? : raw;
    } on FormatException {
      await delete(key);
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    final file = _file(key);
    await file.writeAsString(jsonEncode({'value': value}), flush: true);
    // Best effort: on a stock device the sandbox already excludes other apps,
    // but an explicit mode keeps a shared/dev disk from being world-readable.
    try {
      await Process.run('chmod', <String>['600', file.path]);
    } on ProcessException {
      // Not available on every platform; the sandbox remains the real control.
    }
  }

  @override
  Future<void> delete(String key) async {
    final file = _file(key);
    if (await file.exists()) await file.delete();
  }
}

/// Uses the best store the platform offers, falling back when it is absent.
///
/// The order matters: these values are owner-privileged, so a platform with a
/// hardware-backed store must use it. The fallback exists because OpenHarmony
/// has no `flutter_secure_storage` implementation, and silently forgetting a
/// pairing would be worse than storing it privately.
final class TieredSecretStore implements SecretStore {
  TieredSecretStore({SecretStore? secure, SecretStore? fallback})
      : _secure = secure ?? SecureSecretStore(),
        _fallback = fallback ?? FileSecretStore();

  final SecretStore _secure;
  final SecretStore _fallback;

  SecretStore? _active;

  /// The store that answered, once known.
  SecretStore? get active => _active;

  @override
  String get protectionLabel => _active?.protectionLabel ?? '未知';

  /// Probe and pick a tier.
  ///
  /// A read is the cheapest way to prove the channel is wired: a missing
  /// implementation throws MissingPluginException here, once, instead of failing
  /// a user action later.
  Future<void> resolve() async {
    if (_active != null) return;
    try {
      await _secure.read('__probe__');
      _active = _secure;
    } on MissingPluginException {
      _active = _fallback;
    } on PlatformException {
      _active = _fallback;
    } on UnsupportedError {
      _active = _fallback;
    }
  }

  @override
  Future<String?> read(String key) async {
    await resolve();
    return _active!.read(key);
  }

  @override
  Future<void> write(String key, String value) async {
    await resolve();
    await _active!.write(key, value);
  }

  @override
  Future<void> delete(String key) async {
    await resolve();
    // Delete from both: the tier may have changed across an upgrade.
    await _active!.delete(key);
    if (!identical(_active, _fallback)) await _fallback.delete(key);
  }
}

/// Storage keys, in one place so a migration can find them all.
abstract final class SecretKeys {
  /// A Harness pairing: the launch URL, token included.
  static const String pairing = 'dsh.pairing.v1';

  /// A direct model endpoint configuration.
  static const String direct = 'dsh.direct.v1';
}
