/// Wire envelopes for Harness unary RPC.
///
/// Source of truth: `@deepseek-ai/dsh-client-connection/src/rpc.ts` and
/// `src/rpc-schema.ts` in the installed Host (0.2.2-rc.5).
///
/// The envelope is deliberately narrow. Everything the Host validates beyond
/// this shape belongs to the endpoint owner, so these types stay mechanical.
library;

import '../errors.dart';

/// Correlation id minted by this client and echoed by the Host.
///
/// The Host rejects a mismatch, so a stale response can never be mistaken for
/// the answer to a newer request.
typedef RpcId = String;

/// A payload that failed validation on either side of the wire.
///
/// The Host reports these as `gateway/input-invalid` or
/// `gateway/arguments-invalid`; locally they surface as [DshProtocolError].
extension type const RpcPayload(Map<String, Object?> _value) {}

/// Outbound envelope: exactly these four keys, nothing more.
Map<String, Object?> encodeClientRequest({
  required RpcId rpcId,
  required String method,
  required Map<String, Object?> args,
}) =>
    <String, Object?>{
      'type': 'client-request',
      'rpcId': rpcId,
      // The Host routes on this, not on the URL alone.
      'method': method,
      // `payload` carries exactly one field. Extra siblings are rejected.
      'payload': <String, Object?>{'args': args},
    };

/// A decoded Host response, still untyped.
///
/// Only after this passes does the caller know whether the Host reported
/// success or a business error.
final class RpcEnvelope {
  const RpcEnvelope._({required this.rpcId, required this.value, required this.error})
      : assert((value == null) != (error == null), 'exactly one of value/error');

  /// Successful result value, already JSON-decoded.
  final Object? value;

  /// Structured Host failure, or null on success.
  final DshRemoteError? error;

  /// Correlation id echoed by the Host; callers must compare it.
  final RpcId rpcId;

  bool get isOk => error == null;

  /// Decode a `server-response` body.
  ///
  /// Throws [DshProtocolError] when the envelope itself is malformed — that is
  /// a contract break, not a business failure, so it must never be reported to
  /// the user as "the operation failed".
  static RpcEnvelope decode(Object? json) {
    if (json is! Map<String, Object?>) {
      throw DshProtocolError('response is not a JSON object', cause: json);
    }
    if (json['type'] != 'server-response') {
      throw DshProtocolError('unexpected envelope type: ${json['type']}');
    }
    final rpcId = json['rpcId'];
    if (rpcId is! String || rpcId.isEmpty) {
      throw DshProtocolError('response is missing a usable rpcId');
    }
    final result = json['result'];
    if (result is! Map<String, Object?>) {
      throw DshProtocolError('response has no result object');
    }
    final ok = result['ok'];
    if (ok == true) {
      return RpcEnvelope._(rpcId: rpcId, value: result['value'], error: null);
    }
    if (ok != false) {
      throw DshProtocolError('result.ok is neither true nor false');
    }
    return RpcEnvelope._(rpcId: rpcId, value: null, error: decodeFailure(result['error']));
  }

  /// Decode the `error` object of a failed result.
  ///
  /// Kept public because the Remote stream carrier reports failures with the
  /// same four structural fields (`code`/`message`/`details`).
  static DshRemoteError decodeFailure(Object? json) {
    if (json is! Map<String, Object?>) {
      throw DshProtocolError('failure is not an object');
    }
    final code = json['code'];
    final message = json['message'];
    if (code is! String || code.isEmpty) {
      throw DshProtocolError('failure has no code');
    }
    if (message is! String) {
      throw DshProtocolError('failure has no message');
    }
    final details = json['details'];
    return DshRemoteError(
      code: code,
      message: message,
      details: details is Map<String, Object?> ? details : const <String, Object?>{},
    );
  }
}
