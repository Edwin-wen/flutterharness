// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `pluginRecommendations`.
class PluginRecommendationsApi {
  PluginRecommendationsApi(this._rpc);

  final UnaryRpc _rpc;

  /// Read the current catalog text for a logged card.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> describe(Map<String, Object?> agent) {
    return _rpc.call('pluginRecommendations/describe', {'agent': agent});
  }

}
