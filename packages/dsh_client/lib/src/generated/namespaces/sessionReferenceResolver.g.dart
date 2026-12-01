// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `sessionReferenceResolver`.
class SessionReferenceResolverApi {
  SessionReferenceResolverApi(this._rpc);

  final UnaryRpc _rpc;

  /// Remote face of {@link listCandidates}: the configured candidate limit applies, and every candidate carries the canonical mention a host inserts into the prompt draft.
  Future<Object?> candidates(Map<String, Object?> agent) {
    return _rpc.call('sessionReferenceResolver/candidates', {'agent': agent});
  }

}
