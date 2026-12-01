// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `actionCards`.
class ActionCardsApi {
  ActionCardsApi(this._rpc);

  final UnaryRpc _rpc;

  /// Apply a user action to a logged card. Shared checks run first, then the kind reconciles the card; `dismiss` is recorded here and every other verb goes to the card\
  Future<Object?> act(Map<String, Object?> agent) {
    return _rpc.call('actionCards/act', {'agent': agent});
  }

}
