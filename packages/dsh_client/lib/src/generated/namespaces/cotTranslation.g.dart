// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `cotTranslation`.
class CotTranslationApi {
  CotTranslationApi(this._rpc);

  final UnaryRpc _rpc;

  /// Read accepted translation preferences and the current request limit without sending text.
  Future<Object?> limits() {
    return _rpc.call('cotTranslation/limits', const <String, Object?>{});
  }

  /// Translate one displayed fragment through the reader\
  Future<Object?> translate(Map<String, Object?> request) {
    return _rpc.call('cotTranslation/translate', {'request': request});
  }

}
