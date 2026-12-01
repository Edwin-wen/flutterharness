// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `settings`.
class SettingsApi {
  SettingsApi(this._rpc);

  final UnaryRpc _rpc;

  /// Describe every registered namespace for a configuration page: redacted layered values plus the serialized schema the page renders its form from.
  Future<Object?> describe() {
    return _rpc.call('settings/describe', const <String, Object?>{});
  }

  /// Apply path-addressed edits to one namespace\
  Future<Object?> mutate(Map<String, Object?> ns) {
    return _rpc.call('settings/mutate', {'ns': ns});
  }

  /// Materialize the provider-owned settings document and open it in a native text editor.
  Future<Object?> openSettingsDocument() {
    return _rpc.call('settings/openSettingsDocument', const <String, Object?>{});
  }

  /// Replace one namespace\
  Future<Object?> replace(Map<String, Object?> ns) {
    return _rpc.call('settings/replace', {'ns': ns});
  }

  /// Merge a patch into one namespace\
  Future<Object?> update(Map<String, Object?> ns) {
    return _rpc.call('settings/update', {'ns': ns});
  }

}
