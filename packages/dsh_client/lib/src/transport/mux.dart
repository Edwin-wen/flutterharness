/// The Remote stream mux — Harness's one WebSocket for every logical stream.
///
/// Source of truth: `@deepseek-ai/dsh-api-gateway/src/stream-protocol.ts`.
///
/// One socket carries many logical streams keyed by `streamId`. Session
/// follow, control baselines, and the forwarded-event channel all ride here.
/// Parsing is strict: the Host rejects extra keys, and so do we — a permissive
/// parser would turn a Host upgrade into silent misbehaviour instead of a loud
/// failure.
library;

import 'dart:async';
import 'dart:convert';

import '../errors.dart';
import 'envelope.dart';

/// Exact route carrying every Remote stream.
const String remoteStreamMuxPath = '/api/remote.mux';

/// Gateway-internal endpoint carrying the forwarded-event channel.
const String remoteEventStreamEndpoint = r'$events';

/// Gateway-internal unary endpoint that answers one pending waterfall.
const String remoteEventResultEndpoint = r'$events/result';

/// Whether this peer may answer human interactions.
///
/// This is declared when exchanging the launch token and cannot be changed on
/// a live connection. A `none` peer cannot mount `$events` at all, which is why
/// moving between foreground and background requires a reconnect rather than a
/// flag flip.
enum ConnectionInteractions {
  /// The peer participates in approvals and questions.
  answer('answer'),

  /// The peer observes only. Use this while the app is backgrounded so it does
  /// not race the desktop for the same approval prompt.
  none('none');

  const ConnectionInteractions(this.wire);

  final String wire;
}

/// Client → Host mux frames.
sealed class MuxClientFrame {
  const MuxClientFrame();

  Map<String, Object?> toJson();
}

/// Open one logical stream.
final class MuxOpen extends MuxClientFrame {
  const MuxOpen({required this.streamId, required this.endpoint, required this.args});

  final String streamId;

  /// `<namespace>/<method>`, or a gateway-internal endpoint such as `$events`.
  final String endpoint;

  /// Arguments object; the Host requires exactly one `args` field in the payload.
  final Map<String, Object?> args;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
        'type': 'open',
        'streamId': streamId,
        'endpoint': endpoint,
        'payload': <String, Object?>{'args': args},
      };
}

/// Send one item up a stream.
///
/// Most Harness streams never take an uplink, but the ones that do (agent-scoped
/// waterfall replies) expect the item to arrive on the same logical stream.
final class MuxItem extends MuxClientFrame {
  const MuxItem({required this.streamId, this.value});

  final String streamId;
  final Object? value;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
        'type': 'item',
        'streamId': streamId,
        // Omitted rather than sent as null when absent: the Host distinguishes
        // "no value key" from "value is null".
        if (value != null) 'value': value,
      };
}

/// Half-close the uplink. The downlink may continue.
final class MuxEnd extends MuxClientFrame {
  const MuxEnd(this.streamId);

  final String streamId;

  @override
  Map<String, Object?> toJson() => <String, Object?>{'type': 'end', 'streamId': streamId};
}

/// Cancel the whole logical stream.
final class MuxCancel extends MuxClientFrame {
  const MuxCancel(this.streamId);

  final String streamId;

  @override
  Map<String, Object?> toJson() => <String, Object?>{'type': 'cancel', 'streamId': streamId};
}

/// Host → client mux frames.
sealed class MuxServerFrame {
  const MuxServerFrame(this.streamId);

  final String streamId;

  /// Decode one text frame.
  ///
  /// Throws [DshProtocolError] on anything the Host would not have sent.
  static MuxServerFrame decode(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException catch (error) {
      throw DshProtocolError('stream frame is not JSON', cause: error);
    }
    if (decoded is! Map<String, Object?>) {
      throw DshProtocolError('stream frame is not an object');
    }
    final type = decoded['type'];
    final streamId = decoded['streamId'];
    if (streamId is! String || streamId.isEmpty) {
      throw DshProtocolError('stream frame has no streamId');
    }
    switch (type) {
      case 'item':
        return MuxItemFrame(streamId, decoded['value']);
      case 'end':
        return MuxEndFrame(streamId);
      case 'error':
        return MuxErrorFrame(streamId, RpcEnvelope.decodeFailure(decoded['error']));
      default:
        throw DshProtocolError('unknown stream frame type: $type');
    }
  }
}

/// One item travelling down a logical stream.
final class MuxItemFrame extends MuxServerFrame {
  const MuxItemFrame(super.streamId, this.value);

  final Object? value;
}

/// The Host finished the stream normally.
///
/// Note that "finished" is per-stream, not per-socket: the mux stays open for
/// every other stream.
final class MuxEndFrame extends MuxServerFrame {
  const MuxEndFrame(super.streamId);
}

/// The Host failed this logical stream.
///
/// The mux itself remains usable; only this stream is dead.
final class MuxErrorFrame extends MuxServerFrame {
  const MuxErrorFrame(super.streamId, this.error);

  final DshRemoteError error;
}

/// Handle to one logical stream opened on the mux.
final class RemoteStream {
  /// Constructed by [MuxConnection]; not part of the public surface.
  RemoteStream(this.endpoint, this._items, this._onCancel);

  /// The endpoint this stream was opened against, for diagnostics.
  final String endpoint;

  final StreamController<Object?> _items;
  final void Function() _onCancel;

  /// Downlink items as delivered by the Host.
  Stream<Object?> get items => _items.stream;

  bool _cancelled = false;

  /// Ask the Host to cancel. Idempotent; safe after the stream ended.
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _onCancel();
  }
}
