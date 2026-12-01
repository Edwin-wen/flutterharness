// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `web`.
class WebApi {
  WebApi(this._rpc);

  final UnaryRpc _rpc;

  /// List every registered search and fetch provider for provider pickers. Availability does not filter the lists.
  Future<Object?> listProviders() {
    return _rpc.call('web/listProviders', const <String, Object?>{});
  }

}
