// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `liveshareShares`.
class LiveshareSharesApi {
  LiveshareSharesApi(this._rpc);

  final UnaryRpc _rpc;

  /// Add source Sessions to one share this host already publishes.
  Future<Object?> addSessions(Map<String, Object?> request) {
    return _rpc.call('liveshareShares/addSessions', {'request': request});
  }

  /// Read the Liveshare server\
  Future<Object?> audit(Map<String, Object?> request) {
    return _rpc.call('liveshareShares/audit', {'request': request});
  }

  /// Read the endpoints plugins currently offer.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> capabilities() {
    return _rpc.call('liveshareShares/capabilities', const <String, Object?>{});
  }

  /// Publish one Session and store the share.
  Future<Object?> create(Map<String, Object?> request) {
    return _rpc.call('liveshareShares/create', {'request': request});
  }

  /// Report this host\
  Future<Object?> identity(Map<String, Object?> request) {
    return _rpc.call('liveshareShares/identity', {'request': request});
  }

  /// Refresh titles and Liveshare server authority, then list this host\
  Future<Object?> list() {
    return _rpc.call('liveshareShares/list', const <String, Object?>{});
  }

  /// Read the Liveshare server address the owner saved.
  Future<Object?> relay() {
    return _rpc.call('liveshareShares/relay', const <String, Object?>{});
  }

  /// Replace one share\
  Future<Object?> setCapabilities(Map<String, Object?> request) {
    return _rpc.call('liveshareShares/setCapabilities', {'request': request});
  }

  /// Choose the Liveshare server address later shares publish to.
  Future<Object?> setRelay(Map<String, Object?> request) {
    return _rpc.call('liveshareShares/setRelay', {'request': request});
  }

  /// Stop one share locally, revoke its forks, and delete its row on the Liveshare server when reachable.
  Future<Object?> stop(Map<String, Object?> request) {
    return _rpc.call('liveshareShares/stop', {'request': request});
  }

  /// Register one throwaway share to check whether this host may publish.
  Future<Object?> testPublish(Map<String, Object?> request) {
    return _rpc.call('liveshareShares/testPublish', {'request': request});
  }

  /// Check that the effective Liveshare server answers at all.
  Future<Object?> testRelay() {
    return _rpc.call('liveshareShares/testRelay', const <String, Object?>{});
  }

  /// Change one share\
  Future<Object?> updatePermissions(Map<String, Object?> request) {
    return _rpc.call('liveshareShares/updatePermissions', {'request': request});
  }

}
