// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `permissionPresets`.
class PermissionPresetsApi {
  PermissionPresetsApi(this._rpc);

  final UnaryRpc _rpc;

  /// Read the complete process-level catalog exposed to current-session UI.
  Future<Object?> catalog() {
    return _rpc.call('permissionPresets/catalog', const <String, Object?>{});
  }

}
