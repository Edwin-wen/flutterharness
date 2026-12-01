// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';
import '../../transport/mux_connection.dart';

/// Remote namespace `productAnalytics`.
class ProductAnalyticsApi {
  ProductAnalyticsApi(this._rpc, this._mux);

  final UnaryRpc _rpc;

  final MuxConnection _mux;

  /// Read the collection policy.
  Future<Object?> enabled() {
    return _rpc.call('productAnalytics/enabled', const <String, Object?>{});
  }

  /// Submit selected Desktop fields with cached static environment and fresh identity. The first intake waits for bounded environment queries; concurrent intakes share them. Missing identity is omitted; failed environment fields carry fixed reasons.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> report(Map<String, Object?> event) {
    return _rpc.call('productAnalytics/report', {'event': event});
  }

  /// Stream the effective policy initially and after live configuration edits.
  Stream<Object?> watchPolicy() {
    final stream = _mux.open('productAnalytics/watchPolicy', const <String, Object?>{});
    return stream.items;
  }

}
