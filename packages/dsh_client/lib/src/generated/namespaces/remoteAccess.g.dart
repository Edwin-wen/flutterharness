// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/mux_connection.dart';

/// Remote namespace `remoteAccess`.
class RemoteAccessApi {
  RemoteAccessApi(this._mux);

  final MuxConnection _mux;

  /// Stream the calling Peer\
  Stream<Object?> follow() {
    final stream = _mux.open('remoteAccess/follow', const <String, Object?>{});
    return stream.items;
  }

}
