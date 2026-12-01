/// Unary RPC over Harness's `/api` channel.
///
/// Source of truth: `@deepseek-ai/dsh-client-connection/src/client/rpc.ts` and
/// `@deepseek-ai/dsh-api-gateway/src/index.ts`.
///
/// Every call posts to `/api/<namespace>/<method>` with the envelope in
/// [encodeClientRequest]. The Host validates the argument *key set* against the
/// generated descriptor before the handler runs, so a missing or extra key
/// fails with `gateway/arguments-invalid` rather than a business error.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../errors.dart';
import 'auth.dart';
import 'envelope.dart';

/// The one operation higher layers need from a transport.
///
/// Depending on an interface rather than the concrete [UnaryRpc] is what makes
/// the approval reply testable: a fake can assert the exact payload that would
/// go on the wire, without a device or a Host.
abstract interface class RpcCaller {
  /// Call `<namespace>/<method>` and return the decoded result value.
  Future<Object?> call(
    String endpoint,
    Map<String, Object?> args, {
    Duration? timeout,
  });
}

/// Issues unary calls against one authenticated Host.
///
/// Deliberately unaware of namespaces and payload shapes: the generated layer
/// owns those, this owns correlation, framing and transport failure mapping.
final class UnaryRpc implements RpcCaller {
  UnaryRpc({
    required this.session,
    HttpClient? httpClient,
    Duration timeout = const Duration(seconds: 60),
  })  : _client = httpClient ?? HttpClient(),
        _ownsClient = httpClient == null,
        _timeout = timeout;

  final HostSession session;
  final HttpClient _client;
  final bool _ownsClient;
  final Duration _timeout;
  final Random _random = Random.secure();

  /// Call `<namespace>/<method>` and return the decoded result value.
  ///
  /// Throws [DshRemoteError] when the Host reports a business failure,
  /// [DshTrustError]/[DshAuthError] for fence and credential rejections, and
  /// [DshTransportError] for anything that never produced an envelope.
  @override
  Future<Object?> call(
    String endpoint,
    Map<String, Object?> args, {
    Duration? timeout,
  }) async {
    final rpcId = _mintRpcId();
    final body = jsonEncode(
      encodeClientRequest(rpcId: rpcId, method: endpoint, args: args),
    );
    final uri = Uri.parse('${session.authority.origin}/api/$endpoint');

    final HttpClientResponse response;
    try {
      final request = await _client.postUrl(uri).timeout(timeout ?? _timeout);
      request.headers.set(HttpHeaders.hostHeader, session.authority.authority);
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      request.headers.set(HttpHeaders.cookieHeader, session.cookie);
      request.add(utf8.encode(body));
      response = await request.close().timeout(timeout ?? _timeout);
    } on SocketException catch (error) {
      throw DshTransportError('Cannot reach ${session.authority.origin}', cause: error);
    } on TimeoutException catch (error) {
      throw DshTransportError('Timed out calling $endpoint', cause: error);
    }

    // The trust fence and authentication both answer before any handler runs,
    // and their status codes are the only reliable signal for those two cases.
    if (response.statusCode == HttpStatus.forbidden) {
      await response.drain<void>();
      throw DshTrustError(
        'Host refused this authority at its trust fence.',
        authority: session.authority.authority,
      );
    }
    if (response.statusCode == HttpStatus.unauthorized) {
      await response.drain<void>();
      throw const DshAuthError('Session cookie was rejected or has expired.');
    }
    if (response.statusCode == HttpStatus.notFound) {
      await response.drain<void>();
      throw DshRemoteError(
        code: 'gateway/endpoint-not-found',
        message: 'Host has no endpoint $endpoint',
      );
    }
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw DshTransportError('Unexpected status calling $endpoint',
          statusCode: response.statusCode);
    }

    final contentType = response.headers.contentType;
    // A result carrying raw bytes downgrades the whole response to multipart.
    // This client does not implement that path yet; failing loudly here beats
    // silently returning a body that is not the value the caller expects.
    if (contentType?.mimeType == 'multipart/form-data') {
      await response.drain<void>();
      throw const DshProtocolError(
        'Binary (multipart) results are not supported yet; '
        'use a file-download route instead.',
      );
    }

    final text = await response.transform(utf8.decoder).join();
    final envelope = RpcEnvelope.decode(decodeJsonObject(text, context: endpoint));

    // A stale response must never be accepted for a newer request.
    if (envelope.rpcId != rpcId) {
      throw DshProtocolError(
        'rpcId mismatch for $endpoint: sent $rpcId, got ${envelope.rpcId}',
      );
    }
    final error = envelope.error;
    if (error != null) throw error;
    return envelope.value;
  }

  /// Harness only requires an opaque non-empty id; UUIDv4 keeps it debuggable.
  String _mintRpcId() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int start, int end) =>
        bytes.sublist(start, end).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
  }

  /// Release the underlying client. The [HostSession] stays valid for other
  /// transports until the Host revokes it or it expires.
  void close() {
    if (_ownsClient) _client.close(force: true);
  }
}
