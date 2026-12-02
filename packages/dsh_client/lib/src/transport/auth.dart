/// Launch-token exchange and the authority-bound session cookie.
///
/// Source of truth: `@deepseek-ai/dsh-client-connection/src/browser-auth.ts`
/// (`authorizeConnect`) and `src/api-request-trust.ts`.
///
/// Three facts drive this whole file, and getting any of them wrong produces a
/// failure that looks like something else:
///
///  1. The cookie is bound to the *authority* it was minted for — scheme, host
///     and port. Dialing the same Host by a different name or port yields 401.
///  2. One cookie authorizes exactly one WebSocket. After that socket closes,
///     every later HTTP request carrying the cookie is refused, so a reconnect
///     must re-exchange the token rather than retry with the old cookie.
///  3. The exchange runs behind the request-trust fence first, so an untrusted
///     authority answers 403 before any credential is even considered.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../errors.dart';
import 'mux.dart';

/// Absolute scheme/host/port this client dials.
///
/// Instances are normalised once so that cookie comparison, `Host` header
/// construction, and WebSocket URL derivation all agree.
final class HostAuthority {
  HostAuthority._(this.scheme, this.host, this.port);

  /// Parses `http://192.168.1.23:3080` or `https://harness.local`.
  ///
  /// Only absolute `http`/`https` URLs are accepted: a Harness GUI is always
  /// served from a rooted origin, and a relative one cannot carry an authority
  /// for the cookie binding.
  factory HostAuthority.parse(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw ArgumentError.value(input, 'input', 'expected an absolute http(s) URL');
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      throw ArgumentError.value(input, 'input', 'scheme must be http or https');
    }
    final port = uri.hasPort ? uri.port : (uri.scheme == 'https' ? 443 : 80);
    return HostAuthority._(uri.scheme, uri.host, port);
  }

  final String scheme;
  final String host;
  final int port;

  bool get isSecure => scheme == 'https';

  /// Whether [host] is an IPv6 literal.
  ///
  /// `Uri.host` returns an IPv6 address without its brackets, so a colon is the
  /// only signal that the literal needs bracketing again when it is rendered.
  bool get isIpv6 => host.contains(':');

  /// A link-local IPv6 address (`fe80::/10`).
  ///
  /// These are only reachable inside one link and require a zone id (`%en0`) that
  /// has no meaning on another device, so a phone can never dial one. Worth
  /// naming at pairing time instead of failing as a timeout later.
  bool get isLinkLocalIpv6 {
    if (!isIpv6) return false;
    final first = host.split(':').first.toLowerCase();
    if (first.isEmpty) return false;
    final value = int.tryParse(first, radix: 16);
    // fe80::/10 covers fe80–febf.
    return value != null && value >= 0xfe80 && value <= 0xfebf;
  }

  /// The `Host` header value / cookie audience, with the default port elided.
  ///
  /// The Host normalises default ports away before comparing, so `:443` on
  /// https and `:80` on http must not appear here or the audience will not
  /// match what the Host signed.
  ///
  /// IPv6 literals are re-bracketed: `::1:3080` is ambiguous, and the cookie the
  /// Host signs carries `[::1]:3080`. Sending the unbracketed form fails the
  /// trust fence and the audience check at once, and it cannot even be parsed as
  /// a URL afterwards.
  String get authority {
    final isDefaultPort = (isSecure && port == 443) || (!isSecure && port == 80);
    final renderedHost = isIpv6 ? '[$host]' : host;
    return isDefaultPort ? renderedHost : '$renderedHost:$port';
  }

  /// Origin with no trailing slash, e.g. `http://192.168.1.23:3080`.
  String get origin => '$scheme://$authority';

  /// The mux endpoint as an absolute WebSocket URL.
  Uri get muxWebSocketUri => Uri.parse(
        '${isSecure ? 'wss' : 'ws'}://$authority/api/remote.mux',
      );

  @override
  bool operator ==(Object other) =>
      other is HostAuthority &&
      other.scheme == scheme &&
      other.host == host &&
      other.port == port;

  @override
  int get hashCode => Object.hash(scheme, host, port);

  @override
  String toString() => origin;
}

/// An authenticated pairing with one Host.
///
/// Holds the cookie the Host minted for this authority. Treat the whole object
/// as bearer material: it is exactly as sensitive as the launch token that
/// produced it.
final class HostSession {
  HostSession({
    required this.authority,
    required this.cookie,
    required this.interactions,
    required this.expiresAt,
  });

  final HostAuthority authority;

  /// `name=value` ready for a `Cookie` header. Never log this.
  final String cookie;

  final ConnectionInteractions interactions;

  /// Absolute expiry, or null when the Host sent no `Max-Age`.
  final DateTime? expiresAt;

  bool isExpiredAt(DateTime now) => expiresAt != null && !now.isBefore(expiresAt!);

  /// Headers every authenticated HTTP call needs.
  Map<String, String> get requestHeaders => <String, String>{
        'cookie': cookie,
        // The trust fence reads Host, and the cookie audience was signed over
        // it: omitting this would fail both checks.
        'host': authority.authority,
      };

  @override
  String toString() => 'HostSession(${authority.origin}, ${interactions.wire})';
}

/// Exchange a launch token for a [HostSession].
///
/// The Host answers `/connect` with a 302 and a `Set-Cookie`. We do not follow
/// the redirect: its destination is the mux, which the caller opens separately
/// so it can attach listeners before any frame arrives.
Future<HostSession> exchangeLaunchToken({
  required HostAuthority authority,
  required String launchToken,
  ConnectionInteractions interactions = ConnectionInteractions.answer,
  HttpClient? httpClient,
  Duration timeout = const Duration(seconds: 15),
}) async {
  final client = httpClient ?? HttpClient();
  final ownsClient = httpClient == null;
  try {
    final connect = Uri.parse('${authority.origin}/connect').replace(
      queryParameters: <String, String>{
        'token': launchToken,
        // Must appear exactly once; the Host answers 400 for a repeat or an
        // unknown value.
        'interactions': interactions.wire,
      },
    );
    final request = await client.getUrl(connect).timeout(timeout);
    request.followRedirects = false;
    // The trust fence requires a Host header matching the authority the cookie
    // is signed for.
    request.headers.set(HttpHeaders.hostHeader, authority.authority);
    final response = await request.close().timeout(timeout);

    switch (response.statusCode) {
      case HttpStatus.found:
      case HttpStatus.seeOther:
      case HttpStatus.temporaryRedirect:
        break;
      case HttpStatus.forbidden:
        // Drain so the connection can be reused or closed cleanly.
        await response.drain<void>();
        throw DshTrustError(
          'Host refused the authority at its trust fence. '
          'Start the Host with --trusted-host ${authority.authority}, '
          'or dial its bind address directly.',
          authority: authority.authority,
        );
      case HttpStatus.unauthorized:
        await response.drain<void>();
        throw const DshAuthError(
          'Launch token was rejected. It is printed once at Host startup and never again.',
        );
      case HttpStatus.badRequest:
        await response.drain<void>();
        throw DshProtocolError(
          'Host rejected the interactions declaration (${interactions.wire}).',
        );
      default:
        await response.drain<void>();
        throw DshTransportError(
          'Unexpected /connect status',
          statusCode: response.statusCode,
        );
    }

    final cookies = response.cookies;
    await response.drain<void>();
    if (cookies.isEmpty) {
      throw const DshProtocolError('/connect returned no session cookie');
    }
    // Pick the cookie the Host signed for this authority. It may emit others in
    // a proxied deployment; only the authority-bound one authenticates.
    final sessionCookie = cookies.firstWhere(
      (cookie) => cookie.value.isNotEmpty,
      orElse: () => throw const DshProtocolError('/connect cookie carried no value'),
    );

    final maxAge = sessionCookie.maxAge;
    return HostSession(
      authority: authority,
      cookie: '${sessionCookie.name}=${sessionCookie.value}',
      interactions: interactions,
      expiresAt: maxAge == null ? null : DateTime.now().add(Duration(seconds: maxAge)),
    );
  } on SocketException catch (error) {
    throw DshTransportError('Cannot reach ${authority.origin}', cause: error);
  } on TimeoutException catch (error) {
    throw DshTransportError('Timed out reaching ${authority.origin}', cause: error);
  } finally {
    if (ownsClient) client.close(force: false);
  }
}

/// Extract the launch token from a Harness GUI URL.
///
/// The printed startup URL is `http://host:port/?token=...`. Users can paste
/// that whole line, so parsing it here keeps the pairing flow to one input.
({HostAuthority authority, String token})? parseLaunchUrl(String input) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null || uri.host.isEmpty) return null;
  final token = uri.queryParameters['token'];
  if (token == null || token.isEmpty) return null;
  return (authority: HostAuthority.parse(input), token: token);
}

/// Decode a JSON object, rejecting non-object roots.
///
/// Shared by the transport and the generated layer so a malformed body always
/// produces the same error type.
Map<String, Object?> decodeJsonObject(String body, {required String context}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(body);
  } on FormatException catch (error) {
    throw DshProtocolError('$context is not JSON', cause: error);
  }
  if (decoded is! Map<String, Object?>) {
    throw DshProtocolError('$context is not a JSON object');
  }
  return decoded;
}
