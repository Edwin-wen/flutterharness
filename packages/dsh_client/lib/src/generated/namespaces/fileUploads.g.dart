// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `fileUploads`.
class FileUploadsApi {
  FileUploadsApi(this._rpc);

  final UnaryRpc _rpc;

  /// Persist one encoded upload and stage it under the Agent receiver selected by Typert.
  Future<Object?> upload(Map<String, Object?> agent) {
    return _rpc.call('fileUploads/upload', {'agent': agent});
  }

}
