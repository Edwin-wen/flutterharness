// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `agentPresets`.
class AgentPresetsApi {
  AgentPresetsApi(this._rpc);

  final UnaryRpc _rpc;

  /// Read the selection roster.
  Future<Object?> list() {
    return _rpc.call('agentPresets/list', const <String, Object?>{});
  }

  /// Read one declaration\
  Future<Object?> read(Map<String, Object?> agentPreset) {
    return _rpc.call('agentPresets/read', {'agentPreset': agentPreset});
  }

  /// Select a preset before a session starts its first turn. A Session whose log records the preset and whose Agent runs its current revision keeps its composition; nothing is logged or announced.
  Future<Object?> select(Map<String, Object?> agent) {
    return _rpc.call('agentPresets/select', {'agent': agent});
  }

}
