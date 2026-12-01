import 'package:harness_mobile/src/platform/credential_store.dart';

/// An in-memory [SecretStore] whose availability the test controls.
final class FakeSecretStore implements SecretStore {
  FakeSecretStore({this.failure, this.label = 'test'});

  /// Thrown by every operation when set, to simulate a missing platform channel.
  final Object? failure;
  final String label;

  final Map<String, String> values = <String, String>{};
  int writes = 0;
  int deletes = 0;

  @override
  String get protectionLabel => label;

  @override
  Future<String?> read(String key) async {
    final error = failure;
    if (error != null) throw error;
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    final error = failure;
    if (error != null) throw error;
    writes++;
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    deletes++;
    values.remove(key);
  }
}
