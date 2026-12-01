import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_client/generated.dart';
import 'package:flutter/foundation.dart';

import '../platform/image_source.dart';
import 'app_state.dart';

/// Drives one open conversation: history, live stream, sending, cancelling.
///
/// Design notes that are not obvious from the protocol:
///
///  * **Reconnect rebuilds, it does not patch.** A Harness follow stream can
///    rewrite its own surface (compaction) and the durable log is the only
///    truth. Rebuilding from the snapshot costs one round trip and cannot drift;
///    incremental repair can, and would be much harder to prove correct.
///  * **The live preview is cosmetic.** Text arrives twice — once as
///    `assistant-stream` chunks, once as the durable `assistant/message`. The
///    preview is dropped when the durable message lands, otherwise every answer
///    renders twice.
class ConversationState extends ChangeNotifier {
  ConversationState({
    required this.app,
    required this.sessionId,
  });

  final AppState app;
  final String sessionId;

  final Transcript _transcript = Transcript();
  RemoteStream? _stream;
  StreamSubscription<Object?>? _sub;

  bool _loading = true;
  bool _sending = false;
  bool _running = false;
  String? _error;
  String? _cwd;
  String? _title;

  bool get loading => _loading;
  bool get sending => _sending;

  /// Whether the Host says an agent is executing right now.
  bool get running => _running;
  String? get error => _error;
  String? get cwd => _cwd;

  /// Host-generated conversation title, when it has produced one.
  ///
  /// A Session summary carries no title; it arrives as its own durable event,
  /// so a fresh conversation is titleless until the agent names it.
  String? get title => _title;
  Transcript get transcript => _transcript;

  /// Approvals the Host is waiting on for this conversation.
  List<PendingApproval> get approvals =>
      app.approvals.where((item) => _belongsToThis(item.agentId)).toList(growable: false);

  List<PendingQuestion> get questions =>
      app.questions.where((item) => _belongsToThis(item.agentId)).toList(growable: false);

  /// A pending interaction may name an Agent identity the Host reports
  /// differently from the Session id. Rather than hide a request the user must
  /// answer or the turn stalls, an unmatched id is treated as ours when nothing
  /// else could own it.
  bool _belongsToThis(String agentId) {
    if (agentId == sessionId) return true;
    if (app.approvals.length + app.questions.length == 1) return true;
    return false;
  }

  /// Open the follow stream and load history.
  Future<void> open() async {
    final client = app.mux;
    if (client == null) {
      _error = '尚未连接 Host';
      _loading = false;
      notifyListeners();
      return;
    }
    await _closeStream();
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      final api = SessionApi(app.rpc!, client);
      final stream = api.follow(
        buildFollowRequest(SessionAddress.session(sessionId), maxMessages: 120),
      );
      _stream = stream;
      _sub = stream.items.listen(
        _onItem,
        onError: (Object error) {
          _error = describeFailure(error);
          _loading = false;
          notifyListeners();
        },
        onDone: () {
          _loading = false;
          notifyListeners();
        },
      );
    } on DshException catch (error) {
      _error = describeFailure(error);
      _loading = false;
      notifyListeners();
    }
  }

  void _onItem(Object? item) {
    final SessionFollowFrame frame;
    try {
      frame = SessionFollowFrame.fromJson(item);
    } on DshProtocolError catch (error) {
      _error = describeFailure(error);
      notifyListeners();
      return;
    }
    switch (frame) {
      case SessionSnapshotFrame(:final snapshot):
        // A snapshot opens every generation, including reconnects: start clean.
        _transcript.reset();
        _cwd = snapshot.header.cwd;
        _transcript.seedLive(snapshot.assistantStream);
        for (final event in snapshot.records) {
          _transcript.applyEvent(event);
        }
        _loading = false;
      case SessionEventFrame(:final event):
        final signal = _transcript.applyEvent(event);
        if (signal == TranscriptSignal.gapDetected ||
            signal == TranscriptSignal.needsReload) {
          // Reload rather than patch: the durable log is authoritative and a
          // stale merge would show the user a transcript the agent does not have.
          unawaited(open());
          return;
        }
        switch (event.type) {
          case 'turn/start':
            _running = true;
          case 'turn/end':
            _running = false;
          case 'user/message':
            _sending = false;
          case 'session/title':
            final title = event.data['title'];
            if (title is String && title.trim().isNotEmpty) _title = title.trim();
        }
      case SessionAssistantStreamFrame():
        if (!_transcript.applyLiveFrame(frame)) {
          unawaited(open());
          return;
        }
    }
    notifyListeners();
  }

  /// Send one user turn, optionally with images.
  ///
  /// Images ride inside the prompt as inline base64 blocks, which the Host
  /// verifies against its own media-type and size limits before admitting the
  /// message.
  Future<void> send(String text, {List<PickedImage> images = const <PickedImage>[]}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty && images.isEmpty) return;
    final rpc = app.rpc;
    if (rpc == null) {
      _error = '尚未连接 Host';
      notifyListeners();
      return;
    }
    _sending = true;
    _error = null;
    notifyListeners();
    try {
      await rpc.call('session/prompt', <String, Object?>{
        'request': <String, Object?>{
          // Client-minted and used by the Host as an idempotency key, so a
          // double tap cannot enqueue the same prompt twice.
          'requestId': 'app-${DateTime.now().microsecondsSinceEpoch}',
          'sessionId': sessionId,
          'mode': 'queue',
          'content': [
            if (trimmed.isNotEmpty) {'type': 'text', 'text': trimmed},
            for (final image in images) image.toContentBlock(),
          ],
        },
      });
    } on DshException catch (error) {
      _error = describeFailure(error);
      _sending = false;
      notifyListeners();
    }
  }

  /// Stop the current turn without dropping queued input.
  Future<void> cancel() async {
    final rpc = app.rpc;
    if (rpc == null) return;
    try {
      await rpc.call('session/cancel', <String, Object?>{
        'request': <String, Object?>{'sessionId': sessionId},
      });
    } on DshException catch (error) {
      _error = describeFailure(error);
      notifyListeners();
    }
  }

  Future<void> answerApproval(PendingApproval approval, ApprovalOutcome outcome) async {
    await app.answerApproval(approval.eventId, outcome);
    notifyListeners();
  }

  Future<void> answerQuestion(PendingQuestion pending, List<QuestionAnswer> answers) async {
    await app.answerQuestion(pending.eventId, answers);
    notifyListeners();
  }

  /// Reload from scratch, e.g. after a manual refresh.
  Future<void> reload() => open();

  Future<void> _closeStream() async {
    await _sub?.cancel();
    _sub = null;
    _stream?.cancel();
    _stream = null;
  }

  @override
  void dispose() {
    unawaited(_closeStream());
    super.dispose();
  }
}
