// ignore_for_file: prefer_initializing_formals — the constructor exposes
// named public parameters while the fields stay private.

import 'package:dsh_client/dsh_client.dart';

/// Sends answers to Host requests that are waiting on a human.
///
/// Extracted from `AppState` so the exact wire payload can be asserted without a
/// device or a Host. That matters because this is the one step where a mistake
/// stalls an agent turn forever: the Host holds a waterfall open until someone
/// answers with a valid `clientId` + `eventId` pair.
///
/// The `clientId` is read at send time rather than captured: the Host issues a
/// new one for every event-stream generation, so an answer must cite the
/// generation that delivered the request.
final class InteractionResponder {
  InteractionResponder({
    required RpcCaller rpc,
    required String? Function() clientId,
  })  : _rpc = rpc,
        _clientId = clientId;

  final RpcCaller _rpc;

  /// Reads the live generation id; not a value, because the Host rotates it.
  final String? Function() _clientId;

  /// True when the event channel has announced its generation.
  bool get canAnswer => _clientId() != null;

  /// Answer one pending request.
  ///
  /// Silently does nothing when the channel is not ready: there is no valid
  /// `clientId` to cite, and posting one would be rejected by the Host anyway.
  /// Returns whether a reply was actually sent.
  Future<bool> reply(String eventId, RemoteEventReply reply) async {
    final clientId = _clientId();
    if (clientId == null) return false;
    await _rpc.call(
      remoteEventResultEndpoint,
      buildEventResultArgs(clientId: clientId, eventId: eventId, reply: reply),
    );
    return true;
  }

  /// Grant one approval.
  Future<bool> approveOnce(String eventId) =>
      reply(eventId, RemoteEventReply.result(ApprovalOutcome.allowedOnce.wire));

  /// Refuse one approval.
  Future<bool> reject(String eventId) =>
      reply(eventId, RemoteEventReply.result(ApprovalOutcome.rejected.wire));

  /// Answer a question.
  Future<bool> answerQuestion(String eventId, List<QuestionAnswer> answers) =>
      reply(eventId, RemoteEventReply.result(buildQuestionReply(answers)));

  /// Decline to handle a request, letting the Host ask someone else.
  Future<bool> handOff(String eventId) => reply(eventId, RemoteEventReply.next);
}
