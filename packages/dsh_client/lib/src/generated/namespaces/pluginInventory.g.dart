// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `pluginInventory`.
class PluginInventoryApi {
  PluginInventoryApi(this._rpc);

  final UnaryRpc _rpc;

  /// Read the Loader directly on every call. Cordis\
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> list() {
    return _rpc.call('pluginInventory/list', const <String, Object?>{});
  }

}
