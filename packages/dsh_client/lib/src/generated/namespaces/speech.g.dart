// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';
import '../../transport/mux_connection.dart';

/// Remote namespace `speech`.
class SpeechApi {
  SpeechApi(this._rpc, this._mux);

  final UnaryRpc _rpc;

  final MuxConnection _mux;

  /// Explicitly cancel resource preparation.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> cancelPreparation(Map<String, Object?> providerId) {
    return _rpc.call('speech/cancelPreparation', {'providerId': providerId});
  }

  /// Read provider choices without preparing a recognizer.
  Future<Object?> catalog() {
    return _rpc.call('speech/catalog', const <String, Object?>{});
  }

  /// Persist the user\
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> configure(Map<String, Object?> patch) {
    return _rpc.call('speech/configure', {'patch': patch});
  }

  /// Follow provider readiness independently of Session and preparation lifetimes.
  Stream<Object?> follow() {
    final stream = _mux.open('speech/follow', const <String, Object?>{});
    return stream.items;
  }

  /// Start or join one Host-owned preparation task.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> prepare(Map<String, Object?> providerId) {
    return _rpc.call('speech/prepare', {'providerId': providerId});
  }

  /// Validate and transcribe one recording through the explicit provider selection.
  Stream<Object?> transcribe(Map<String, Object?> request) {
    final stream = _mux.open('speech/transcribe', {'request': request});
    return stream.items;
  }

}
