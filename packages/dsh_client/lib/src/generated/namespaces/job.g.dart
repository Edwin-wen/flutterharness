// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';
import '../../transport/mux_connection.dart';

/// Remote namespace `job`.
class JobApi {
  JobApi(this._rpc, this._mux);

  final UnaryRpc _rpc;

  final MuxConnection _mux;

  /// Stream one job\
  Stream<Object?> follow(Map<String, Object?> request) {
    final stream = _mux.open('job/follow', {'request': request});
    return stream.items;
  }

  /// Kill one background job on a human\
  Future<Object?> kill(Map<String, Object?> request) {
    return _rpc.call('job/kill', {'request': request});
  }

  /// Stream the jobs one session can see — its own plus every unowned job — as whole-set frames: one on open, then one after each coalesced burst of lifecycle commits. The stream has no natural end; the carrier closes it.
  Stream<Object?> list(Map<String, Object?> request) {
    final stream = _mux.open('job/list', {'request': request});
    return stream.items;
  }

}
