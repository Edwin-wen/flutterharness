/// The mux connection: one WebSocket carrying every logical stream.
///
/// Source of truth: `@deepseek-ai/dsh-api-gateway/src/stream-server.ts` and
/// `src/client/stream-client.ts`.
///
/// Requirements that shape this class:
///
///  * One paired cookie authorizes one socket. A socket that closes takes the
///    cookie with it: the Host refuses later HTTP on that credential, so the
///    owner must re-exchange the launch token rather than retry the handshake.
///  * The Host pings on a fixed cadence and drops a peer that shows no activity
///    for two intervals. Mobile radios go quiet when idle, so the caller
///    supplies the keepalive policy.
///  * Stream ids are client-minted and must be unique for the socket's lifetime.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../errors.dart';
import 'auth.dart';
import 'mux.dart';

/// A live mux socket.
///
/// Opening one is the only way to receive stream items; unary calls stay on
/// plain HTTP.
final class MuxConnection {
  MuxConnection._(this._channel, this._session)
      : _subscription = _channel.stream.listen(null);

  final WebSocketChannel _channel;
  final HostSession _session;
  final StreamSubscription<dynamic> _subscription;
  final Random _random = Random.secure();

  final Map<String, _OpenStream> _streams = <String, _OpenStream>{};
  final StreamController<void> _closed = StreamController<void>.broadcast();
  Object? _closeReason;

  /// True once the socket has closed, for any reason.
  bool get isClosed => _closeReason != null;

  /// Emits once, when the socket closes for any reason.
  ///
  /// This is the signal to re-pair: the Host spends the cookie with the socket.
  Stream<void> get onClosed => _closed.stream;

  /// Connect to `api/remote.mux` with an authenticated session.
  ///
  /// `interactions` must match the value the cookie was minted with: a `none`
  /// peer cannot mount `$events`, and `$events` is exactly what approvals need.
  static Future<MuxConnection> connect(
    HostSession session, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    // The mux upgrade is authenticated: the Host calls `admit()` on it and
    // answers 401 without the cookie. `WebSocketChannel.connect` sends no
    // headers, so the dart:io carrier is required to attach credentials.
    final channel = IOWebSocketChannel.connect(
      session.authority.muxWebSocketUri,
      headers: <String, Object>{
        'cookie': session.cookie,
        'host': session.authority.authority,
      },
      connectTimeout: timeout,
    );
    try {
      await channel.ready.timeout(timeout);
    } on TimeoutException catch (error) {
      unawaited(channel.sink.close());
      throw DshTransportError('Timed out opening the stream mux', cause: error);
    } catch (error) {
      unawaited(channel.sink.close());
      // Include the peer's own words: a failed upgrade answers 401/403/400 and
      // the reason is only visible here.
      throw DshTransportError(
        'Could not open the stream mux at ${session.authority.muxWebSocketUri}',
        cause: error,
      );
    }
    final connection = MuxConnection._(channel, session);
    connection._listen();
    return connection;
  }

  void _listen() {
    _subscription.onData((dynamic data) {
      if (data is! String) {
        _fail(const DshProtocolError('mux delivered a non-text frame'));
        return;
      }
      final MuxServerFrame frame;
      try {
        frame = MuxServerFrame.decode(data);
      } on DshProtocolError catch (error) {
        _fail(error);
        return;
      }
      _dispatch(frame);
    });
    _subscription.onError((Object error) => _fail(error));
    _subscription.onDone(() => _fail(null));
  }

  void _dispatch(MuxServerFrame frame) {
    final stream = _streams[frame.streamId];
    if (stream == null) {
      // A frame for an unknown stream means the Host and this client disagree
      // about what is open. Dropping it silently would hide that, so the
      // connection fails loudly instead.
      _fail(DshProtocolError('frame for unknown stream ${frame.streamId}'));
      return;
    }
    switch (frame) {
      case MuxItemFrame(:final value):
        stream.controller.add(value);
      case MuxEndFrame():
        stream.controller.close();
        _streams.remove(frame.streamId);
      case MuxErrorFrame(:final error):
        stream.controller.addError(error);
        stream.controller.close();
        _streams.remove(frame.streamId);
    }
  }

  /// Open one logical stream and receive its items.
  ///
  /// The returned stream is single-subscription, matching the Host's ordering
  /// guarantee: items arrive exactly once, in order.
  RemoteStream open(String endpoint, Map<String, Object?> args) {
    if (isClosed) {
      throw DshTransportError('Stream mux is closed', cause: _closeReason);
    }
    final streamId = _mintStreamId(endpoint);
    final controller = StreamController<Object?>();
    _streams[streamId] = _OpenStream(controller);
    _send(MuxOpen(streamId: streamId, endpoint: endpoint, args: args));
    return RemoteStream(
      endpoint,
      controller,
      () {
        if (_streams.remove(streamId) != null) _send(MuxCancel(streamId));
      },
    );
  }

  void _send(MuxClientFrame frame) {
    if (isClosed) return;
    _channel.sink.add(jsonEncode(frame.toJson()));
  }

  void _fail(Object? reason) {
    if (_closeReason != null) return;
    _closeReason = reason;
    for (final stream in _streams.values) {
      if (reason != null && reason is DshRemoteError) {
        stream.controller.addError(reason);
      } else if (reason != null) {
        stream.controller.addError(
          DshTransportError('Stream ended when the mux closed', cause: reason),
        );
      }
      unawaited(stream.controller.close());
    }
    _streams.clear();
    // Emit before closing: a closed-but-never-fired broadcast stream leaves
    // listeners waiting forever.
    _closed.add(null);
    unawaited(_closed.close());
  }

  /// Close deliberately. The session cookie is spent: pair again before
  /// opening another socket.
  Future<void> close() async {
    _fail(null);
    await _subscription.cancel();
    await _channel.sink.close();
  }

  String _mintStreamId(String hint) {
    final suffix = List<int>.generate(8, (_) => _random.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hint.replaceAll('/', '-')}-$suffix';
  }

  HostSession get session => _session;
}

final class _OpenStream {
  _OpenStream(this.controller);

  final StreamController<Object?> controller;
}
