// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `credentials`.
class CredentialsApi {
  CredentialsApi(this._rpc);

  final UnaryRpc _rpc;

  /// Describe several references for one configuration surface. Batched because a settings page describes every reference its rows name at once, and one round trip keeps those rows from settling separately.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> describe(Map<String, Object?> refs) {
    return _rpc.call('credentials/describe', {'refs': refs});
  }

  /// Store one value from a configuration surface. The value crosses the wire in this direction only: no read path returns it.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> set(Map<String, Object?> ref) {
    return _rpc.call('credentials/set', {'ref': ref});
  }

  /// Remove one reference from a configuration surface.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> unset(Map<String, Object?> ref) {
    return _rpc.call('credentials/unset', {'ref': ref});
  }

}
