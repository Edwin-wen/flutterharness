// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';
import '../../transport/mux_connection.dart';

/// Remote namespace `userQuestions`.
class UserQuestionsApi {
  UserQuestionsApi(this._rpc, this._mux);

  final UnaryRpc _rpc;

  final MuxConnection _mux;

  /// Answer a continued question. The reply is steered into the agent as a user message whose source names the call; that message is also the record that closes the question in the projection.
  Future<Object?> answer(Map<String, Object?> agent) {
    return _rpc.call('userQuestions/answer', {'agent': agent});
  }

  /// Let one answer UI hold a live timed wait. Closing the stream releases its claim.
  Stream<Object?> attachWait(Map<String, Object?> agent) {
    final stream = _mux.open('userQuestions/attachWait', {'agent': agent});
    return stream.items;
  }

}
