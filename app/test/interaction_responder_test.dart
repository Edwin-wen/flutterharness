import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harness_mobile/src/state/interaction_responder.dart';

/// A transport that records what would have gone on the wire.
///
/// Asserting the payload here is the point: the Host holds a waterfall open
/// until a valid `clientId` + `eventId` arrives, so a wrong shape stalls the
/// turn with no visible error anywhere.
final class RecordingRpc implements RpcCaller {
  final List<({String endpoint, Map<String, Object?> args})> calls =
      <({String endpoint, Map<String, Object?> args})>[];
  Object? nextResult;
  DshException? throwNext;

  @override
  Future<Object?> call(String endpoint, Map<String, Object?> args, {Duration? timeout}) async {
    calls.add((endpoint: endpoint, args: args));
    final error = throwNext;
    if (error != null) throw error;
    return nextResult;
  }
}

void main() {
  late RecordingRpc rpc;
  String? clientId;

  InteractionResponder responder() =>
      InteractionResponder(rpc: rpc, clientId: () => clientId);

  setUp(() {
    rpc = RecordingRpc();
    clientId = 'gen-1';
  });

  group('approval replies', () {
    test(r'approveOnce posts to $events/result with the exact outcome', () async {
      final sent = await responder().approveOnce('evt-9');

      expect(sent, isTrue);
      expect(rpc.calls, hasLength(1));
      final call = rpc.calls.single;
      expect(call.endpoint, r'$events/result');
      expect(call.args, {
        'clientId': 'gen-1',
        'eventId': 'evt-9',
        'outcome': {'kind': 'result', 'value': 'allowed-once'},
      });
    });

    test('reject uses the rejected outcome', () async {
      await responder().reject('evt-1');
      final outcome = rpc.calls.single.args['outcome'] as Map<String, Object?>;
      expect(outcome['value'], 'rejected');
    });

    test('handOff delegates with kind next rather than a value', () async {
      await responder().handOff('evt-2');
      final outcome = rpc.calls.single.args['outcome'] as Map<String, Object?>;
      expect(outcome, {'kind': 'next'});
    });
  });

  group('question replies', () {
    test('answers carry id, selected and custom', () async {
      await responder().answerQuestion('evt-3', [
        const QuestionAnswer(id: 'q1', selected: ['A', 'B'], custom: 'note'),
        const QuestionAnswer(id: 'q2'),
      ]);

      final outcome = rpc.calls.single.args['outcome'] as Map<String, Object?>;
      expect(outcome['kind'], 'result');
      final value = outcome['value'] as Map<String, Object?>;
      final answers = (value['answers']! as List<Object?>).cast<Map<String, Object?>>();
      expect(answers.first, {'id': 'q1', 'selected': ['A', 'B'], 'custom': 'note'});
      // An unanswered question still names its id; omitting it would leave the
      // Host unable to match the batch.
      expect(answers[1], {'id': 'q2'});
    });
  });

  group('generation handling', () {
    test('reads the clientId at send time, not construction time', () async {
      final sut = responder();
      clientId = 'gen-2';
      await sut.approveOnce('evt-4');
      // A host issues a new id per event-stream generation; citing the old one
      // is rejected.
      expect(rpc.calls.single.args['clientId'], 'gen-2');
    });

    test('does nothing when the channel is not ready', () async {
      clientId = null;
      final sent = await responder().approveOnce('evt-5');
      // Posting without a generation id would be refused by the Host; better to
      // tell the caller nothing was sent.
      expect(sent, isFalse);
      expect(rpc.calls, isEmpty);
    });
  });

  group('failure propagation', () {
    test('a transport failure surfaces instead of being swallowed', () async {
      rpc.throwNext = const DshRemoteError(code: 'gateway/peer-disposed', message: 'gone');
      await expectLater(
        responder().approveOnce('evt-6'),
        throwsA(isA<DshRemoteError>()),
      );
    });
  });
}
