// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `cuaAccess`.
class CuaAccessApi {
  CuaAccessApi(this._rpc);

  final UnaryRpc _rpc;

  /// Load presentation icons separately from application decisions.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> applicationIcons() {
    return _rpc.call('cuaAccess/applicationIcons', const <String, Object?>{});
  }

  /// Read fresh stored application decisions without issuing a native request.
  Future<Object?> applications() {
    return _rpc.call('cuaAccess/applications', const <String, Object?>{});
  }

  /// Persist in-memory PTC execution through the existing profile editor and Loader lifecycle.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> enablePersistentPtc() {
    return _rpc.call('cuaAccess/enablePersistentPtc', const <String, Object?>{});
  }

  /// Open the macOS privacy pane selected by the user.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> openSettings(Map<String, Object?> permission) {
    return _rpc.call('cuaAccess/openSettings', {'permission': permission});
  }

  /// Read PTC execution state separately from native permission checks.
  Future<Object?> ptcConfiguration() {
    return _rpc.call('cuaAccess/ptcConfiguration', const <String, Object?>{});
  }

  /// Request the selected system privilege through the native provider.
  Future<Object?> requestPermission(Map<String, Object?> permission) {
    return _rpc.call('cuaAccess/requestPermission', {'permission': permission});
  }

  /// Clear this application\
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> retryApproval(Map<String, Object?> id) {
    return _rpc.call('cuaAccess/retryApproval', {'id': id});
  }

  /// Remove saved and session access and join affected operations.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> revoke(Map<String, Object?> id) {
    return _rpc.call('cuaAccess/revoke', {'id': id});
  }

  /// Inspect system privileges independently of application decisions and icons.
  Future<Object?> systemStatus() {
    return _rpc.call('cuaAccess/systemStatus', const <String, Object?>{});
  }

}
