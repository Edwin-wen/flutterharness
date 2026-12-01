import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A stored pairing: the Host address plus the launch token that authorizes it.
///
/// The **cookie is deliberately not stored**. A Harness cookie is spent by the
/// WebSocket it authorized, so it is worthless after the process exits; the
/// launch token is the durable credential.
final class PairingRecord {
  const PairingRecord({required this.launchUrl});

  /// The whole line the Host printed, token included.
  ///
  /// Stored as one string rather than two fields so restoring cannot produce a
  /// combination that never existed.
  final String launchUrl;

  DateTime? get issuedAt => null;

  Map<String, Object?> toJson() => <String, Object?>{'launchUrl': launchUrl};

  static PairingRecord? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final launchUrl = json['launchUrl'];
    if (launchUrl is! String || launchUrl.isEmpty) return null;
    return PairingRecord(launchUrl: launchUrl);
  }

  /// Do not log this: it carries an owner-privileged token.
  @override
  String toString() => 'PairingRecord(<redacted>)';
}

/// Where a pairing is kept between launches.
abstract interface class CredentialStore {
  Future<PairingRecord?> read();
  Future<void> write(PairingRecord record);
  Future<void> clear();

  /// How the record is protected, for the settings UI to state plainly.
  String get protectionLabel;
}

/// Keychain on iOS, Keystore-backed storage on Android.
final class SecureCredentialStore implements CredentialStore {
  SecureCredentialStore({FlutterSecureStorage? storage})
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

  static const String _key = 'dsh.pairing.v1';

  final FlutterSecureStorage _storage;

  @override
  String get protectionLabel => '系统安全存储（Keychain / Keystore）';

  @override
  Future<PairingRecord?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) return null;
    return PairingRecord.fromJson(jsonDecode(raw));
  }

  @override
  Future<void> write(PairingRecord record) =>
      _storage.write(key: _key, value: jsonEncode(record.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// App-private file, for platforms with no secure-storage plugin.
///
/// This is **not** hardware-protected: another process that can read the app's
/// sandbox can read this. It is still per-app private on a stock device, which
/// is why it is an acceptable fallback rather than a plain-text dump in a shared
/// directory. The UI states which tier is in use so the user is not misled.
final class FileCredentialStore implements CredentialStore {
  FileCredentialStore({Directory? directory})
      : _directory = directory ?? Directory.systemTemp;

  static const String _fileName = 'dsh_pairing.json';

  final Directory _directory;

  @override
  String get protectionLabel => '应用私有文件（本平台无系统安全存储）';

  File get _file => File('${_directory.path}/$_fileName');

  @override
  Future<PairingRecord?> read() async {
    final file = _file;
    if (!await file.exists()) return null;
    try {
      return PairingRecord.fromJson(jsonDecode(await file.readAsString()));
    } on FormatException {
      // A truncated or corrupted record is not worth crashing over: drop it and
      // let the user pair again.
      await clear();
      return null;
    }
  }

  @override
  Future<void> write(PairingRecord record) async {
    final file = _file;
    await file.writeAsString(jsonEncode(record.toJson()), flush: true);
    // Best effort: on a stock device the sandbox already excludes other apps,
    // but an explicit mode keeps a shared/dev disk from being world-readable.
    try {
      await Process.run('chmod', <String>['600', file.path]);
    } on ProcessException {
      // Not available on every platform; the sandbox remains the real control.
    }
  }

  @override
  Future<void> clear() async {
    final file = _file;
    if (await file.exists()) await file.delete();
  }
}

/// Uses the best store the platform offers, falling back when it is absent.
///
/// The order matters: this app persists an owner-privileged token, so a platform
/// with a hardware-backed store must use it. The fallback exists because
/// OpenHarmony has no `flutter_secure_storage` implementation, and silently
/// failing to remember the pairing would be worse than storing it privately.
final class TieredCredentialStore implements CredentialStore {
  TieredCredentialStore({
    CredentialStore? secure,
    CredentialStore? fallback,
  })  : _secure = secure ?? SecureCredentialStore(),
        _fallback = fallback ?? FileCredentialStore();

  final CredentialStore _secure;
  final CredentialStore _fallback;

  CredentialStore? _active;

  /// The store that answered, once known. Null before the first use.
  CredentialStore? get active => _active;

  @override
  String get protectionLabel => _active?.protectionLabel ?? '未知';

  /// Probe and pick a tier.
  ///
  /// Called once at startup so the settings UI can report the truth before the
  /// user relies on it.
  Future<void> resolve() async {
    if (_active != null) return;
    try {
      // A read is the cheapest way to prove the channel is wired: a missing
      // implementation throws MissingPluginException here.
      await _secure.read();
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
  Future<PairingRecord?> read() async {
    await resolve();
    return _active!.read();
  }

  @override
  Future<void> write(PairingRecord record) async {
    await resolve();
    await _active!.write(record);
  }

  @override
  Future<void> clear() async {
    await resolve();
    // Clear both: a tier may have changed across an upgrade.
    await _active!.clear();
    if (!identical(_active, _fallback)) {
      await _fallback.clear();
    }
  }
}
