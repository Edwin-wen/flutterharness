import 'dart:convert';

import 'package:direct_llm/direct_llm.dart';

import 'credential_store.dart';

/// A stored Harness pairing: the launch URL, token included.
///
/// The **cookie is deliberately not stored**. A Harness cookie is spent by the
/// WebSocket it authorized, so it is worthless after the process exits; the
/// launch token is the durable credential.
final class PairingRecord {
  const PairingRecord({required this.launchUrl});

  /// The whole line the Host printed, token included.
  ///
  /// Kept as one string rather than two fields so restoring cannot produce a
  /// combination that never existed.
  final String launchUrl;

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

/// Reads and writes the Harness pairing slot.
final class PairingRepository {
  PairingRepository({SecretStore? store}) : _store = store ?? TieredSecretStore();

  final SecretStore _store;

  String get protectionLabel => _store.protectionLabel;
  SecretStore get store => _store;

  Future<PairingRecord?> read() async {
    final raw = await _store.read(SecretKeys.pairing);
    if (raw == null || raw.isEmpty) return null;
    try {
      return PairingRecord.fromJson(jsonDecode(raw));
    } on FormatException {
      await clear();
      return null;
    }
  }

  Future<void> save(String launchUrl) =>
      _store.write(SecretKeys.pairing, jsonEncode(PairingRecord(launchUrl: launchUrl).toJson()));

  Future<void> clear() => _store.delete(SecretKeys.pairing);
}

/// Reads and writes the direct-endpoint slot.
///
/// Holds an API key, so it uses the same secret storage as a Harness token
/// rather than plain preferences.
final class DirectConfigRepository {
  DirectConfigRepository({SecretStore? store}) : _store = store ?? TieredSecretStore();

  final SecretStore _store;

  String get protectionLabel => _store.protectionLabel;

  Future<DirectConfig?> read() async {
    final raw = await _store.read(SecretKeys.direct);
    if (raw == null || raw.isEmpty) return null;
    try {
      return DirectConfig.fromJson(jsonDecode(raw));
    } on FormatException {
      await clear();
      return null;
    }
  }

  Future<void> save(DirectConfig config) =>
      _store.write(SecretKeys.direct, jsonEncode(config.toJson()));

  Future<void> clear() => _store.delete(SecretKeys.direct);
}
