// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/mux_connection.dart';

/// Remote namespace `toolResults`.
class ToolResultsApi {
  ToolResultsApi(this._mux);

  final MuxConnection _mux;

  /// Observe one committed result without loading a Session or reading its history. Values disappear on count eviction or when the exact Session instance leaves the registry. A cold read stays unavailable; opening a new stream observes the current instance. Inspection does not extend a result\
  Stream<Object?> watch(Map<String, Object?> request) {
    final stream = _mux.open('toolResults/watch', {'request': request});
    return stream.items;
  }

}
