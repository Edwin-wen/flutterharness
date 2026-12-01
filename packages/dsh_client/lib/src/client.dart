/// The end-to-end client: pairing, unary calls, and the stream mux.
///
/// This type owns the connection lifecycle, which is the part most likely to be
/// got wrong. Two rules it enforces so callers cannot accidentally break them:
///
///  * A reconnect always re-runs the launch-token exchange. Reusing a cookie
///    after its socket closed yields 401, and that 401 is indistinguishable from
///    an expired token unless we go back to `/connect`.
///  * Changing [ConnectionInteractions] always reconnects. The value is baked
///    into the cookie, so it cannot be changed on a live connection.
library;

import 'dart:async';

import 'transport/auth.dart';
import 'transport/mux.dart';
import 'transport/mux_connection.dart';
import 'transport/unary_rpc.dart';

/// Observable connection state for the UI layer.
enum HostConnectionState {
  /// No session and no socket.
  disconnected,

  /// Exchanging the launch token.
  pairing,

  /// Paired; opening the stream mux.
  connecting,

  /// Mux is open and usable.
  connected,

  /// Was connected, lost the socket. A reconnect is required.
  interrupted,
}

/// Supplies a launch token when a pairing needs one.
///
/// The token is deliberately not stored here: the Host prints it once, and a
/// client that persists it turns a one-time credential into a long-lived
/// secret. A UI prompts, a test returns a fixture.
typedef LaunchTokenProvider = Future<String> Function();

/// A paired Harness client.
final class DshClient {
  DshClient({
    required this.authority,
    required LaunchTokenProvider launchToken,
    ConnectionInteractions interactions = ConnectionInteractions.answer,
    Duration connectTimeout = const Duration(seconds: 15),
  })  : _launchToken = launchToken,
        _interactions = interactions,
        _connectTimeout = connectTimeout;

  /// Bound on the token exchange.
  ///
  /// A launch that restores a stale pairing wants this short: an unreachable
  /// Host otherwise stalls startup for a TCP SYN timeout before falling back.
  final Duration _connectTimeout;

  final HostAuthority authority;
  final LaunchTokenProvider _launchToken;

  ConnectionInteractions _interactions;
  HostSession? _session;
  MuxConnection? _mux;
  UnaryRpc? _rpc;
  HostConnectionState _state = HostConnectionState.disconnected;
  final StreamController<HostConnectionState> _states =
      StreamController<HostConnectionState>.broadcast();

  HostConnectionState get state => _state;

  /// Emits on every state change. A UI subscribes here rather than polling.
  Stream<HostConnectionState> get states => _states.stream;

  /// The live session, or null when not paired.
  HostSession? get session => _session;

  /// Unary calls, or null when not paired.
  UnaryRpc? get rpc => _rpc;

  /// The stream mux, or null when not connected.
  MuxConnection? get mux => _mux;

  /// Whether this peer may answer approvals and questions.
  ///
  /// Opening `$events` is meaningless unless this is true; a `none` peer never
  /// receives a waterfall request at all.
  bool get canAnswerInteractions => _interactions == ConnectionInteractions.answer;

  /// Pair and open the mux.
  Future<void> connect() async {
    if (_state == HostConnectionState.connected) return;
    _setState(HostConnectionState.pairing);
    try {
      final token = await _launchToken();
      final session = await exchangeLaunchToken(
        authority: authority,
        launchToken: token,
        interactions: _interactions,
        timeout: _connectTimeout,
      );
      _session = session;
      _rpc = UnaryRpc(session: session);
      _setState(HostConnectionState.connecting);
      final mux = await MuxConnection.connect(session);
      _mux = mux;
      _watchMux(mux);
      _setState(HostConnectionState.connected);
    } catch (error) {
      _setState(HostConnectionState.disconnected);
      rethrow;
    }
  }

  /// Re-pair from scratch.
  ///
  /// Required after any socket loss, and after moving between foreground
  /// (`answer`) and background (`none`).
  Future<void> reconnect() async {
    await _teardown();
    await connect();
  }

  /// Change whether this peer answers human interactions.
  ///
  /// Reconnects unconditionally when the value changes, because the Host bakes
  /// it into the cookie. Returns false when nothing needed to change.
  Future<bool> setInteractions(ConnectionInteractions interactions) async {
    if (_interactions == interactions) return false;
    _interactions = interactions;
    if (_state == HostConnectionState.connected) await reconnect();
    return true;
  }

  void _watchMux(MuxConnection mux) {
    // The Host spends the cookie with the socket, so a closed mux means the
    // whole pairing is dead even when only the TCP layer failed.
    unawaited(mux.onClosed.first.then((_) {
      if (!identical(_mux, mux)) return;
      _mux = null;
      _rpc?.close();
      _rpc = null;
      _session = null;
      _setState(HostConnectionState.interrupted);
    }));
  }

  /// Open a logical stream. Throws when not connected.
  RemoteStream openStream(String endpoint, Map<String, Object?> args) {
    final mux = _mux;
    if (mux == null) {
      throw StateError('Not connected; call connect() first');
    }
    return mux.open(endpoint, args);
  }

  Future<void> _teardown() async {
    final mux = _mux;
    _mux = null;
    await mux?.close();
    _rpc?.close();
    _rpc = null;
    _session = null;
    _setState(HostConnectionState.disconnected);
  }

  /// Close and release everything.
  Future<void> dispose() async {
    await _teardown();
    await _states.close();
  }

  void _setState(HostConnectionState next) {
    if (_state == next) return;
    _state = next;
    _states.add(next);
  }
}
