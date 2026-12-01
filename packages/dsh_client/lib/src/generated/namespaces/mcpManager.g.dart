// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';
import '../../transport/mux_connection.dart';

/// Remote namespace `mcpManager`.
class McpManagerApi {
  McpManagerApi(this._rpc, this._mux);

  final UnaryRpc _rpc;

  final MuxConnection _mux;

  /// Probe one server for a management surface; see {@link McpServerManager.probe}.
  Future<Object?> probe(Map<String, Object?> name) {
    return _rpc.call('mcpManager/probe', {'name': name});
  }

  /// Rebuild one server from its current entry: dispose the live instance (if any) and mount a fresh one with a fresh reconnect budget. Incomplete cleanup blocks replacement until the Host restarts.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> restart(Map<String, Object?> name) {
    return _rpc.call('mcpManager/restart', {'name': name});
  }

  /// Stream server views for a management surface: the current list on subscription, then the complete list again after each status or entry change.
  Stream<Object?> watch() {
    final stream = _mux.open('mcpManager/watch', const <String, Object?>{});
    return stream.items;
  }

}
