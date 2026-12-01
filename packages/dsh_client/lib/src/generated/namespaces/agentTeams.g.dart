// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `agentTeams`.
class AgentTeamsApi {
  AgentTeamsApi(this._rpc);

  final UnaryRpc _rpc;

  /// Save a root Session\
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> setEnabled(Map<String, Object?> agent) {
    return _rpc.call('agentTeams/setEnabled', {'agent': agent});
  }

}
