// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';
import '../../transport/mux_connection.dart';

/// Remote namespace `workspaceFiles`.
class WorkspaceFilesApi {
  WorkspaceFilesApi(this._rpc, this._mux);

  final UnaryRpc _rpc;

  final MuxConnection _mux;

  /// Watch one file or a directory\
  ///
  /// Weakly typed: typert tool schema: selected union branches overlap or have no required discriminator
  Stream<Object?> changes(Map<String, Object?> workspaceFileScope) {
    final stream = _mux.open('workspaceFiles/changes', {'workspaceFileScope': workspaceFileScope});
    return stream.items;
  }

  /// List the direct children of one directory inside the Session\
  Future<Object?> list(Map<String, Object?> workspaceFileScope) {
    return _rpc.call('workspaceFiles/list', {'workspaceFileScope': workspaceFileScope});
  }

  /// Read one page of lines from a UTF-8 file readable by the filesystem backend.
  Future<Object?> read(Map<String, Object?> workspaceFileScope) {
    return _rpc.call('workspaceFiles/read', {'workspaceFileScope': workspaceFileScope});
  }

  /// Read a complete regular file or one byte range without text decoding.
  ///
  /// Weakly typed: typert tool schema: unsupported selected reference Uint8Array
  Future<Object?> readBytes(Map<String, Object?> workspaceFileScope) {
    return _rpc.call('workspaceFiles/readBytes', {'workspaceFileScope': workspaceFileScope});
  }

  /// Search files and their inferred ancestor directories with packaged ripgrep. Native ignore rules apply unless disabled; VCS metadata, symlinks and empty directories are absent. Within the bounded set of listed files, matches sort by depth, then workspace-relative path.
  Future<Object?> search(Map<String, Object?> workspaceFileScope) {
    return _rpc.call('workspaceFiles/search', {'workspaceFileScope': workspaceFileScope});
  }

  /// Report one regular file\
  Stream<Object?> stat(Map<String, Object?> workspaceFileScope) {
    final stream = _mux.open('workspaceFiles/stat', {'workspaceFileScope': workspaceFileScope});
    return stream.items;
  }

}
