// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';
import '../../transport/mux_connection.dart';

/// Remote namespace `account`.
class AccountApi {
  AccountApi(this._rpc, this._mux);

  final UnaryRpc _rpc;

  final MuxConnection _mux;

  /// Cancel only the named attempt; committing attempts settle before returning.
  Future<Object?> cancelSignIn(Map<String, Object?> attemptId) {
    return _rpc.call('account/cancelSignIn', {'attemptId': attemptId});
  }

  /// Query Platform recharge and bonus wallet balances independently of profile data.
  Future<Object?> getBalance(Map<String, Object?> client) {
    return _rpc.call('account/getBalance', {'client': client});
  }

  /// Query localized content of a notification, including one already consumed.
  Future<Object?> getNotificationContent(Map<String, Object?> id) {
    return _rpc.call('account/getNotificationContent', {'id': id});
  }

  /// Query unconsumed account notifications in server order without reading profile data.
  Future<Object?> getNotifications(Map<String, Object?> client) {
    return _rpc.call('account/getNotifications', {'client': client});
  }

  /// Query Platform profile independently of wallet balances. A ready result whose stable profile ID first becomes available or changes notifies identity-enabled watch consumers, so they re-read getPlatformSession; repeated IDs stay silent.
  Future<Object?> getProfile(Map<String, Object?> client) {
    return _rpc.call('account/getProfile', {'client': client});
  }

  /// Read stored-account presence and the latest login attempt.
  Future<Object?> getState() {
    return _rpc.call('account/getState', const <String, Object?>{});
  }

  /// Inspect running work before sign-out.
  Future<Object?> hasRunningAccountTasks() {
    return _rpc.call('account/hasRunningAccountTasks', const <String, Object?>{});
  }

  /// Report a notification interaction; the backend decides consumption.
  Future<Object?> reportNotificationEvent(Map<String, Object?> id) {
    return _rpc.call('account/reportNotificationEvent', {'id': id});
  }

  /// Remove the local grant while retaining API keys; the provider revokes it in the background.
  Future<Object?> signOut(Map<String, Object?> client) {
    return _rpc.call('account/signOut', {'client': client});
  }

  /// Join an active attempt or start browser authorization.
  Future<Object?> startSignIn(Map<String, Object?> client) {
    return _rpc.call('account/startSignIn', {'client': client});
  }

  /// Stream account state without the Host-only identity subscription option.
  Stream<Object?> watch() {
    final stream = _mux.open('account/watch', const <String, Object?>{});
    return stream.items;
  }

  /// Subscribe to live credential expiry without replay.
  Stream<Object?> watchExpiry() {
    final stream = _mux.open('account/watchExpiry', const <String, Object?>{});
    return stream.items;
  }

}
