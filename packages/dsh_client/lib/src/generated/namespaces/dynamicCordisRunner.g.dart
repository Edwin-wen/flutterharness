// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `dynamicCordisRunner`.
class DynamicCordisRunnerApi {
  DynamicCordisRunnerApi(this._rpc);

  final UnaryRpc _rpc;

  /// Fetch Client code for the exact active run.
  Future<Object?> getClientCode(Map<String, Object?> agent) {
    return _rpc.call('dynamicCordisRunner/getClientCode', {'agent': agent});
  }

  /// Frame-wide inventory, grouped as one row per stable Plugin.
  Future<Object?> inventory() {
    return _rpc.call('dynamicCordisRunner/inventory', const <String, Object?>{});
  }

  /// Invoke an active Host method while rejecting stale Client runs.
  Future<Object?> invoke(Map<String, Object?> pluginId) {
    return _rpc.call('dynamicCordisRunner/invoke', {'pluginId': pluginId});
  }

  /// Report a Client guard rejection that happened after the Package completed activation.
  Future<Object?> reportClientGuardFailure(Map<String, Object?> agent) {
    return _rpc.call('dynamicCordisRunner/reportClientGuardFailure', {'agent': agent});
  }

  /// Record a post-load render failure for the exact active run.
  Future<Object?> reportRenderFailure(Map<String, Object?> agent) {
    return _rpc.call('dynamicCordisRunner/reportRenderFailure', {'agent': agent});
  }

  /// Submit a Client inspect result or failure for a pending query.
  Future<Object?> resolveInspectQuery(Map<String, Object?> agent) {
    return _rpc.call('dynamicCordisRunner/resolveInspectQuery', {'agent': agent});
  }

  /// Resolve one model-driven Client activation request.
  Future<Object?> resolveRequestRun(Map<String, Object?> requestId) {
    return _rpc.call('dynamicCordisRunner/resolveRequestRun', {'requestId': requestId});
  }

  /// Start Host code for an approved request or a direct panel gesture.
  Future<Object?> runHostHalf(Map<String, Object?> agent) {
    return _rpc.call('dynamicCordisRunner/runHostHalf', {'agent': agent});
  }

  /// Settle a direct panel run after this page loaded or failed its Client half.
  Future<Object?> settleUserRun(Map<String, Object?> agent) {
    return _rpc.call('dynamicCordisRunner/settleUserRun', {'agent': agent});
  }

  /// Stop a Plugin from the user panel and queue the resulting state change for the model\
  Future<Object?> stopFromPanel(Map<String, Object?> agent) {
    return _rpc.call('dynamicCordisRunner/stopFromPanel', {'agent': agent});
  }

  /// Replace the Host mirror of the Client inspect provider directory.
  Future<Object?> syncInspectManifest(Map<String, Object?> providers) {
    return _rpc.call('dynamicCordisRunner/syncInspectManifest', {'providers': providers});
  }

  /// Remove a Plugin from the user panel and queue the resulting state change for the model\
  Future<Object?> undefineFromPanel(Map<String, Object?> agent) {
    return _rpc.call('dynamicCordisRunner/undefineFromPanel', {'agent': agent});
  }

}
