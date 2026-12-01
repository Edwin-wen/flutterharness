// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `officeKit`.
class OfficeKitApi {
  OfficeKitApi(this._rpc);

  final UnaryRpc _rpc;

  /// Read the current rendering generation before reusing a Client PDF.
  Future<Object?> generation() {
    return _rpc.call('officeKit/generation', const <String, Object?>{});
  }

  /// Read and convert one Office file using the Session\
  ///
  /// Weakly typed: typert tool schema: unsupported selected reference Uint8Array
  Future<Object?> render(Map<String, Object?> workspaceFileScope) {
    return _rpc.call('officeKit/render', {'workspaceFileScope': workspaceFileScope});
  }

}
