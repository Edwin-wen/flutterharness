// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/mux.dart';
import '../../transport/mux_connection.dart';

/// Remote namespace `skills`.
class SkillsApi {
  SkillsApi(this._mux);

  final MuxConnection _mux;

  /// List the user-invocable skills visible to one Session composition.
  RemoteStream list(Map<String, Object?> request) {
    return _mux.open('skills/list', {'request': request});
  }

}
