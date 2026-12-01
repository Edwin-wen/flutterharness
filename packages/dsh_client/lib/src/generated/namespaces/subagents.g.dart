// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `subagents`.
class SubagentsApi {
  SubagentsApi(this._rpc);

  final UnaryRpc _rpc;

  /// Remote face of {@link interrupt}, authorized on the target Session by the Gateway. No catalog, history, persistence, or parent Agent lookup runs. Absent, idle, and already-completed targets are accepted no-ops there.
  Future<Object?> interruptByUser(Map<String, Object?> childSessionId) {
    return _rpc.call('subagents/interruptByUser', {'childSessionId': childSessionId});
  }

  /// Deliver one browser-authored message to a continuable child through its live subagent tree root, retaining the caller-minted request identity and validated browser zone on the accepted message. Success identifies the message the child\
  Future<Object?> prompt(Map<String, Object?> request) {
    return _rpc.call('subagents/prompt', {'request': request});
  }

}
