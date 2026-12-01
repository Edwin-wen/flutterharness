import 'package:gen_api/descriptor_reader.dart';
import 'package:test/test.dart';

/// A trimmed copy of a real descriptor, keeping the shapes that broke earlier
/// parser versions: a forwarded-event entry whose key looks exactly like an
/// endpoint, a `describe()` call inside the schema, and a weak result.
const _sample = '''
  methods: {
    'session/list': {
      service: 'sessionController',
      description: 'Read all visible Session rows.',
      invocation: { kind: 'direct' },
      parameters: [
        {
          name: '_request',
          description: 'reserved empty list request.',
          source: 'json',
          strictCodec: {
            mode: 'strict',
            typeSymbol: '#SessionListRequest',
            jsonSchema: {"type":"object","properties":{"cursor":{"type":"string"}},"required":[],"additionalProperties":false},
          },
        },
      ],
      result: {
        mode: 'strict',
        typeSymbol: '#SessionListValue',
        jsonSchemaError: 'typert tool schema: selected dictionaries require string keys',
      },
    },
    'session/follow': {
      service: 'sessionController',
      description: 'Follow one Session log.',
      mode: 'stream',
      invocation: { kind: 'direct' },
      parameters: [
        {
          name: 'request',
          description: 'address and cursor.',
          source: 'json',
          strictCodec: {
            jsonSchema: {"type":"object","properties":{"address":{"type":"object"}},"required":["address"],"additionalProperties":false},
          },
        },
      ],
      result: {
        mode: 'strict',
        jsonSchema: {"type":"object","properties":{"cursor":{"type":"number"}}},
      },
    },
    'turn/start': {
      description: 'A forward event that must NOT be treated as an endpoint.',
      mode: 'emit',
      signature: "'turn/start'(agent: Agent): void",
    },
  },
''';

void main() {
  group('scanDescriptorFile', () {
    final scan = scanDescriptorFile(_sample, packageName: 'sample');

    test('counts only real endpoints, not forwarded-event entries', () {
      // turn/start has a namespace/method key but no service or invocation.
      expect(scan.endpoints.map((e) => e.endpoint),
          unorderedEquals(['session/list', 'session/follow']));
    });

    test('marks a stream endpoint', () {
      final follow = scan.endpoints.firstWhere((e) => e.method == 'follow');
      expect(follow.isStream, isTrue);
    });

    test('keeps the Host explanation for an inexpressible result', () {
      final list = scan.endpoints.firstWhere((e) => e.method == 'list');
      expect(list.resultSchema, isNull);
      expect(list.resultError, contains('selected dictionaries'));
    });

    test('extracts a strict parameter schema', () {
      final list = scan.endpoints.firstWhere((e) => e.method == 'list');
      expect(list.parameters, hasLength(1));
      expect(list.parameters.single.schema?['additionalProperties'], isFalse);
    });

    test('does not mistake a stream for a unary call', () {
      final list = scan.endpoints.firstWhere((e) => e.method == 'list');
      expect(list.isStream, isFalse);
    });
  });

  group('dartMethod naming', () {
    test('produces lowerCamel identifiers from kebab-case methods', () {
      final scan = scanDescriptorFile('''
    'session/load-older': {
      service: 'x',
      invocation: { kind: 'direct' },
      parameters: [],
      result: {},
    },
''', packageName: 'sample');
      expect(scan.endpoints.single.dartMethod, 'loadOlder');
    });
  });
}
