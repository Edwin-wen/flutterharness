// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `messageFeedback`.
class MessageFeedbackApi {
  MessageFeedbackApi(this._rpc);

  final UnaryRpc _rpc;

  /// Delete one item after checking its version; absence succeeds without an event.
  Future<Object?> delete(Map<String, Object?> request) {
    return _rpc.call('messageFeedback/delete', {'request': request});
  }

  /// Read current feedback from the canonical log.
  Future<Object?> list(Map<String, Object?> request) {
    return _rpc.call('messageFeedback/list', {'request': request});
  }

  /// Create or replace feedback after checking its current version. Matching no-ops retain the version and append no event.
  Future<Object?> put(Map<String, Object?> request) {
    return _rpc.call('messageFeedback/put', {'request': request});
  }

}
