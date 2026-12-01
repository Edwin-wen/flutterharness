/// Failures that originate between this client and a Harness Host.
///
/// Three distinct layers produce failures, and callers must tell them apart:
///
///  * [DshTransportError] — the request never reached a Host handler, or the
///    response could not be decoded (socket loss, HTTP status, malformed frame).
///  * [DshRemoteError] — the Host ran the handler and returned
///    `{ ok: false, error: {...} }`. The `code` is the Host's own vocabulary.
///  * [DshProtocolError] — the payload does not match the contract this client
///    was generated against. Usually a Host version mismatch.
library;

/// Base type so callers can catch everything from this package at once.
sealed class DshException implements Exception {
  const DshException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => cause == null
      ? '$runtimeType: $message'
      : '$runtimeType: $message ($cause)';
}

/// The carrier failed: DNS, TCP, TLS, timeout, socket close, or a non-2xx HTTP
/// status where the body is not a Harness envelope.
final class DshTransportError extends DshException {
  const DshTransportError(super.message, {this.statusCode, super.cause});

  /// HTTP status when a response arrived but was unusable; null for socket faults.
  final int? statusCode;

  @override
  String toString() =>
      'DshTransportError: $message${statusCode == null ? '' : ' (HTTP $statusCode)'}';
}

/// The Host rejected or failed the call and reported a structured error.
///
/// `code` values are the Host's own: `gateway/arguments-invalid`,
/// `remote-access/denied`, `session/not-found`, and so on. Never rewrite them —
/// callers match on the Host vocabulary.
final class DshRemoteError extends DshException {
  const DshRemoteError({
    required this.code,
    required String message,
    this.details = const <String, Object?>{},
  }) : super(message);

  final String code;
  final Map<String, Object?> details;

  @override
  String toString() => 'DshRemoteError($code): $message';
}

/// A payload violated the contract this client was built against.
final class DshProtocolError extends DshException {
  const DshProtocolError(super.message, {super.cause});
}

/// The Host refused the request at the trust boundary (HTTP 403).
///
/// This is *not* an authentication failure. It means the `Host` header the
/// device used is not one the Host accepts: the Host's `trustedHosts` does not
/// name this authority, and it is neither loopback nor the listener's own bind
/// address. The fix belongs on the Host (`--trusted-host`), not in the client.
final class DshTrustError extends DshException {
  const DshTrustError(super.message, {this.authority});

  /// The authority the device actually dialed, for the remediation message.
  final String? authority;

  @override
  String toString() => 'DshTrustError: $message (authority: $authority)';
}

/// Authentication failed or expired (HTTP 401).
///
/// A Harness cookie is bound to one authority and one WebSocket lifetime, and
/// the Host offers no logout. Recovery is always: exchange the launch token
/// again through `/connect`.
final class DshAuthError extends DshException {
  const DshAuthError(super.message);
}
