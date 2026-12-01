// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `pluginRegistryProbe`.
class PluginRegistryProbeApi {
  PluginRegistryProbeApi(this._rpc);

  final UnaryRpc _rpc;

  /// Race npm and npmmirror HTTPS ping responses through the Host\
  Future<Object?> fastest() {
    return _rpc.call('pluginRegistryProbe/fastest', const <String, Object?>{});
  }

}
