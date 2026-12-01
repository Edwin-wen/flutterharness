import 'package:dsh_client/dsh_client.dart';
import 'package:test/test.dart';

void main() {
  group('HostAuthority', () {
    test('elides the default port so the cookie audience matches', () {
      expect(HostAuthority.parse('http://192.168.1.23:3080').authority, '192.168.1.23:3080');
      // The Host normalises default ports away before signing and comparing.
      expect(HostAuthority.parse('http://example.com:80').authority, 'example.com');
      expect(HostAuthority.parse('https://example.com:443').authority, 'example.com');
      expect(HostAuthority.parse('https://example.com:8443').authority, 'example.com:8443');
    });

    test('derives the mux socket scheme from the HTTP scheme', () {
      expect(
        HostAuthority.parse('http://10.0.0.5:3080').muxWebSocketUri.toString(),
        'ws://10.0.0.5:3080/api/remote.mux',
      );
      expect(
        HostAuthority.parse('https://harness.local').muxWebSocketUri.toString(),
        'wss://harness.local/api/remote.mux',
      );
    });

    test('rejects relative or non-http inputs', () {
      expect(() => HostAuthority.parse('/api'), throwsArgumentError);
      expect(() => HostAuthority.parse('ftp://host'), throwsArgumentError);
      expect(() => HostAuthority.parse(''), throwsArgumentError);
    });

    test('two spellings of the same endpoint compare equal', () {
      expect(
        HostAuthority.parse('http://example.com'),
        HostAuthority.parse('http://example.com:80'),
      );
    });
  });

  group('parseLaunchUrl', () {
    test('extracts authority and token from the printed startup URL', () {
      final parsed = parseLaunchUrl('http://192.168.1.23:3080/?token=abc123');
      expect(parsed, isNotNull);
      expect(parsed!.authority.authority, '192.168.1.23:3080');
      expect(parsed.token, 'abc123');
    });

    test('returns null when the token is absent', () {
      expect(parseLaunchUrl('http://192.168.1.23:3080/'), isNull);
    });

    test('returns null for junk input', () {
      expect(parseLaunchUrl('not a url'), isNull);
    });
  });

  group('ConnectionInteractions', () {
    test('serialises to the two values the Host accepts', () {
      expect(ConnectionInteractions.answer.wire, 'answer');
      expect(ConnectionInteractions.none.wire, 'none');
    });
  });
}
