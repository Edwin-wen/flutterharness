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

    group('IPv6', () {
      test('brackets the literal so the audience matches', () {
        // Uri.host drops the brackets; the Host signs and compares the
        // bracketed form, so rendering it bare silently fails both checks.
        expect(HostAuthority.parse('http://[::1]:3080').authority, '[::1]:3080');
        expect(HostAuthority.parse('http://[fda8:7cc8:6580::2]:3080').authority,
            '[fda8:7cc8:6580::2]:3080');
        expect(HostAuthority.parse('http://[::1]').host, '::1');
      });

      test('elides a default port without losing the brackets', () {
        expect(HostAuthority.parse('https://[::1]').authority, '[::1]');
        expect(HostAuthority.parse('https://[::1]:443').authority, '[::1]');
        expect(HostAuthority.parse('https://[::1]:8443').authority, '[::1]:8443');
      });

      test('builds parseable URLs', () {
        // The regression this guards: `http://::1:3080` throws "Invalid port".
        final authority = HostAuthority.parse('http://[::1]:3080');
        expect(authority.origin, 'http://[::1]:3080');
        expect(Uri.parse(authority.origin).host, '::1');
        expect(authority.muxWebSocketUri.toString(), 'ws://[::1]:3080/api/remote.mux');
      });

      test('parses the printed startup URL for an IPv6 Host', () {
        final parsed = parseLaunchUrl('http://[fda8:7cc8:6580::2]:3080/?token=t0k');
        expect(parsed, isNotNull);
        expect(parsed!.authority.host, 'fda8:7cc8:6580::2');
        expect(parsed.authority.authority, '[fda8:7cc8:6580::2]:3080');
        expect(parsed.token, 't0k');
      });

      test('recognises link-local addresses that a phone cannot dial', () {
        // fe80::/10 covers fe80 through febf; the zone id means nothing on
        // another device, so these are worth naming at pairing time.
        expect(HostAuthority.parse('http://[fe80::1]:3080').isLinkLocalIpv6, isTrue);
        expect(HostAuthority.parse('http://[febf::1]:3080').isLinkLocalIpv6, isTrue);
        expect(HostAuthority.parse('http://[fda8::2]:3080').isLinkLocalIpv6, isFalse);
        expect(HostAuthority.parse('http://[::1]:3080').isLinkLocalIpv6, isFalse);
        expect(HostAuthority.parse('http://192.168.1.2:3080').isLinkLocalIpv6, isFalse);
        expect(HostAuthority.parse('http://harness.local:3080').isLinkLocalIpv6, isFalse);
      });

      test('two spellings of an IPv6 endpoint compare equal', () {
        expect(
          HostAuthority.parse('http://[::1]'),
          HostAuthority.parse('http://[::1]:80'),
        );
      });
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
