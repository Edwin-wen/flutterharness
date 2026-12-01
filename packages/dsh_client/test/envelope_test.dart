import 'package:dsh_client/dsh_client.dart';
import 'package:test/test.dart';

void main() {
  group('encodeClientRequest', () {
    test('emits exactly the four envelope keys with one args field', () {
      final encoded = encodeClientRequest(
        rpcId: 'r1',
        method: 'session/list',
        args: const {'cursor': null},
      );
      expect(encoded.keys, unorderedEquals(['type', 'rpcId', 'method', 'payload']));
      expect(encoded['type'], 'client-request');
      final payload = encoded['payload']! as Map<String, Object?>;
      // The Host requires exactly one args field; a sibling key is rejected.
      expect(payload.keys, ['args']);
    });
  });

  group('RpcEnvelope.decode', () {
    test('reads a success value', () {
      final envelope = RpcEnvelope.decode({
        'type': 'server-response',
        'rpcId': 'r1',
        'result': {'ok': true, 'value': {'items': <Object?>[]}},
      });
      expect(envelope.isOk, isTrue);
      expect(envelope.rpcId, 'r1');
      expect(envelope.value, {'items': <Object?>[]});
    });

    test('reads a structured failure without throwing', () {
      final envelope = RpcEnvelope.decode({
        'type': 'server-response',
        'rpcId': 'r2',
        'result': {
          'ok': false,
          'error': {'code': 'gateway/arguments-invalid', 'message': 'bad keys', 'details': {}},
        },
      });
      expect(envelope.isOk, isFalse);
      expect(envelope.error!.code, 'gateway/arguments-invalid');
    });

    test('treats a foreign envelope as a protocol break, not a business error', () {
      expect(
        () => RpcEnvelope.decode({'type': 'something-else', 'rpcId': 'x'}),
        throwsA(isA<DshProtocolError>()),
      );
    });

    test('rejects a missing rpcId', () {
      expect(
        () => RpcEnvelope.decode({'type': 'server-response', 'result': {'ok': true}}),
        throwsA(isA<DshProtocolError>()),
      );
    });

    test('rejects result.ok that is neither true nor false', () {
      expect(
        () => RpcEnvelope.decode({
          'type': 'server-response',
          'rpcId': 'r3',
          'result': {'ok': 'true'},
        }),
        throwsA(isA<DshProtocolError>()),
      );
    });
  });
}
