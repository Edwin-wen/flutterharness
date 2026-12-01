// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `fileReferences`.
class FileReferencesApi {
  FileReferencesApi(this._rpc);

  final UnaryRpc _rpc;

  /// List file and directory candidates for one Agent\
  Future<Object?> list(Map<String, Object?> agent) {
    return _rpc.call('fileReferences/list', {'agent': agent});
  }

}
