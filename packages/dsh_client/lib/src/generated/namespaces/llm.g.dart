// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `llm`.
class LlmApi {
  LlmApi(this._rpc);

  final UnaryRpc _rpc;

  /// Remote adapter for one draft provider interrogation.
  Future<Object?> discoverModels(Map<String, Object?> settingsNs) {
    return _rpc.call('llm/discoverModels', {'settingsNs': settingsNs});
  }

  /// List every declared configurable provider, registered or dormant.
  Future<Object?> listConfigurableProviders() {
    return _rpc.call('llm/listConfigurableProviders', const <String, Object?>{});
  }

  /// Describe provider routes with a registered adapter.
  Future<Object?> listProviders() {
    return _rpc.call('llm/listProviders', const <String, Object?>{});
  }

}
