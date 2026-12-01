// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';
import '../../transport/mux_connection.dart';

/// Remote namespace `workspace`.
class WorkspaceApi {
  WorkspaceApi(this._rpc, this._mux);

  final UnaryRpc _rpc;

  final MuxConnection _mux;

  /// Hide one known Session from Workspace grouping surfaces.
  Future<Object?> archiveSession(Map<String, Object?> request) {
    return _rpc.call('workspace/archiveSession', {'request': request});
  }

  /// Create or idempotently resolve one Workspace over an existing directory.
  Future<Object?> create(Map<String, Object?> request) {
    return _rpc.call('workspace/create', {'request': request});
  }

  /// Remove one Workspace registration while retaining files and Sessions.
  Future<Object?> delete(Map<String, Object?> request) {
    return _rpc.call('workspace/delete', {'request': request});
  }

  /// Stream a complete Workspace baseline followed by ordered increments. A non-owner receives only the Workspaces and Sessions `allows()` admits. When a delivered Workspace is no longer admitted at its next change or the next order change, the stream sends a `replace` frame with the complete filtered state instead of a `remove`, because a Client never resurrects a removed Workspace; a `remove` frame reports a deletion and reaches only a Client that received that Workspace.
  Stream<Object?> follow() {
    final stream = _mux.open('workspace/follow', const <String, Object?>{});
    return stream.items;
  }

  /// Initialize or reuse the default Workspace during first-use startup. The directory name is fixed, so the Host never renames or relocates an existing default; its initial title is that same name, which browser consumers label in the reader\
  ///
  /// Weakly typed: typert tool schema: unsupported undefined value
  Future<Object?> initializeDefault() {
    return _rpc.call('workspace/initializeDefault', const <String, Object?>{});
  }

  /// Move one Workspace within the registry display order.
  Future<Object?> insertBefore(Map<String, Object?> request) {
    return _rpc.call('workspace/insertBefore', {'request': request});
  }

  /// Move one accounted Session within a Workspace.
  Future<Object?> insertSessionBefore(Map<String, Object?> request) {
    return _rpc.call('workspace/insertSessionBefore', {'request': request});
  }

  /// Surface one known unarchived Session ahead of unpinned Sessions.
  Future<Object?> pinSession(Map<String, Object?> request) {
    return _rpc.call('workspace/pinSession', {'request': request});
  }

  /// Rename one Workspace to a unique non-blank title.
  Future<Object?> rename(Map<String, Object?> request) {
    return _rpc.call('workspace/rename', {'request': request});
  }

  /// Restore one archived Session to Workspace grouping surfaces.
  Future<Object?> unarchiveSession(Map<String, Object?> request) {
    return _rpc.call('workspace/unarchiveSession', {'request': request});
  }

  /// Remove one Session\
  Stream<Object?> unpinSession(Map<String, Object?> request) {
    final stream = _mux.open('workspace/unpinSession', {'request': request});
    return stream.items;
  }

}
