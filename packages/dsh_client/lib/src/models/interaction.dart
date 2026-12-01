/// Human-in-the-loop interactions: approvals and structured questions.
///
/// Source of truth: `@deepseek-ai/dsh-user-approval/src/types.ts`,
/// `@deepseek-ai/dsh-user-questions/src/types.ts`, and
/// `@deepseek-ai/dsh-api-gateway/src/client/remote-events.ts`.
///
/// ## Why this is not optional
///
/// Both arrive as Host *waterfalls*. A Host listener asks for a decision and
/// waits; if no client answers, the tool call that triggered it does not
/// proceed. On mobile this makes the approval surface part of the critical
/// path, not a convenience.
///
/// ## The reply channel
///
/// Requests arrive on the `$events` stream; answers post to `$events/result`
/// over plain HTTP. Both require `interactions=answer`, so a peer paired as
/// `none` cannot answer at all — it never even sees the requests.
library;

import '../errors.dart';

/// The first frame of every `$events` generation.
///
/// Receiving it proves the Host-side event source is ready. Nothing else can be
/// trusted before it arrives.
final class RemoteEventReady {
  const RemoteEventReady({required this.clientId, required this.home});

  /// Identity binding later `$events/result` posts to this generation.
  final String clientId;

  /// Host account home, used only to abbreviate displayed paths.
  final String home;

  static RemoteEventReady fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw DshProtocolError('ready frame is not an object', cause: json);
    }
    final clientId = json['clientId'];
    if (clientId is! String || clientId.isEmpty) {
      throw DshProtocolError('ready frame has no clientId');
    }
    final host = json['host'];
    final home = host is Map<String, Object?> ? host['home'] : null;
    return RemoteEventReady(
      clientId: clientId,
      home: home is String ? home : '',
    );
  }
}

/// One item on the `$events` downlink.
sealed class RemoteEventFrame {
  const RemoteEventFrame();

  /// Decode one item.
  ///
  /// The first item is always [RemoteEventReady]; everything after is a
  /// notification or a request that needs an answer.
  static RemoteEventFrame decode(Object? json) {
    if (json is! Map<String, Object?>) {
      throw DshProtocolError('event frame is not an object', cause: json);
    }
    return switch (json['type']) {
      'ready' => RemoteEventReadyFrame(RemoteEventReady.fromJson(json)),
      'emit' => RemoteEventEmit(
          event: _str(json, 'event'),
          args: (json['args'] as List<Object?>?) ?? const <Object?>[],
        ),
      'waterfall' => RemoteEventInvocation(
          event: _str(json, 'event'),
          eventId: _str(json, 'eventId'),
          agentId: _str(json, 'agentId'),
          request: (json['request'] as Map<String, Object?>?) ?? const <String, Object?>{},
        ),
      'cancel' => RemoteEventCancelled(_str(json, 'eventId')),
      final other => throw DshProtocolError('unknown event frame type: $other'),
    };
  }
}

/// The Host-side event source is ready; later posts must cite [ready.clientId].
final class RemoteEventReadyFrame extends RemoteEventFrame {
  const RemoteEventReadyFrame(this.ready);

  final RemoteEventReady ready;
}

/// A one-way notification. Nothing to answer.
final class RemoteEventEmit extends RemoteEventFrame {
  const RemoteEventEmit({required this.event, required this.args});

  final String event;
  final List<Object?> args;
}

/// A request the Host is waiting on.
///
/// The corresponding `eventId` must be answered exactly once, unless the Host
/// cancels it first with [RemoteEventCancelled].
final class RemoteEventInvocation extends RemoteEventFrame {
  const RemoteEventInvocation({
    required this.event,
    required this.eventId,
    required this.agentId,
    required this.request,
  });

  /// `approval/request` or `user-questions/request`.
  final String event;

  final String eventId;

  /// The Agent the request belongs to. The `agent` object itself never crosses
  /// the wire; only this identity does.
  final String agentId;

  /// Event-shaped payload, with `agent` and `signal` projected away.
  final Map<String, Object?> request;

  /// Whether this is a tool-permission decision.
  bool get isApproval => event == 'approval/request';

  /// Whether this is a structured question.
  bool get isQuestion => event == 'user-questions/request';
}

/// The Host withdrew a pending request.
///
/// The client must dismiss any UI bound to [eventId]. Answering afterwards
/// fails, because the Host has already settled the waterfall.
final class RemoteEventCancelled extends RemoteEventFrame {
  const RemoteEventCancelled(this.eventId);

  final String eventId;
}

/// Closed approval outcomes.
///
/// `unavailable` is the Host's fail-closed answer when no client claimed the
/// request, so a client never needs to send it.
enum ApprovalOutcome {
  allowedOnce('allowed-once'),
  rejected('rejected'),
  cancelled('cancelled');

  const ApprovalOutcome(this.wire);

  final String wire;
}

/// The answer to one waterfall request.
sealed class RemoteEventReply {
  const RemoteEventReply();

  Map<String, Object?> toJson();

  /// Decline to handle, delegating to the next Host listener.
  ///
  /// Use this only when this client genuinely has no opinion; it is not a
  /// "reject" — the Host may then ask another peer.
  static const RemoteEventReply next = _NextReply();

  /// Claim the request with a value.
  const factory RemoteEventReply.result(Object? value) = _ResultReply;

  /// Claim the request with a failure.
  factory RemoteEventReply.rejected(Object error) => _RejectedReply(error);
}

final class _NextReply extends RemoteEventReply {
  const _NextReply();

  @override
  Map<String, Object?> toJson() => {'kind': 'next'};
}

final class _ResultReply extends RemoteEventReply {
  const _ResultReply(this.value);

  final Object? value;

  @override
  Map<String, Object?> toJson() => {'kind': 'result', if (value != null) 'value': value};
}

final class _RejectedReply extends RemoteEventReply {
  _RejectedReply(Object error) : name = error.runtimeType.toString(), message = '$error';

  final String name;
  final String message;

  @override
  Map<String, Object?> toJson() => {
        'kind': 'rejected',
        'error': {'name': name, 'message': message},
      };
}

/// Build the `$events/result` argument object.
Map<String, Object?> buildEventResultArgs({
  required String clientId,
  required String eventId,
  required RemoteEventReply reply,
}) =>
    <String, Object?>{
      'clientId': clientId,
      'eventId': eventId,
      'outcome': reply.toJson(),
    };

/// A tool-permission request, decoded from `approval/request`.
final class ApprovalRequest {
  const ApprovalRequest({
    required this.toolName,
    required this.reason,
    this.callId,
    this.displayReason,
  });

  /// The tool that wants to run.
  final String toolName;

  /// Human-readable justification. May be empty.
  final String reason;

  /// Exact tool call, when the asker had one.
  final String? callId;

  /// Localised reason keyed by language tag, for presentation only.
  final Map<String, String>? displayReason;

  static ApprovalRequest fromEvent(RemoteEventInvocation invocation) {
    if (!invocation.isApproval) {
      throw DshProtocolError('${invocation.event} is not an approval request');
    }
    final request = invocation.request;
    return ApprovalRequest(
      toolName: _str(request, 'toolName'),
      reason: (request['reason'] as String?) ?? '',
      callId: request['callId'] as String?,
      displayReason: _localised(request['displayReason']),
    );
  }

  /// The best available reason for the current locale.
  String reasonFor(String languageCode) =>
      displayReason?[languageCode] ?? displayReason?['en'] ?? reason;
}

/// One selectable answer.
final class QuestionOption {
  const QuestionOption({required this.label, this.description});

  final String label;
  final String? description;
}

/// A presentation hint declared by the caller.
///
/// This changes how a capable UI draws the question, never how the answer is
/// encoded. An unknown kind must fall back to the generic option list, or a
/// Host that adds an intent would break older clients.
final class QuestionIntent {
  const QuestionIntent({required this.kind, this.approve, this.reject, this.always});

  /// `plan-review` or `approval` today.
  final String kind;

  /// Option label that approves.
  final String? approve;

  /// Option label that rejects.
  final String? reject;

  /// Option label granting a persistent pass, when offered.
  final String? always;

  static QuestionIntent? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final kind = json['kind'];
    if (kind is! String) return null;
    return QuestionIntent(
      kind: kind,
      approve: json['approve'] as String?,
      reject: json['reject'] as String?,
      always: json['always'] as String?,
    );
  }
}

/// One question inside a `user-questions/request`.
final class QuestionItem {
  const QuestionItem({
    required this.id,
    required this.question,
    this.detail,
    this.header,
    this.options = const <QuestionOption>[],
    this.multiSelect = false,
    this.intent,
  });

  /// Echoed back in the answer.
  final String id;
  final String question;
  final String? detail;
  final String? header;
  final List<QuestionOption> options;

  /// Whether more than one option may be chosen. Defaults to single-select.
  final bool multiSelect;
  final QuestionIntent? intent;

  static QuestionItem fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw DshProtocolError('question item is not an object', cause: json);
    }
    final rawOptions = json['options'];
    return QuestionItem(
      id: _str(json, 'id'),
      question: _str(json, 'question'),
      detail: json['detail'] as String?,
      header: json['header'] as String?,
      options: rawOptions is List<Object?>
          ? rawOptions
              .whereType<Map<String, Object?>>()
              .map((option) => QuestionOption(
                    label: _str(option, 'label'),
                    description: option['description'] as String?,
                  ))
              .toList(growable: false)
          : const <QuestionOption>[],
      multiSelect: json['multiSelect'] == true,
      intent: QuestionIntent.fromJson(json['intent']),
    );
  }
}

/// A structured question request, decoded from `user-questions/request`.
final class UserQuestion {
  const UserQuestion({required this.questions, this.callId, this.timed = false});

  final List<QuestionItem> questions;

  /// Tool call the card is keyed by.
  final String? callId;

  /// True for a foreground wait that requires a client claim.
  ///
  /// A timed question that expires can still be answered later, and the answer
  /// arrives as a new turn. A UI should therefore keep the card usable rather
  /// than discarding it.
  final bool timed;

  static UserQuestion fromEvent(RemoteEventInvocation invocation) {
    if (!invocation.isQuestion) {
      throw DshProtocolError('${invocation.event} is not a question request');
    }
    final request = invocation.request;
    final rawQuestions = request['questions'];
    if (rawQuestions is! List<Object?>) {
      throw DshProtocolError('question request has no questions array');
    }
    final wait = request['wait'];
    return UserQuestion(
      questions: rawQuestions.map(QuestionItem.fromJson).toList(growable: false),
      callId: wait is Map<String, Object?> ? wait['callId'] as String? : null,
      timed: wait is Map<String, Object?> && wait['timed'] == true,
    );
  }
}

/// The answer to one question.
final class QuestionAnswer {
  const QuestionAnswer({required this.id, this.selected = const <String>[], this.custom});

  /// Must match the question id.
  final String id;

  /// Chosen option labels.
  final List<String> selected;

  /// Free-text "other" answer.
  final String? custom;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        if (selected.isNotEmpty) 'selected': selected,
        if (custom != null && custom!.isNotEmpty) 'custom': custom,
      };
}

/// Wrap answers in the payload the Host expects.
Map<String, Object?> buildQuestionReply(List<QuestionAnswer> answers) =>
    <String, Object?>{'answers': answers.map((answer) => answer.toJson()).toList()};

String _str(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw DshProtocolError('field "$key" is missing or empty', cause: json);
  }
  return value;
}

Map<String, String>? _localised(Object? json) {
  if (json is! Map<String, Object?>) return null;
  final result = <String, String>{};
  for (final entry in json.entries) {
    final value = entry.value;
    if (value is String) result[entry.key] = value;
  }
  return result.isEmpty ? null : result;
}
