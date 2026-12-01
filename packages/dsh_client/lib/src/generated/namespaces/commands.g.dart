// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `commands`.
class CommandsApi {
  CommandsApi(this._rpc);

  final UnaryRpc _rpc;

  /// Parse and execute a known command without sending it to the model. A resolved command\
  ///
  /// Weakly typed: typert tool schema: unsupported undefined value
  Future<Object?> execute(Map<String, Object?> agent) {
    return _rpc.call('commands/execute', {'agent': agent});
  }

  /// List the effective immutable command descriptors for one agent.
  Future<Object?> list(Map<String, Object?> agent) {
    return _rpc.call('commands/list', {'agent': agent});
  }

}
