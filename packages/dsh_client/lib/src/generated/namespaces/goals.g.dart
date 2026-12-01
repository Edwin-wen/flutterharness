// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `goals`.
class GoalsApi {
  GoalsApi(this._rpc);

  final UnaryRpc _rpc;

  /// Clear the current goal while retaining a durable tombstone and history.
  Future<Object?> clear(Map<String, Object?> agent) {
    return _rpc.call('goals/clear', {'agent': agent});
  }

  /// Mark a current non-complete goal complete and disarm it.
  Future<Object?> complete(Map<String, Object?> agent) {
    return _rpc.call('goals/complete', {'agent': agent});
  }

  /// Create one Goal through the remote boundary.
  Future<Object?> create(Map<String, Object?> agent) {
    return _rpc.call('goals/create', {'agent': agent});
  }

  /// Edit objective and/or round cap without changing phase.
  Future<Object?> edit(Map<String, Object?> agent) {
    return _rpc.call('goals/edit', {'agent': agent});
  }

  /// Read the current goal for one exact live agent.
  ///
  /// Weakly typed: typert tool schema: unsupported undefined value
  Future<Object?> get(Map<String, Object?> agent) {
    return _rpc.call('goals/get', {'agent': agent});
  }

  /// Pause an active goal and disarm automatic continuation.
  Future<Object?> pause(Map<String, Object?> agent) {
    return _rpc.call('goals/pause', {'agent': agent});
  }

  /// Resume and arm a stopped goal, or rearm an active goal after a session-start edge, while its round budget still has capacity.
  Future<Object?> resume(Map<String, Object?> agent) {
    return _rpc.call('goals/resume', {'agent': agent});
  }

}
