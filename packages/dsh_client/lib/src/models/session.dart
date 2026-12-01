/// Session-domain wire types.
///
/// Shapes mirror `@deepseek-ai/dsh-api-session-controller/src/types.ts` in Host
/// 0.2.2-rc.5. Only the surface a mobile client actually renders is modelled;
/// unknown fields are preserved rather than dropped, because the Host adds
/// fields additively and a strict reader would break on upgrade.
library;

import '../errors.dart';
import '../transport/auth.dart';

/// Durable identity selecting an ordinary Session or one direct subagent child.
sealed class SessionAddress {
  const SessionAddress();

  Map<String, Object?> toJson();

  /// An ordinary conversation.
  const factory SessionAddress.session(String sessionId) = _SessionAddress;

  /// A direct subagent child under [parentSessionId].
  const factory SessionAddress.subagent({
    required String parentSessionId,
    required String childSessionId,
    required SubagentMode mode,
  }) = _SubagentAddress;

  static SessionAddress fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw DshProtocolError('session address is not an object', cause: json);
    }
    return switch (json['kind']) {
      'session' => SessionAddress.session(_requireString(json, 'sessionId')),
      'subagent' => SessionAddress.subagent(
          parentSessionId: _requireString(json, 'parentSessionId'),
          childSessionId: _requireString(json, 'childSessionId'),
          mode: SubagentMode.fromWire(_requireString(json, 'mode')),
        ),
      final other => throw DshProtocolError('unknown session address kind: $other'),
    };
  }
}

final class _SessionAddress extends SessionAddress {
  const _SessionAddress(this.sessionId);

  final String sessionId;

  @override
  Map<String, Object?> toJson() => {'kind': 'session', 'sessionId': sessionId};
}

final class _SubagentAddress extends SessionAddress {
  const _SubagentAddress({
    required this.parentSessionId,
    required this.childSessionId,
    required this.mode,
  });

  final String parentSessionId;
  final String childSessionId;
  final SubagentMode mode;

  @override
  Map<String, Object?> toJson() => {
        'kind': 'subagent',
        'parentSessionId': parentSessionId,
        'childSessionId': childSessionId,
        'mode': mode.wire,
      };
}

/// How durable a subagent child is.
enum SubagentMode {
  oneShot('one-shot'),
  continuable('continuable'),
  unknown('unknown');

  const SubagentMode(this.wire);

  final String wire;

  static SubagentMode fromWire(String value) => SubagentMode.values.firstWhere(
        (mode) => mode.wire == value,
        orElse: () => SubagentMode.unknown,
      );
}

/// One row of `session/list`.
final class SessionSummary {
  const SessionSummary({
    required this.sessionId,
    required this.updatedAt,
    required this.running,
    required this.blank,
    required this.agentAvailable,
    this.cwd,
    this.parentSessionId,
    this.origin,
    this.formatStatus,
  });

  /// Identity used by every other session call.
  final String sessionId;

  /// Last activity, milliseconds since epoch.
  final int updatedAt;

  /// Whether an agent is executing right now.
  ///
  /// Distinct from [agentAvailable]: a Session can own a live agent that is
  /// idle. Progress affordances read this, not the other.
  final bool running;

  /// A Session that has never started a turn.
  final bool blank;

  /// Whether a live agent handle exists, so the next prompt will not pay a
  /// cold-resume cost.
  final bool agentAvailable;

  /// Working directory, when the Host reports one.
  final String? cwd;

  /// Parent Session, set for subagent children.
  final String? parentSessionId;

  /// `'subagent'` for a child, absent for an ordinary conversation.
  final String? origin;

  /// `'migration-required'` when the stored log predates the current format.
  ///
  /// Such a Session still lists, but opening it triggers a Host-side migration.
  final String? formatStatus;

  /// Whether this row is a subagent child rather than a conversation.
  bool get isSubagent => origin == 'subagent';

  static SessionSummary fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw DshProtocolError('session summary is not an object', cause: json);
    }
    return SessionSummary(
      sessionId: _requireString(json, 'sessionId'),
      updatedAt: _requireInt(json, 'updatedAt'),
      running: _requireBool(json, 'running'),
      blank: _requireBool(json, 'blank'),
      agentAvailable: _requireBool(json, 'agentAvailable'),
      cwd: json['cwd'] as String?,
      parentSessionId: json['parentSessionId'] as String?,
      origin: json['origin'] as String?,
      formatStatus: json['formatStatus'] as String?,
    );
  }
}

/// One raw durable event as it crosses the wire.
///
/// [data] is intentionally untyped: the event vocabulary is open, and a client
/// that rejected unknown `type` values would break whenever the Host adds one.
/// Callers switch on [type] and fall back to a generic card.
final class SessionWireEvent {
  const SessionWireEvent({
    required this.type,
    required this.seq,
    required this.time,
    required this.data,
    this.surfaceOp,
    this.sourceEventSeqs,
    this.ignorable,
  });

  /// Event name, e.g. `assistant/message`, `tool/call`, `turn/start`.
  final String type;

  /// Monotonic durable sequence, unique within the Session.
  final int seq;

  /// Milliseconds since epoch.
  final int time;

  /// Event payload; shape depends entirely on [type].
  final Map<String, Object?> data;

  /// Placement on the current surface: `'append'` or a replace range.
  ///
  /// A replace op means this event supersedes an earlier range, so a renderer
  /// must apply it rather than append blindly.
  final Object? surfaceOp;

  /// Earlier events this one supersedes, when the surface says so.
  final Object? sourceEventSeqs;

  /// True when the event is safe to skip on an older client.
  final bool? ignorable;

  static SessionWireEvent fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw DshProtocolError('session event is not an object', cause: json);
    }
    return SessionWireEvent(
      type: _requireString(json, 'type'),
      seq: _requireInt(json, 'seq'),
      time: _requireInt(json, 'time'),
      data: (json['data'] as Map<String, Object?>?) ?? const <String, Object?>{},
      surfaceOp: json['surfaceOp'],
      sourceEventSeqs: json['sourceEventSeqs'],
      ignorable: json['ignorable'] as bool?,
    );
  }
}

/// Process-local streaming state at one follow opening.
///
/// [revision] is incremented by the Host whenever the in-process attempt
/// changes — including an Agent restart, which resets it to 1. That is a normal
/// generation change, not data loss, so a client rebuilds its live buffer
/// instead of declaring an error.
final class AssistantStreamBaseline {
  const AssistantStreamBaseline({required this.revision, this.activeAttempt});

  final int revision;
  final AssistantStreamAttempt? activeAttempt;

  static AssistantStreamBaseline fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw DshProtocolError('assistant stream baseline is not an object', cause: json);
    }
    final attempt = json['activeAttempt'];
    return AssistantStreamBaseline(
      revision: _requireInt(json, 'revision'),
      activeAttempt: attempt == null ? null : AssistantStreamAttempt.fromJson(attempt),
    );
  }
}

/// One in-flight assistant attempt at snapshot time.
final class AssistantStreamAttempt {
  const AssistantStreamAttempt({
    required this.attemptId,
    required this.startedAfterSeq,
    required this.turn,
    required this.step,
    required this.nextIndex,
    required this.stream,
  });

  final String attemptId;

  /// Last durable seq observed when this attempt began.
  final int startedAfterSeq;

  final int turn;
  final int step;

  /// Dense index expected for the next live chunk.
  final int nextIndex;

  /// Chunks accumulated so far, as raw stream members.
  final List<Object?> stream;

  static AssistantStreamAttempt fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw DshProtocolError('assistant attempt is not an object', cause: json);
    }
    return AssistantStreamAttempt(
      attemptId: _requireString(json, 'attemptId'),
      startedAfterSeq: _requireInt(json, 'startedAfterSeq'),
      turn: _requireInt(json, 'turn'),
      step: _requireInt(json, 'step'),
      nextIndex: _requireInt(json, 'nextIndex'),
      stream: (json['stream'] as List<Object?>?) ?? const <Object?>[],
    );
  }
}

/// The opening frame of every `session/follow` generation.
final class SessionSnapshot {
  const SessionSnapshot({
    required this.header,
    required this.cursor,
    required this.records,
    required this.hasMore,
    required this.projectionsAsOfSeq,
    this.assistantStream,
  });

  /// Session identity and cwd.
  final SessionWireHeader header;

  /// Durable seq this snapshot covers. The anchor for gap detection.
  ///
  /// Compare it against the newest seq already held: a larger cursor means the
  /// Host moved on and there is a gap to fill; a smaller one means local state
  /// holds events the Host no longer has.
  final int cursor;

  final List<SessionWireEvent> records;

  /// Whether older history remains before this window.
  final bool hasMore;

  /// Event cut the projections were computed at.
  final int projectionsAsOfSeq;

  final AssistantStreamBaseline? assistantStream;

  static SessionSnapshot fromJson(Map<String, Object?> json) {
    final records = json['records'];
    if (records is! List<Object?>) {
      throw DshProtocolError('snapshot has no records array');
    }
    final projections = json['projections'];
    final asOf = projections is Map<String, Object?> ? projections['asOfSeq'] : null;
    final assistant = json['assistantStream'];
    return SessionSnapshot(
      header: SessionWireHeader.fromJson(json['header']),
      cursor: _requireInt(json, 'cursor'),
      records: records
          .map((entry) {
            // Records are `{type:'event', event:{...}}` envelopes.
            if (entry is! Map<String, Object?> || entry['type'] != 'event') {
              throw DshProtocolError('snapshot record is not an event envelope', cause: entry);
            }
            return SessionWireEvent.fromJson(entry['event']);
          })
          .toList(growable: false),
      hasMore: _requireBool(json, 'hasMore'),
      projectionsAsOfSeq: asOf is int ? asOf : 0,
      assistantStream:
          assistant == null ? null : AssistantStreamBaseline.fromJson(assistant),
    );
  }
}

/// Session metadata carried on the browser wire.
final class SessionWireHeader {
  const SessionWireHeader({
    required this.version,
    required this.id,
    required this.createdAt,
    required this.isSeeded,
    this.cwd,
    this.parentSession,
    this.origin,
    this.delegationDepth,
    this.agentPreset,
  });

  final int version;
  final String id;
  final int createdAt;

  /// Whether the log starts from a fork-inherited prefix.
  final bool isSeeded;

  final String? cwd;
  final String? parentSession;
  final String? origin;
  final int? delegationDepth;
  final String? agentPreset;

  static SessionWireHeader fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw DshProtocolError('session header is not an object', cause: json);
    }
    return SessionWireHeader(
      version: _requireInt(json, 'version'),
      id: _requireString(json, 'id'),
      createdAt: _requireInt(json, 'createdAt'),
      isSeeded: _requireBool(json, 'isSeeded'),
      cwd: json['cwd'] as String?,
      parentSession: json['parentSession'] as String?,
      origin: json['origin'] as String?,
      delegationDepth: json['delegationDepth'] as int?,
      agentPreset: json['agentPreset'] as String?,
    );
  }
}

/// One frame of the `session/follow` downlink.
///
/// Three shapes arrive interleaved: the opening snapshot, durable events, and
/// (when requested) process-local assistant stream frames.
sealed class SessionFollowFrame {
  const SessionFollowFrame();

  static SessionFollowFrame fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw DshProtocolError('follow frame is not an object', cause: json);
    }
    return switch (json['type']) {
      'snapshot' => SessionSnapshotFrame(SessionSnapshot.fromJson(json)),
      'event' => SessionEventFrame(SessionWireEvent.fromJson(json['event'])),
      'assistant-stream' => SessionAssistantStreamFrame.fromJson(json['frame']),
      final other => throw DshProtocolError('unknown follow frame type: $other'),
    };
  }
}

/// The opening snapshot for one follow generation.
final class SessionSnapshotFrame extends SessionFollowFrame {
  const SessionSnapshotFrame(this.snapshot);

  final SessionSnapshot snapshot;
}

/// One durable event appended to the log.
final class SessionEventFrame extends SessionFollowFrame {
  const SessionEventFrame(this.event);

  final SessionWireEvent event;
}

/// A process-local assistant streaming frame.
///
/// These carry token deltas. They are **not** durable: the same content later
/// arrives as an `assistant/message` or `assistant/attempt` event, which is
/// what a renderer should settle on.
final class SessionAssistantStreamFrame extends SessionFollowFrame {
  const SessionAssistantStreamFrame({
    required this.kind,
    required this.attemptId,
    required this.revision,
    this.index,
    this.chunk,
    this.outcome,
  });

  /// `start`, `chunk`, or `end`.
  final String kind;
  final String attemptId;

  /// Increments per attempt generation; resets on Agent restart.
  final int revision;

  /// Dense position of this chunk. A gap here means frames were lost, so the
  /// stream must be reopened rather than silently patched over.
  final int? index;

  /// The raw stream member for a `chunk` frame.
  final Object? chunk;

  /// Settlement of a committed or abandoned attempt.
  final Object? outcome;

  static SessionAssistantStreamFrame fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw DshProtocolError('assistant stream frame is not an object', cause: json);
    }
    return SessionAssistantStreamFrame(
      kind: _requireString(json, 'type'),
      attemptId: _requireString(json, 'attemptId'),
      revision: _requireInt(json, 'revision'),
      index: json['index'] as int?,
      chunk: json['chunk'],
      outcome: json['outcome'],
    );
  }
}

// ---------------------------------------------------------------------------
// Validation helpers.
//
// Every failure here is a contract break, so they all raise DshProtocolError
// with the offending field named. A business failure must never be reported as
// malformed data, and vice versa.
// ---------------------------------------------------------------------------

String _requireString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String) {
    throw DshProtocolError('field "$key" is missing or not a string', cause: json);
  }
  return value;
}

int _requireInt(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! int) {
    throw DshProtocolError('field "$key" is missing or not an integer', cause: json);
  }
  return value;
}

bool _requireBool(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! bool) {
    throw DshProtocolError('field "$key" is missing or not a bool', cause: json);
  }
  return value;
}

/// Decode a list response into summaries.
List<SessionSummary> decodeSessionList(Object? value) {
  if (value is! Map<String, Object?>) {
    throw DshProtocolError('session/list result is not an object', cause: value);
  }
  final items = value['items'];
  if (items is! List<Object?>) {
    throw DshProtocolError('session/list result has no items array');
  }
  return items.map(SessionSummary.fromJson).toList(growable: false);
}

/// Build the `session/follow` **request** object.
///
/// Endpoints whose descriptor parameter is named `request` take their whole
/// payload under one key: the wire `args` is `{'request': <this map>}`, not the
/// map's fields flattened. Passing the fields directly is rejected with
/// `gateway/arguments-invalid` naming both a missing `request` and the
/// unexpected siblings.
///
/// [assistantStream] must be true to receive token deltas at all; the Host
/// omits them otherwise.
Map<String, Object?> buildFollowRequest(
  SessionAddress address, {
  bool assistantStream = true,
  int? maxMessages,
  ({int minMessages, int minTurns})? turnWindow,
  bool activate = false,
}) =>
    <String, Object?>{
      'address': address.toJson(),
      if (assistantStream) 'assistantStream': true,
      if (activate) 'activate': true,
      if (maxMessages != null) 'maxMessages': maxMessages,
      if (turnWindow != null)
        'turnWindow': {
          'minMessages': turnWindow.minMessages,
          'minTurns': turnWindow.minTurns,
        },
    };

/// Decode a JSON object, rejecting non-object roots.
Map<String, Object?> asJsonObject(Object? value, {required String context}) {
  if (value is! Map<String, Object?>) {
    throw DshProtocolError('$context is not a JSON object', cause: value);
  }
  return value;
}

/// Re-exported so session helpers and transport share one decoder.
Map<String, Object?> decodeObject(String body, {required String context}) =>
    decodeJsonObject(body, context: context);
