// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `sessionFeedback`.
class SessionFeedbackApi {
  SessionFeedbackApi(this._rpc);

  final UnaryRpc _rpc;

  /// Record one remark on a live Session.
  Future<Object?> record(Map<String, Object?> request) {
    return _rpc.call('sessionFeedback/record', {'request': request});
  }

}
