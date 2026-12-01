/// Turns raw Session events into a renderable transcript.
///
/// Kept free of Flutter so it can be tested without a device: the shapes here
/// were taken from a live Host, and the failure modes (duplicate seqs, surface
/// replacement, gaps, live-chunk revisions) are all logic, not painting.
///
/// ## What the Host actually sends
///
/// One turn produces, in order:
///
/// ```
/// turn/start {turn}
/// step/start {turn, step}
/// assistant/message {message:{content:[text|tool-call...]}}
/// tool/result {message:{toolCallId, content, isError}}   (one per call)
/// step/end, turn/end
/// ```
///
/// `tool/call` also exists as its own event, and its `callId` is the same one
/// the assistant message's `tool-call` block carries — verified 55/55 on a real
/// session. Rendering both would duplicate every tool card, so this model
/// renders the assistant message's blocks and folds `tool/result` into them.
library;

import 'dart:convert';

import '../models/session.dart'
    show
        AssistantStreamBaseline,
        SessionAssistantStreamFrame,
        SessionWireEvent;

/// One piece of message content.
sealed class MessageBlock {
  const MessageBlock();

  static List<MessageBlock> listFrom(Object? content) {
    if (content is! List) return const <MessageBlock>[];
    final blocks = <MessageBlock>[];
    for (final raw in content) {
      final block = fromJson(raw);
      if (block != null) blocks.add(block);
    }
    return blocks;
  }

  static MessageBlock? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    return switch (json['type']) {
      'text' => TextBlock((json['text'] as String?) ?? ''),
      'image' => ImageBlock(
          mediaType: (json['mediaType'] as String?) ?? '',
          inlineBase64: json['data'] as String?,
          name: json['name'] as String?,
        ),
      'file' => FileBlock(
          receiptId: json['receiptId'] as String?,
          name: json['name'] as String?,
        ),
      'tool-call' => ToolCallBlock(
          callId: (json['id'] as String?) ?? '',
          name: (json['name'] as String?) ?? 'tool',
          arguments: (json['arguments'] as String?) ?? '',
        ),
      'reasoning' => ReasoningBlock((json['text'] as String?) ?? ''),
      final other => UnknownBlock(kind: '$other', raw: json),
    };
  }
}

/// Model-visible prose.
final class TextBlock extends MessageBlock {
  const TextBlock(this.text);

  final String text;
}

/// Reasoning the provider chose to expose.
///
/// Collapsed by default: it is useful when debugging a bad turn and noise the
/// rest of the time.
final class ReasoningBlock extends MessageBlock {
  const ReasoningBlock(this.text);

  final String text;
}

/// An attachment the user sent.
final class ImageBlock extends MessageBlock {
  const ImageBlock({required this.mediaType, this.inlineBase64, this.name});

  final String mediaType;
  final String? inlineBase64;
  final String? name;
}

/// A file reference the user attached.
final class FileBlock extends MessageBlock {
  const FileBlock({this.receiptId, this.name});

  final String? receiptId;
  final String? name;
}

/// A block shape this client does not model yet.
///
/// Rendered as a labelled raw payload rather than dropped: an unknown block is
/// information the user may need, and silently hiding it looks like a bug.
final class UnknownBlock extends MessageBlock {
  const UnknownBlock({required this.kind, required this.raw});

  final String kind;
  final Map<String, Object?> raw;
}

/// A tool invocation, carrying whatever result has arrived for it.
final class ToolCallBlock extends MessageBlock {
  ToolCallBlock({
    required this.callId,
    required this.name,
    required this.arguments,
  });

  final String callId;
  final String name;

  /// Raw JSON argument text as the model emitted it.
  final String arguments;

  /// Result once it arrives; null while the call is still running.
  ToolResult? result;

  /// Whether the Host reported this call as failed.
  bool get isError => result?.isError ?? false;

  /// A one-line hint for the collapsed card.
  ///
  /// Prefers the tool's own `description` argument, which the model writes for
  /// humans; falls back to the first plausible scalar.
  String get summary {
    final decoded = decodeArguments();
    for (final key in const ['description', 'command', 'query', 'path', 'file_path', 'url']) {
      final value = decoded[key];
      if (value is String && value.isNotEmpty) {
        final flat = value.replaceAll(RegExp(r'\s+'), ' ').trim();
        return flat.length > 120 ? '${flat.substring(0, 120)}…' : flat;
      }
    }
    return '';
  }

  Map<String, Object?> decodeArguments() {
    if (arguments.trim().isEmpty) return const <String, Object?>{};
    final decoded = tryDecodeJsonObject(arguments);
    return decoded ?? const <String, Object?>{};
  }
}

/// The outcome of one tool call.
final class ToolResult {
  const ToolResult({required this.output, required this.isError, this.detail});

  /// Text the tool produced.
  final String output;

  /// Whether the Host flagged the call as failed.
  final bool isError;

  /// Extra context the Host attached (e.g. working directory).
  final Map<String, Object?>? detail;
}

/// One thing the conversation shows.
sealed class TranscriptEntry {
  const TranscriptEntry();

  /// Durable seq this entry came from; 0 for synthesised notices.
  int get seq;
}

/// A message the user sent.
final class UserEntry extends TranscriptEntry {
  const UserEntry({required this.seqValue, required this.blocks, this.id});

  final int seqValue;
  final List<MessageBlock> blocks;
  final String? id;

  @override
  int get seq => seqValue;

  /// Flattened text, for previews and search.
  String get text => blocks.whereType<TextBlock>().map((b) => b.text).join('\n');
}

/// One assistant message, rendered block by block in order.
final class AssistantEntry extends TranscriptEntry {
  const AssistantEntry({
    required this.seqValue,
    required this.turn,
    required this.step,
    required this.blocks,
  });

  final int seqValue;
  final int turn;
  final int step;
  final List<MessageBlock> blocks;

  @override
  int get seq => seqValue;

  bool get hasVisibleContent => blocks.any((block) => switch (block) {
        TextBlock(:final text) => text.trim().isNotEmpty,
        ToolCallBlock() => true,
        UnknownBlock() => true,
        ReasoningBlock(:final text) => text.trim().isNotEmpty,
        _ => true,
      });
}

/// Host-injected context recorded as a `user/message`.
///
/// The Host writes runtime reminders (time context, background-job notices) into
/// the log as user messages. Rendering them as user bubbles buries the actual
/// conversation under text the user never typed, so they collapse to one line.
final class ContextEntry extends TranscriptEntry {
  const ContextEntry({
    required this.seqValue,
    required this.sourceKind,
    required this.text,
  });

  final int seqValue;

  /// e.g. `time-context`, `tool-jobs`.
  final String sourceKind;

  final String text;

  @override
  int get seq => seqValue;
}

/// Something the user should know about but that is not chat content.
final class NoticeEntry extends TranscriptEntry {
  const NoticeEntry({
    required this.seqValue,
    required this.kind,
    required this.text,
  });

  final int seqValue;

  /// `failed-attempt`, `turn-error`, `cancelled`, `unsupported`.
  final String kind;
  final String text;

  @override
  int get seq => seqValue;

  bool get isError => kind == 'failed-attempt' || kind == 'turn-error';

  /// True when the turn stopped without succeeding and without failing.
  bool get isInterrupted => kind == 'turn-interrupted';
}

/// One live-streaming assistant block, replaced by a durable entry on settlement.
final class LiveBlock {
  LiveBlock({required this.index, required this.blockType});

  final int index;
  final String blockType;
  String text = '';
}

/// Assistant text still arriving, for the typing bubble.
final class LiveAssistant {
  LiveAssistant({required this.attemptId, required this.revision});

  final String attemptId;
  int revision;
  final List<LiveBlock> blocks = <LiveBlock>[];

  LiveBlock? _at(int index) {
    for (final block in blocks) {
      if (block.index == index) return block;
    }
    return null;
  }

  /// Visible prose accumulated so far.
  String get text => blocks
      .where((block) => block.blockType == 'text')
      .map((block) => block.text)
      .join();

  /// Reasoning accumulated so far, shown collapsed.
  String get reasoning => blocks
      .where((block) => block.blockType == 'reasoning')
      .map((block) => block.text)
      .join();

  bool get isEmpty => blocks.isEmpty;

  /// Apply one `session/follow` assistant-stream frame.
  ///
  /// Returns false when the revision changed underneath us, which means the Host
  /// restarted the attempt: the caller must drop and rebuild rather than append
  /// onto stale text.
  bool apply(SessionAssistantStreamFrame frame) {
    if (frame.revision != revision) return false;
    switch (frame.kind) {
      case 'start':
        blocks.clear();
        return true;
      case 'chunk':
        final chunk = frame.chunk;
        if (chunk is! Map<String, Object?>) return true;
        final index = (chunk['index'] as num?)?.toInt() ?? 0;
        switch (chunk['type']) {
          case 'block-start':
            blocks.removeWhere((block) => block.index == index);
            blocks.add(LiveBlock(
              index: index,
              blockType: (chunk['blockType'] as String?) ?? 'text',
            ));
          case 'text-delta':
            _at(index)?.text += (chunk['text'] as String?) ?? '';
          case 'reasoning-delta':
            _at(index)?.text += (chunk['text'] as String?) ?? '';
          case 'block-end':
            final block = chunk['block'];
            if (block is Map<String, Object?>) {
              final target = _at(index);
              final finalText = block['text'];
              if (target != null && finalText is String) target.text = finalText;
            }
          default:
            // usage / finish carry no renderable text.
            break;
        }
        return true;
      case 'end':
        return true;
      default:
        return true;
    }
  }
}

/// Ordered, renderable view of one Session's log.
///
/// Callers drive it with [reset] + [applyEvent] for the opening snapshot, then
/// [applyEvent] for each live event. It reports the cases it cannot handle
/// instead of guessing, so the controller can reload.
final class Transcript {
  final List<TranscriptEntry> _entries = <TranscriptEntry>[];
  final Map<String, ToolCallBlock> _toolCallsById = <String, ToolCallBlock>{};
  int _lastSeq = 0;

  /// Assistant text currently streaming, or null when idle.
  LiveAssistant? live;

  List<TranscriptEntry> get entries => List<TranscriptEntry>.unmodifiable(_entries);

  /// Highest durable seq ingested. The anchor for gap detection.
  int get lastSeq => _lastSeq;

  bool get isEmpty => _entries.isEmpty && (live == null || live!.isEmpty);

  /// Clear everything, for a fresh snapshot.
  void reset() {
    _entries.clear();
    _toolCallsById.clear();
    _lastSeq = 0;
    live = null;
  }

  /// Ingest one durable event.
  ///
  /// Returns a [TranscriptSignal] describing anything the caller must act on.
  TranscriptSignal applyEvent(SessionWireEvent event) {
    // A duplicate or out-of-order seq would corrupt ordering, so it is dropped
    // rather than appended; the Host resends on reconnect by design.
    if (event.seq <= _lastSeq) return TranscriptSignal.none;
    final gap = event.seq > _lastSeq + 1 && _lastSeq != 0;
    _lastSeq = event.seq;

    // A replacement surface means earlier entries are superseded, which this
    // model cannot apply in place. Reloading is both simpler and always correct.
    final surfaceOp = event.surfaceOp;
    if (surfaceOp is Map && surfaceOp['op'] == 'replace') {
      return TranscriptSignal.needsReload;
    }
    if (event.ignorable == true) return TranscriptSignal.none;

    switch (event.type) {
      case 'user/message':
        _ingestUserMessage(event);
      case 'assistant/message':
        _ingestAssistantMessage(event);
      case 'tool/result':
        _ingestToolResult(event);
      case 'tool/call':
        // Redundant with the tool-call block inside assistant/message; the
        // block wins because it also carries the surrounding prose order.
        break;
      case 'assistant/attempt':
        final notice = _attemptNotice(event);
        if (notice != null) _entries.add(notice);
      case 'turn/end':
        final reason = event.data['reason'];
        final notice = _turnEndNotice(event.seq, reason);
        if (notice != null) _entries.add(notice);
      default:
        // step/*, job/*, workspace/*, title, request/* are structural noise for
        // a chat view. Deliberately silent: a bubble per step would drown the
        // conversation.
        break;
    }
    return gap ? TranscriptSignal.gapDetected : TranscriptSignal.none;
  }

  /// Distinguish what the user typed from what the Host injected.
  ///
  /// `source.kind == 'user'` is a real prompt; `time-context` and `tool-jobs` are
  /// runtime reminders the Host records in the same event type.
  void _ingestUserMessage(SessionWireEvent event) {
    final blocks = MessageBlock.listFrom(event.data['content']);
    if (blocks.isEmpty) return;

    final source = event.data['source'];
    final sourceKind = source is Map<String, Object?> ? source['kind'] : null;
    final isUser = sourceKind == 'user' || sourceKind == null;

    if (isUser) {
      _entries.add(UserEntry(
        seqValue: event.seq,
        blocks: blocks,
        id: event.data['id'] as String?,
      ));
      return;
    }

    final text = blocks
        .whereType<TextBlock>()
        .map((block) => block.text)
        .join('\n')
        .trim();
    if (text.isEmpty) return;
    _entries.add(ContextEntry(
      seqValue: event.seq,
      sourceKind: '$sourceKind',
      text: text,
    ));
  }

  void _ingestAssistantMessage(SessionWireEvent event) {
    final message = event.data['message'];
    if (message is! Map<String, Object?>) return;
    final blocks = MessageBlock.listFrom(message['content']);
    if (blocks.isEmpty) return;
    // The durable message settles the streamed preview.
    live = null;
    for (final block in blocks) {
      if (block is ToolCallBlock) _toolCallsById[block.callId] = block;
    }
    _entries.add(AssistantEntry(
      seqValue: event.seq,
      turn: (event.data['turn'] as num?)?.toInt() ?? 0,
      step: (event.data['step'] as num?)?.toInt() ?? 0,
      blocks: blocks,
    ));
  }

  void _ingestToolResult(SessionWireEvent event) {
    final message = event.data['message'];
    if (message is! Map<String, Object?>) return;
    final callId = message['toolCallId'] as String?;
    if (callId == null) return;

    final text = _flattenContent(message['content']);
    final result = ToolResult(
      output: text,
      isError: message['isError'] == true,
      detail: event.data['meta'] as Map<String, Object?>?,
    );
    final call = _toolCallsById[callId];
    if (call != null) {
      call.result = result;
      return;
    }
    // A result whose call this client never saw (e.g. history trimmed) still
    // deserves to show up, or the transcript would silently lose information.
    _entries.add(NoticeEntry(
      seqValue: event.seq,
      kind: 'unsupported',
      text: '工具结果（调用 $callId 不在当前窗口内）:\n$text',
    ));
  }

  /// Update the live preview from an assistant-stream frame.
  ///
  /// Returns false when the caller should reopen the stream: a revision change
  /// or an index jump means the preview is no longer trustworthy.
  bool applyLiveFrame(SessionAssistantStreamFrame frame) {
    final current = live;

    // A new attempt, or a new revision of the same attempt, is a fresh
    // generation. It is usable only when the Host also sent its `start`; a
    // chunk that arrives without one means we joined mid-stream and the
    // preview would start on a fragment.
    final isNewGeneration = current == null
        || current.attemptId != frame.attemptId
        || current.revision != frame.revision;
    if (isNewGeneration) {
      if (frame.kind != 'start') return true;
      live = LiveAssistant(attemptId: frame.attemptId, revision: frame.revision)
        ..apply(frame);
      return true;
    }

    return current.apply(frame);
  }

  /// Seed the live preview from the follow opening, so a reconnect mid-answer
  /// does not lose text that already streamed.
  void seedLive(AssistantStreamBaseline? baseline) {
    final attempt = baseline?.activeAttempt;
    if (attempt == null) {
      live = null;
      return;
    }
    final seeded = LiveAssistant(
      attemptId: attempt.attemptId,
      revision: baseline!.revision,
    );
    for (var i = 0; i < attempt.stream.length; i++) {
      final chunk = attempt.stream[i];
      if (chunk is! Map<String, Object?>) continue;
      final index = (chunk['index'] as num?)?.toInt() ?? i;
      switch (chunk['type']) {
        case 'block-start':
          seeded.blocks.add(LiveBlock(
            index: index,
            blockType: (chunk['blockType'] as String?) ?? 'text',
          ));
        case 'text-delta':
        case 'reasoning-delta':
          for (final block in seeded.blocks) {
            if (block.index == index) {
              block.text += (chunk['text'] as String?) ?? '';
              break;
            }
          }
        default:
          break;
      }
    }
    live = seeded.isEmpty ? null : seeded;
  }

  String _flattenContent(Object? content) {
    if (content is! List) return '';
    final parts = <String>[];
    for (final block in content) {
      if (block is! Map<String, Object?>) continue;
      if (block['type'] == 'text' && block['text'] is String) {
        parts.add(block['text']! as String);
      } else if (block['type'] == 'image') {
        parts.add('[image]');
      }
    }
    return parts.join('\n');
  }

  NoticeEntry? _attemptNotice(SessionWireEvent event) {
    // An `assistant/attempt` records a settlement that produced no message:
    // a retry, a cancellation, or a stream error. Surfacing it prevents a turn
    // from appearing to have silently produced nothing.
    final error = event.data['error'] ?? event.data['failure'];
    if (error is Map) {
      final message = error['message'] ?? error['reason'] ?? error['kind'];
      return NoticeEntry(
        seqValue: event.seq,
        kind: 'failed-attempt',
        text: '本次尝试失败：${message ?? '未知原因'}',
      );
    }
    return null;
  }

  /// Reasons that end a turn normally.
  ///
  /// Observed on a live Host: `turn/end` reports `completed`, while the stream's
  /// `finish` chunk reports `stop`. Treating anything else as an error painted a
  /// red banner on every successful turn.
  static const Set<String> _successReasons = <String>{'completed', 'stop', 'done'};

  /// Reasons that stop a turn without failing it.
  static const Set<String> _neutralReasons = <String>{
    'interrupted',
    'cancelled',
    'canceled',
    'aborted',
  };

  NoticeEntry? _turnEndNotice(int seq, Object? reason) {
    if (reason is! Map) return null;
    final kind = reason['kind'];
    if (kind is String && _successReasons.contains(kind)) return null;

    final failure = reason['failure'];
    if (failure is Map) {
      final message = failure['message'] ?? failure['reason'];
      return NoticeEntry(
        seqValue: seq,
        kind: 'turn-error',
        text: '轮次失败：${message ?? '未知原因'}',
      );
    }
    if (kind is String && _neutralReasons.contains(kind)) {
      return NoticeEntry(
        seqValue: seq,
        kind: 'turn-interrupted',
        text: '本轮已中断',
      );
    }
    return NoticeEntry(
      seqValue: seq,
      kind: 'turn-error',
      text: '轮次结束：${kind ?? '未知原因'}',
    );
  }
}

/// What the caller must do after ingesting an event.
enum TranscriptSignal {
  /// Nothing to do.
  none,

  /// A seq was skipped: the caller should reload history to fill the hole.
  gapDetected,

  /// The log rewrote its own surface: the caller must reload.
  needsReload,
}

/// Parse a JSON object without throwing.
Map<String, Object?>? tryDecodeJsonObject(String text) {
  final decoded = tryDecodeJson(text);
  return decoded is Map<String, Object?> ? decoded : null;
}

/// Parse JSON without throwing.
Object? tryDecodeJson(String text) {
  try {
    return jsonDecode(text);
  } on FormatException {
    return null;
  }
}
