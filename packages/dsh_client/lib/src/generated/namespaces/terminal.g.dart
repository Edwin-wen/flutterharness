// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';
import '../../transport/mux_connection.dart';

/// Remote namespace `terminal`.
class TerminalApi {
  TerminalApi(this._rpc, this._mux);

  final UnaryRpc _rpc;

  final MuxConnection _mux;

  /// Attach terminal input and output to one physical Remote stream.
  Stream<Object?> attach(Map<String, Object?> agent) {
    final stream = _mux.open('terminal/attach', {'agent': agent});
    return stream.items;
  }

  /// Close an identity to future creation and kill its process range; repeated closes succeed.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> close(Map<String, Object?> agent) {
    return _rpc.call('terminal/close', {'agent': agent});
  }

  /// Allocate a user shell once for a caller-generated identity, without Agent sandbox or approval restrictions.
  Future<Object?> create(Map<String, Object?> agent) {
    return _rpc.call('terminal/create', {'agent': agent});
  }

  /// Read the Session\
  Future<Object?> environment(Map<String, Object?> agent) {
    return _rpc.call('terminal/environment', {'agent': agent});
  }

  /// List retained terminals without resolving or activating an Agent.
  Future<Object?> list(Map<String, Object?> sessionId) {
    return _rpc.call('terminal/list', {'sessionId': sessionId});
  }

  /// Rename a terminal without changing its shell.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> rename(Map<String, Object?> agent) {
    return _rpc.call('terminal/rename', {'agent': agent});
  }

  /// Retain an existing terminal for a window without activating its Agent or taking input control.
  Stream<Object?> retain(Map<String, Object?> sessionId) {
    final stream = _mux.open('terminal/retain', {'sessionId': sessionId});
    return stream.items;
  }

  /// Discover installed shells in the Session\
  Future<Object?> shells(Map<String, Object?> agent) {
    return _rpc.call('terminal/shells', {'agent': agent});
  }

  /// Stream the Session\
  Stream<Object?> watch(Map<String, Object?> sessionId) {
    final stream = _mux.open('terminal/watch', {'sessionId': sessionId});
    return stream.items;
  }

}
