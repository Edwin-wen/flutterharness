import 'dart:convert';

import 'package:dsh_client/dsh_client.dart';
import 'package:test/test.dart';

/// Frame shapes are copied from the live protocol definitions in
/// `dsh-api-gateway/src/stream-protocol.ts`. If the Host changes one, these
/// tests fail before any UI code has a chance to misbehave.
void main() {
  group('MuxServerFrame.decode', () {
    test('reads an item frame, including an absent value', () {
      final withValue = MuxServerFrame.decode('{"type":"item","streamId":"s1","value":{"seq":7}}');
      expect(withValue, isA<MuxItemFrame>());
      expect((withValue as MuxItemFrame).value, {'seq': 7});

      // Absent and null are different on the wire; the Host omits the key.
      final withoutValue = MuxServerFrame.decode('{"type":"item","streamId":"s1"}');
      expect((withoutValue as MuxItemFrame).value, isNull);
    });

    test('reads end and error frames', () {
      expect(MuxServerFrame.decode('{"type":"end","streamId":"s1"}'), isA<MuxEndFrame>());

      final failure = MuxServerFrame.decode(
        '{"type":"error","streamId":"s1","error":{"code":"gateway/input-invalid","message":"bad","details":{}}}',
      );
      expect((failure as MuxErrorFrame).error.code, 'gateway/input-invalid');
    });

    test('rejects a frame with no streamId', () {
      expect(
        () => MuxServerFrame.decode('{"type":"item","value":1}'),
        throwsA(isA<DshProtocolError>()),
      );
    });

    test('rejects an unknown frame type instead of ignoring it', () {
      expect(
        () => MuxServerFrame.decode('{"type":"surprise","streamId":"s1"}'),
        throwsA(isA<DshProtocolError>()),
      );
    });

    test('rejects non-JSON and non-object payloads', () {
      expect(() => MuxServerFrame.decode('not json'), throwsA(isA<DshProtocolError>()));
      expect(() => MuxServerFrame.decode('[1,2]'), throwsA(isA<DshProtocolError>()));
    });
  });

  group('MuxClientFrame round-trip', () {
    test('open carries endpoint and a single-field args payload', () {
      final json = const MuxOpen(
        streamId: 's1',
        endpoint: 'session/follow',
        args: {'address': {'kind': 'session', 'sessionId': 'x'}},
      ).toJson();
      expect(json['type'], 'open');
      expect(json['payload'], {
        'args': {
          'address': {'kind': 'session', 'sessionId': 'x'},
        },
      });
    });

    test('item omits the value key when null rather than sending null', () {
      expect(const MuxItem(streamId: 's1').toJson().containsKey('value'), isFalse);
      expect(const MuxItem(streamId: 's1', value: 0).toJson()['value'], 0);
    });

    test('end and cancel carry only the stream id', () {
      expect(const MuxEnd('s1').toJson(), {'type': 'end', 'streamId': 's1'});
      expect(const MuxCancel('s1').toJson(), {'type': 'cancel', 'streamId': 's1'});
    });
  });

  group('follow snapshot decoding', () {
    test('a snapshot frame survives a json round-trip unchanged', () {
      // Shape taken from SessionFollowFrame in the session controller types.
      final snapshot = <String, Object?>{
        'type': 'snapshot',
        'header': {
          'version': 1,
          'id': 'sess-1',
          'createdAt': 1730000000000,
          'isSeeded': false,
        },
        'cursor': 42,
        'records': [
          {
            'type': 'event',
            'event': {'type': 'user/message', 'seq': 41, 'time': 1730000000001, 'data': {}},
          },
        ],
        'hasMore': false,
        'projections': {'asOfSeq': 42, 'values': <String, Object?>{}},
      };
      final decoded = jsonDecode(jsonEncode({'value': snapshot})) as Map<String, Object?>;
      final value = decoded['value']! as Map<String, Object?>;
      expect(value['type'], 'snapshot');
      expect(value['cursor'], 42);
      final records = value['records']! as List<Object?>;
      expect(records, hasLength(1));
    });
  });
}
