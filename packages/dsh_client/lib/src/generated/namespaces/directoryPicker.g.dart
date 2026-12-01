// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `directoryPicker`.
class DirectoryPickerApi {
  DirectoryPickerApi(this._rpc);

  final UnaryRpc _rpc;

  /// Create one child directory for a Remote caller\
  Future<Object?> createDirectory(Map<String, Object?> path) {
    return _rpc.call('directoryPicker/createDirectory', {'path': path});
  }

  /// List one directory level for a Remote caller\
  Future<Object?> list(Map<String, Object?> path) {
    return _rpc.call('directoryPicker/list', {'path': path});
  }

  /// Open the host\
  Future<Object?> pick() {
    return _rpc.call('directoryPicker/pick', const <String, Object?>{});
  }

}
