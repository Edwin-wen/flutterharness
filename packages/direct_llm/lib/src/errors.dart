/// Failures from a direct endpoint.
library;

/// Base type so callers can catch everything from this package at once.
sealed class DirectLlmException implements Exception {
  const DirectLlmException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() =>
      cause == null ? '$runtimeType: $message' : '$runtimeType: $message ($cause)';
}

/// The request never produced a usable response.
final class DirectTransportError extends DirectLlmException {
  const DirectTransportError(super.message, {this.statusCode, super.cause});

  final int? statusCode;
}

/// The endpoint rejected the credential or the account cannot pay.
///
/// Separated from a generic transport failure because the remedy is different and
/// immediate: a wrong key is not a flaky network.
final class DirectAuthError extends DirectLlmException {
  const DirectAuthError(super.message, {this.statusCode});

  /// HTTP status that reported the rejection.
  final int? statusCode;
}

/// The endpoint refused the request for a reason worth showing verbatim.
///
/// Rate limits, context overflow, and unsupported parameters all land here; the
/// provider's own message is the only useful guidance.
final class DirectApiError extends DirectLlmException {
  const DirectApiError({
    required this.statusCode,
    required this.code,
    required String message,
    this.details,
  }) : super(message);

  final int statusCode;

  /// Provider error code such as `invalid_request_error`.
  final String code;

  final String? details;
}

/// A response body did not match the contract.
final class DirectProtocolError extends DirectLlmException {
  const DirectProtocolError(super.message, {super.cause});
}
