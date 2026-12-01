import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_client/generated.dart';
import 'package:flutter/foundation.dart';

import '../platform/repositories.dart';
import 'interaction_responder.dart';

/// Outcome of a pending human interaction, keyed by the Host's event id.
final class PendingApproval {
  PendingApproval({
    required this.eventId,
    required this.agentId,
    required this.request,
  });

  final String eventId;
  final String agentId;
  final ApprovalRequest request;
}

final class PendingQuestion {
  PendingQuestion({
    required this.eventId,
    required this.agentId,
    required this.question,
  });

  final String eventId;
  final String agentId;
  final UserQuestion question;
}

/// Application-wide connection and session state.
///
/// Owns three things the rest of the app should not juggle:
///
///  * the pairing lifecycle (one Host at a time),
///  * the forwarded-event channel, which is connection-scoped rather than
///    conversation-scoped, and is the only source of approvals and questions,
///  * the session list.
///
/// ## Why pairing is not persisted (M1)
///
/// A Harness cookie is spent by the WebSocket it authorized: once that socket
/// closes, the Host refuses the credential. So an app restart always needs the
/// launch token again, and persisting the cookie would buy nothing. The token is
/// an owner-privileged secret, so it belongs in Keychain/Keystore/HUKS rather
/// than plain preferences — deferred to M2 with the platform abstraction layer.
class AppState extends ChangeNotifier {
  AppState({PairingRepository? pairings}) : _pairings = pairings ?? PairingRepository();

  final PairingRepository _pairings;
  bool _restoring = false;
  bool _hadSavedPairing = false;
  bool _forgetOnNextFailure = false;
  String? _restoreMessage;

  DshClient? _client;
  StreamSubscription<Object?>? _eventsSub;
  String? _eventsClientId;
  HostAuthority? _authority;
  String? _launchToken;
  Timer? _retryTimer;
  int _retryAttempt = 0;
  bool _reconnecting = false;

  HostConnectionState _connection = HostConnectionState.disconnected;
  List<SessionSummary> _sessions = const <SessionSummary>[];
  bool _loadingSessions = false;
  String? _error;

  final Map<String, PendingApproval> _approvals = <String, PendingApproval>{};
  final Map<String, PendingQuestion> _questions = <String, PendingQuestion>{};

  HostConnectionState get connection => _connection;

  /// True while a stored pairing is being restored at startup.
  bool get restoring => _restoring;

  /// Why the stored pairing was dropped, shown once on the pairing screen.
  String? get restoreMessage => _restoreMessage;

  /// Whether this launch found a stored pairing.
  ///
  /// Used to keep the user in the Harness flow when a restore fails for a
  /// transient reason: dropping them on a mode picker would discard the choice
  /// they already made.
  bool get hadSavedPairing => _hadSavedPairing;

  /// How the pairing is protected, for the settings surface.
  String get storageProtection => _pairings.protectionLabel;

  List<SessionSummary> get sessions => _sessions;
  bool get loadingSessions => _loadingSessions;
  String? get error => _error;
  HostAuthority? get authority => _authority;
  bool get isConnected => _connection == HostConnectionState.connected;

  /// True while an automatic reconnect is in flight.
  bool get reconnecting => _reconnecting;

  /// Whether a retry is possible without asking the user for anything: the
  /// token stays in memory for the process lifetime and is never persisted.
  bool get canAutoReconnect => _launchToken != null;

  /// Approvals the Host is waiting on, newest last.
  List<PendingApproval> get approvals => _approvals.values.toList(growable: false);
  List<PendingQuestion> get questions => _questions.values.toList(growable: false);

  /// Unary caller, for feature code that needs an ad-hoc endpoint.
  UnaryRpc? get rpc => _client?.rpc;

  /// Mux, for opening streams outside the conversation controller.
  MuxConnection? get mux => _client?.mux;

  /// Pair from the full line the Host prints at startup.
  ///
  /// Throws [FormatException] when the text carries no token, so the caller can
  /// distinguish "user pasted the wrong thing" from a network failure.
  Future<void> pair(
    String launchLine, {
    Duration connectTimeout = const Duration(seconds: 15),
  }) async {
    final parsed = parseLaunchUrl(launchLine);
    if (parsed == null) {
      throw const FormatException(
        '这行地址里没有 token。请粘贴 Host 启动时打印的完整一行，'
        '形如 http://192.168.1.23:3080/?token=…',
      );
    }
    _error = null;
    _launchToken = parsed.token;
    await _client?.dispose();
    _client = null;
    _authority = parsed.authority;

    final client = DshClient(
      authority: parsed.authority,
      launchToken: () async => parsed.token,
      connectTimeout: connectTimeout,
    );
    _client = client;
    client.states.listen((state) {
      _connection = state;
      // A Harness socket is cheaper to reopen than to keep alive across a
      // backgrounded app: the Host drops peers that go quiet for two heartbeat
      // intervals. Reconnecting on demand is what makes switching apps usable.
      if (state == HostConnectionState.interrupted) _scheduleRetry();
      if (state == HostConnectionState.connected) {
        _retryTimer?.cancel();
        _retryTimer = null;
        _retryAttempt = 0;
        _reconnecting = false;
      }
      notifyListeners();
    });

    try {
      await client.connect();
      await _openEventChannel();
      await refreshSessions();
      // Only store a pairing that actually worked: saving a token before it is
      // proven would leave the next launch retrying a dead credential.
      await _pairings.save(launchLine);
      // A working pairing supersedes whatever the last attempt complained about.
      _restoreMessage = null;
    } catch (error) {
      _error = describeFailure(error);
      _connection = HostConnectionState.disconnected;
      // The token is a per-process credential: once the Host restarts or
      // revokes it, keeping it only produces a failing launch next time.
      if (error is DshAuthError || error is DshTrustError) {
        await _pairings.clear();
        if (_forgetOnNextFailure) {
          _restoreMessage = error is DshAuthError
              ? '上次保存的配对已失效（Host 重启会换新 token），请重新粘贴地址。'
              : '上次保存的 Host 地址已不被信任，请检查 --trusted-host 后重新粘贴。';
        }
      }
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  /// Restore a pairing saved by a previous launch.
  ///
  /// Returns whether it connected. A stored token that the Host rejects is
  /// dropped rather than retried, and the reason is kept for the pairing screen.
  Future<bool> restoreSavedPairing() async {
    if (_connection == HostConnectionState.connected) return true;
    _restoring = true;
    notifyListeners();
    try {
      final record = await _pairings.read();
      if (record == null) return false;
      _hadSavedPairing = true;
      _forgetOnNextFailure = true;
      try {
        // A restore the user did not ask for must not hold the launch hostage.
        await pair(record.launchUrl, connectTimeout: const Duration(seconds: 6));
        return true;
      } on Object {
        // `pair` already recorded whether this was an auth/trust failure and
        // cleared the record if so.
        return false;
      } finally {
        _forgetOnNextFailure = false;
      }
    } finally {
      _restoring = false;
      notifyListeners();
    }
  }

  /// Forget the stored pairing and disconnect.
  ///
  /// Offered in the UI because Harness has no logout: this is the only way a
  /// user can make the phone forget an owner-privileged token.
  Future<void> forgetHost() async {
    await _pairings.clear();
    _restoreMessage = null;
    await disconnect();
  }

  /// Dismiss the one-shot restore explanation.
  void clearRestoreMessage() {
    if (_restoreMessage == null) return;
    _restoreMessage = null;
    notifyListeners();
  }

  /// Reconnect after a dropped socket.
  ///
  /// The Host spends the cookie with the socket, so this always re-exchanges the
  /// token; it never retries the old credential.
  Future<void> reconnect() async {
    final client = _client;
    if (client == null) return;
    if (_reconnecting) return;
    _reconnecting = true;
    _error = null;
    notifyListeners();
    try {
      await client.reconnect();
      await _openEventChannel();
      await refreshSessions();
      _retryAttempt = 0;
      _error = null;
    } on DshAuthError {
      // The token itself is spent: retrying cannot help.
      _retryTimer?.cancel();
      _retryTimer = null;
      _error = '启动 token 已失效，请重新配对。';
    } on DshTrustError catch (error) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _error = describeFailure(error);
    } finally {
      _reconnecting = false;
      notifyListeners();
    }
  }

  /// Retry a dropped connection with capped backoff.
  ///
  /// Capped rather than unbounded: a phone that goes out of Wi-Fi range should
  /// settle into a steady retry, not spin.
  void _scheduleRetry() {
    if (!canAutoReconnect) return;
    _retryTimer?.cancel();
    const caps = <int>[1000, 2000, 4000, 8000, 10000];
    final delayMs = caps[_retryAttempt.clamp(0, caps.length - 1)];
    _retryAttempt++;
    _retryTimer = Timer(Duration(milliseconds: delayMs), () {
      if (_connection == HostConnectionState.interrupted) {
        unawaited(reconnect());
      }
    });
  }

  /// Called when the app returns to the foreground.
  ///
  /// Background restrictions commonly kill the socket without the client
  /// noticing, so a resume is the reliable moment to notice and repair.
  Future<void> onResumed() async {
    if (_connection == HostConnectionState.connected) {
      // The socket may have died while the process was frozen without a close
      // frame ever arriving; a heartbeat round trip is the only proof of life.
      return;
    }
    if (_connection == HostConnectionState.interrupted && canAutoReconnect) {
      _retryTimer?.cancel();
      _retryTimer = null;
      await reconnect();
    }
  }

  Future<void> disconnect() async {
    await _eventsSub?.cancel();
    _eventsSub = null;
    _eventStream?.cancel();
    _eventStream = null;
    _eventsClientId = null;
    _approvals.clear();
    _questions.clear();
    await _client?.dispose();
    _client = null;
    _launchToken = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryAttempt = 0;
    _sessions = const <SessionSummary>[];
    _connection = HostConnectionState.disconnected;
    notifyListeners();
  }

  /// Mount `$events` — the only channel carrying approvals and questions.
  Future<void> _openEventChannel() async {
    await _eventsSub?.cancel();
    _eventsSub = null;
    _eventStream?.cancel();
    _eventStream = null;
    _eventsClientId = null;

    final client = _client;
    if (client == null) return;
    final stream = client.openStream(remoteEventStreamEndpoint, const <String, Object?>{});
    _eventsSub = stream.items.listen(
      (item) {
        final frame = RemoteEventFrame.decode(item);
        switch (frame) {
          case RemoteEventReadyFrame(:final ready):
            _eventsClientId = ready.clientId;
          case RemoteEventInvocation():
            _onInvocation(frame);
          case RemoteEventCancelled(:final eventId):
            // The Host settled the waterfall itself; the card must disappear or
            // the user will answer a request nobody is listening for.
            final removed = _approvals.remove(eventId) != null ||
                _questions.remove(eventId) != null;
            if (removed) notifyListeners();
          case RemoteEventEmit():
            break;
        }
      },
      onError: (Object error) {
        _error = describeFailure(error);
        notifyListeners();
      },
    );
    _eventStream = stream;
  }

  RemoteStream? _eventStream;

  void _onInvocation(RemoteEventInvocation invocation) {
    if (invocation.isApproval) {
      _approvals[invocation.eventId] = PendingApproval(
        eventId: invocation.eventId,
        agentId: invocation.agentId,
        request: ApprovalRequest.fromEvent(invocation),
      );
    } else if (invocation.isQuestion) {
      _questions[invocation.eventId] = PendingQuestion(
        eventId: invocation.eventId,
        agentId: invocation.agentId,
        question: UserQuestion.fromEvent(invocation),
      );
    } else {
      // An interaction this build does not know how to answer. Declining lets
      // another peer (or the Host's default) handle it instead of stalling.
      unawaited(_reply(invocation.eventId, RemoteEventReply.next));
      return;
    }
    notifyListeners();
  }

  Future<void> answerApproval(String eventId, ApprovalOutcome outcome) async {
    _approvals.remove(eventId);
    notifyListeners();
    await _reply(eventId, RemoteEventReply.result(outcome.wire));
  }

  Future<void> answerQuestion(
    String eventId,
    List<QuestionAnswer> answers,
  ) async {
    _questions.remove(eventId);
    notifyListeners();
    await _reply(eventId, RemoteEventReply.result(buildQuestionReply(answers)));
  }

  /// Decline to answer, handing the request back to the Host.
  Future<void> declineInteraction(String eventId) async {
    _approvals.remove(eventId);
    _questions.remove(eventId);
    notifyListeners();
    await _reply(eventId, RemoteEventReply.next);
  }

  /// Sends answers to pending interactions.
  ///
  /// Read lazily so it always cites the current event-stream generation.
  InteractionResponder? get _responder {
    final rpc = _client?.rpc;
    if (rpc == null) return null;
    return InteractionResponder(rpc: rpc, clientId: () => _eventsClientId);
  }

  Future<void> _reply(String eventId, RemoteEventReply reply) async {
    final responder = _responder;
    if (responder == null) return;
    try {
      final sent = await responder.reply(eventId, reply);
      if (!sent) {
        _error = '事件通道尚未就绪，这次应答没有发送。请稍后重试。';
        notifyListeners();
      }
    } on DshException catch (error) {
      _error = describeFailure(error);
      notifyListeners();
    }
  }

  Future<void> refreshSessions() async {
    final client = _client;
    if (client == null || client.rpc == null || client.mux == null) return;
    _loadingSessions = true;
    notifyListeners();
    try {
      final api = SessionApi(client.rpc!, client.mux!);
      final value = await api.list(const <String, Object?>{});
      _sessions = decodeSessionList(value);
      _error = null;
    } on DshException catch (error) {
      _error = describeFailure(error);
    } finally {
      _loadingSessions = false;
      notifyListeners();
    }
  }

  /// Create a fresh conversation and return its id.
  Future<String> createSession() async {
    final client = _client;
    if (client?.rpc == null || client?.mux == null) {
      throw StateError('Not connected');
    }
    final api = SessionApi(client!.rpc!, client.mux!);
    final value = await api.create(const <String, Object?>{});
    if (value is! Map<String, Object?>) {
      throw const DshProtocolError('session/create returned no object');
    }
    final id = value['sessionId'];
    if (id is! String) {
      throw const DshProtocolError('session/create returned no sessionId');
    }
    await refreshSessions();
    return id;
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    unawaited(_eventsSub?.cancel());
    _eventStream?.cancel();
    unawaited(_client?.dispose());
    super.dispose();
  }
}

/// Turn any failure into one line a user can act on.
///
/// The distinctions matter: a trust-fence rejection and a rejected token have
/// completely different fixes, and collapsing them into "连接失败" costs the
/// user the only clue they had.
String describeFailure(Object error) {
  return switch (error) {
    DshTrustError() =>
      'Host 拒绝了这台设备的地址。请用 --trusted-host 启动 Host，或直接用它的绑定 IP 访问。',
    DshAuthError() => '启动 token 无效或已过期。Host 每次重启都会换新 token。',
    DshRemoteError(:final code, :final message) => '[$code] $message',
    DshTransportError(:final message) => '网络错误：$message',
    DshProtocolError(:final message) => '协议不匹配：$message',
    FormatException(:final message) => message,
    _ => '$error',
  };
}
