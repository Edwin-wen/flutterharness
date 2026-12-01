// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `deepseekChatImport`.
class DeepseekChatImportApi {
  DeepseekChatImportApi(this._rpc);

  final UnaryRpc _rpc;

  /// Report the limits the browser checks before uploading. Only the owner may import, so every other principal is refused.
  Future<Object?> limits() {
    return _rpc.call('deepseekChatImport/limits', const <String, Object?>{});
  }

}
