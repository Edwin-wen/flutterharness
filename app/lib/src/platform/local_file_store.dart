import 'dart:io';

/// Plain key/value files for non-secret local data.
///
/// Separate from the credential store on purpose: a chat transcript is not a
/// credential, and routing it through Keychain would be both slower and
/// misleading about what is protected.
final class LocalFileStore {
  LocalFileStore({Directory? directory}) : _directory = directory ?? Directory.systemTemp;

  final Directory _directory;

  File _file(String key) => File('${_directory.path}/$key.json');

  Future<String?> read(String key) async {
    final file = _file(key);
    if (!await file.exists()) return null;
    final raw = await file.readAsString();
    return raw.isEmpty ? null : raw;
  }

  Future<void> write(String key, String value) async {
    final file = _file(key);
    await file.writeAsString(value, flush: true);
    try {
      // App-private already; the explicit mode keeps a shared dev disk honest.
      await Process.run('chmod', <String>['600', file.path]);
    } on ProcessException {
      // Unavailable on some targets; the sandbox is the real control.
    }
  }

  /// Keys present on disk, filtered by prefix.
  ///
  /// Key names are the file names, so a prefix scan is what lets the app list
  /// stored documents without a separate index for every kind.
  Future<List<String>> keys(String prefix) async {
    if (!await _directory.exists()) return const <String>[];
    final names = <String>[];
    await for (final entity in _directory.list()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (!name.startsWith(prefix) || !name.endsWith('.json')) continue;
      names.add(name.substring(0, name.length - '.json'.length));
    }
    names.sort();
    return names;
  }

  Future<void> delete(String key) async {
    final file = _file(key);
    if (await file.exists()) await file.delete();
  }
}
