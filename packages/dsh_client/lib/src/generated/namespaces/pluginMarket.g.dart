// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `pluginMarket`.
class PluginMarketApi {
  PluginMarketApi(this._rpc);

  final UnaryRpc _rpc;

  /// List the configured index sources without fetching them.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> listIndexes() {
    return _rpc.call('pluginMarket/listIndexes', const <String, Object?>{});
  }

  /// Read the long description of one listed version of a plugin market entry, from the version\
  Future<Object?> readEntryDetail(Map<String, Object?> url) {
    return _rpc.call('pluginMarket/readEntryDetail', {'url': url});
  }

  /// Return one page of the plugins of a configured index that match a query. Concurrent reads of a URL share one fetch; a successful document is reused for `cacheTtlMs` unless `refresh` is set. Matching and ordering read only the document; installation status and compatibility are computed for the returned page on every call.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> search(Map<String, Object?> url) {
    return _rpc.call('pluginMarket/search', {'url': url});
  }

  /// Replace the configured index sources through Settings, without remounting this service. `plugin-market/changed` announces the committed list. A URL already configured is kept as written, so a client can add or remove sources beside one that `listIndexes` reports as unusable.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> setIndexes(Map<String, Object?> urls) {
    return _rpc.call('pluginMarket/setIndexes', {'urls': urls});
  }

}
