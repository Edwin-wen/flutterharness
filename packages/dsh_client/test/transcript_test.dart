import 'dart:convert';

import 'package:dsh_client/dsh_client.dart';
import 'package:test/test.dart';

/// Event shapes are copied verbatim from a live Host session, so these tests
/// fail if the Host changes how it reports a turn.
SessionWireEvent event(int seq, String type, Map<String, Object?> data,
        {Object? surfaceOp}) =>
    SessionWireEvent(
      type: type,
      seq: seq,
      time: 1730000000000,
      data: data,
      surfaceOp: surfaceOp,
    );

void main() {
  group('a real turn', () {
    late Transcript transcript;

    setUp(() {
      transcript = Transcript()
        ..applyEvent(event(1, 'turn/start', {'turn': 1}))
        ..applyEvent(event(2, 'step/start', {'turn': 1, 'step': 1}))
        ..applyEvent(event(3, 'user/message', {
          'content': [
            {'type': 'text', 'text': 'list the files'},
          ],
        }))
        ..applyEvent(event(4, 'assistant/message', {
          'turn': 1,
          'step': 1,
          'message': {
            'role': 'assistant',
            'content': [
              {'type': 'text', 'text': 'I will look.'},
              {
                'type': 'tool-call',
                'id': 'call-1',
                'name': 'bash',
                'arguments': '{"command":"ls","description":"List files"}',
              },
            ],
          },
        }))
        ..applyEvent(event(5, 'tool/result', {
          'turn': 1,
          'step': 1,
          'message': {
            'role': 'tool',
            'toolCallId': 'call-1',
            'content': [
              {'type': 'text', 'text': 'a.txt\nb.txt\n'},
            ],
            'isError': false,
          },
          'meta': {'cwd': '/tmp'},
        }))
        ..applyEvent(event(6, 'step/end', {'turn': 1, 'step': 1}))
        ..applyEvent(event(7, 'turn/end', {
          'turn': 1,
          'reason': {'kind': 'stop'},
        }));
    });

    test('renders the user message and the assistant blocks in order', () {
      final entries = transcript.entries;
      expect(entries, hasLength(2));
      expect(entries[0], isA<UserEntry>());
      expect((entries[0] as UserEntry).text, 'list the files');

      final assistant = entries[1] as AssistantEntry;
      expect(assistant.blocks.first, isA<TextBlock>());
      expect((assistant.blocks.first as TextBlock).text, 'I will look.');
      expect(assistant.blocks[1], isA<ToolCallBlock>());
    });

    test('folds the tool result into its call instead of adding an entry', () {
      // Two entries, not three: the result attaches to the call block.
      final assistant = transcript.entries[1] as AssistantEntry;
      final call = assistant.blocks.whereType<ToolCallBlock>().single;
      expect(call.result, isNotNull);
      expect(call.result!.output, contains('a.txt'));
      expect(call.isError, isFalse);
      expect(call.result!.detail?['cwd'], '/tmp');
    });

    test('derives a human summary from the arguments', () {
      final call = (transcript.entries[1] as AssistantEntry)
          .blocks
          .whereType<ToolCallBlock>()
          .single;
      // `description` is what the model writes for humans; prefer it over the
      // raw command.
      expect(call.summary, 'List files');
    });

    test('ignores structural noise', () {
      // turn/start, step/*, and turn/end with kind stop produce no bubbles.
      expect(transcript.entries.whereType<NoticeEntry>(), isEmpty);
    });

    test('tracks the last durable seq', () {
      expect(transcript.lastSeq, 7);
    });
  });

  group('injected context versus real user input', () {
    test('a Host-injected reminder does not render as a user bubble', () {
      final transcript = Transcript()
        ..applyEvent(event(1, 'user/message', {
          'content': [
            {'type': 'text', 'text': 'Time sampled while preparing turn 1'},
          ],
          'source': {
            'kind': 'time-context',
            'form': 'snapshot',
            'sections': <Object?>[],
          },
        }));
      // Rendering this as a user bubble buries the real conversation under text
      // the user never typed.
      expect(transcript.entries.single, isA<ContextEntry>());
      expect((transcript.entries.single as ContextEntry).sourceKind, 'time-context');
    });

    test('a real prompt still renders as a user bubble', () {
      final transcript = Transcript()
        ..applyEvent(event(1, 'user/message', {
          'content': [
            {'type': 'text', 'text': 'fix the build'},
          ],
          'source': {'kind': 'user', 'rpcId': 'r1'},
        }));
      expect(transcript.entries.single, isA<UserEntry>());
    });

    test('a background-job notice is context, not chat', () {
      final transcript = Transcript()
        ..applyEvent(event(1, 'user/message', {
          'content': [
            {'type': 'text', 'text': 'background job finished'},
          ],
          'source': {'kind': 'tool-jobs', 'form': 'notice'},
        }));
      expect(transcript.entries.single, isA<ContextEntry>());
    });
  });

  group('duplicate and out-of-order events', () {
    test('a repeated seq is dropped', () {
      final transcript = Transcript()
        ..applyEvent(event(1, 'user/message', {
          'content': [
            {'type': 'text', 'text': 'hi'},
          ],
        }));
      transcript.applyEvent(event(1, 'user/message', {
        'content': [
          {'type': 'text', 'text': 'hi'},
        ],
      }));
      expect(transcript.entries, hasLength(1));
    });

    test('an older seq is dropped rather than reordered', () {
      final transcript = Transcript()
        ..applyEvent(event(5, 'user/message', {
          'content': [
            {'type': 'text', 'text': 'later'},
          ],
        }));
      final signal = transcript.applyEvent(event(3, 'user/message', {
        'content': [
          {'type': 'text', 'text': 'earlier'},
        ],
      }));
      expect(transcript.entries, hasLength(1));
      expect(signal, TranscriptSignal.none);
    });
  });

  group('signals', () {
    test('a skipped seq reports a gap', () {
      final transcript = Transcript()
        ..applyEvent(event(1, 'turn/start', {'turn': 1}));
      final signal = transcript.applyEvent(event(5, 'turn/start', {'turn': 2}));
      expect(signal, TranscriptSignal.gapDetected);
    });

    test('a replace surface op asks the caller to reload', () {
      final transcript = Transcript()
        ..applyEvent(event(1, 'turn/start', {'turn': 1}));
      final signal = transcript.applyEvent(event(2, 'assistant/message', {
        'turn': 1,
        'step': 1,
        'message': {
          'content': [
            {'type': 'text', 'text': 'rewritten'},
          ],
        },
      }, surfaceOp: {
        'op': 'replace',
        'startSeq': 1,
        'endSeq': 1,
      }));
      expect(signal, TranscriptSignal.needsReload);
    });
  });

  group('failures are visible', () {
    test('a non-stop turn reason becomes a notice', () {
      final transcript = Transcript()
        ..applyEvent(event(1, 'turn/end', {
          'turn': 1,
          'reason': {
            'kind': 'error',
            'failure': {'message': 'no API key for provider route "x"'},
          },
        }));
      final notice = transcript.entries.single as NoticeEntry;
      expect(notice.isError, isTrue);
      expect(notice.text, contains('no API key'));
    });

    test('a completed turn produces no notice', () {
      // Observed on a live Host: a successful turn reports `completed`, not
      // `stop`. Treating it as a failure painted a red banner on every answer.
      final transcript = Transcript()
        ..applyEvent(event(1, 'turn/end', {
          'turn': 1,
          'reason': {'kind': 'completed'},
        }));
      expect(transcript.entries, isEmpty);
    });

    test('a stop reason produces no notice', () {
      final transcript = Transcript()
        ..applyEvent(event(1, 'turn/end', {
          'turn': 1,
          'reason': {'kind': 'stop'},
        }));
      expect(transcript.entries, isEmpty);
    });

    test('an interrupted turn is neutral, not an error', () {
      final transcript = Transcript()
        ..applyEvent(event(1, 'turn/end', {
          'turn': 1,
          'reason': {'kind': 'interrupted'},
        }));
      final notice = transcript.entries.single as NoticeEntry;
      expect(notice.isInterrupted, isTrue);
      expect(notice.isError, isFalse);
    });

    test('a tool error is marked on the call', () {
      final transcript = Transcript()
        ..applyEvent(event(1, 'assistant/message', {
          'turn': 1,
          'step': 1,
          'message': {
            'content': [
              {'type': 'tool-call', 'id': 'c1', 'name': 'bash', 'arguments': '{}'},
            ],
          },
        }))
        ..applyEvent(event(2, 'tool/result', {
          'message': {
            'toolCallId': 'c1',
            'content': [
              {'type': 'text', 'text': 'permission denied'},
            ],
            'isError': true,
          },
        }));
      final call = (transcript.entries.single as AssistantEntry)
          .blocks
          .whereType<ToolCallBlock>()
          .single;
      expect(call.isError, isTrue);
      expect(call.result!.output, contains('permission denied'));
    });

    test('an orphan tool result still surfaces', () {
      final transcript = Transcript()
        ..applyEvent(event(9, 'tool/result', {
          'message': {
            'toolCallId': 'missing-call',
            'content': [
              {'type': 'text', 'text': 'output'},
            ],
          },
        }));
      // Dropping it would silently lose information the user may need.
      expect(transcript.entries.single, isA<NoticeEntry>());
    });
  });

  group('live streaming', () {
    SessionAssistantStreamFrame frame(
      String kind,
      int revision, {
      Map<String, Object?>? chunk,
      String attempt = 'a1',
    }) =>
        SessionAssistantStreamFrame(
          kind: kind,
          attemptId: attempt,
          revision: revision,
          chunk: chunk,
        );

    test('accumulates text deltas into a preview', () {
      final transcript = Transcript()
        ..applyLiveFrame(frame('start', 1))
        ..applyLiveFrame(frame('chunk', 1, chunk: {
          'type': 'block-start',
          'index': 0,
          'blockType': 'text',
        }))
        ..applyLiveFrame(frame('chunk', 1, chunk: {
          'type': 'text-delta',
          'index': 0,
          'text': 'Hel',
        }))
        ..applyLiveFrame(frame('chunk', 1, chunk: {
          'type': 'text-delta',
          'index': 0,
          'text': 'lo',
        }));
      expect(transcript.live!.text, 'Hello');
    });

    test('separates reasoning from visible text', () {
      final transcript = Transcript()
        ..applyLiveFrame(frame('start', 1))
        ..applyLiveFrame(frame('chunk', 1, chunk: {
          'type': 'block-start',
          'index': 0,
          'blockType': 'reasoning',
        }))
        ..applyLiveFrame(frame('chunk', 1, chunk: {
          'type': 'reasoning-delta',
          'index': 0,
          'text': 'thinking…',
        }))
        ..applyLiveFrame(frame('chunk', 1, chunk: {
          'type': 'block-start',
          'index': 1,
          'blockType': 'text',
        }))
        ..applyLiveFrame(frame('chunk', 1, chunk: {
          'type': 'text-delta',
          'index': 1,
          'text': 'answer',
        }));
      expect(transcript.live!.text, 'answer');
      expect(transcript.live!.reasoning, 'thinking…');
    });

    test('a revision change reports the preview is stale', () {
      final transcript = Transcript()..applyLiveFrame(frame('start', 1));
      final ok = transcript.applyLiveFrame(frame('start', 2));
      expect(ok, isTrue, reason: 'a fresh start at a new revision is usable');
      expect(transcript.live!.revision, 2);
    });

    test('a durable assistant message settles the preview', () {
      final transcript = Transcript()
        ..applyLiveFrame(frame('start', 1))
        ..applyLiveFrame(frame('chunk', 1, chunk: {
          'type': 'block-start',
          'index': 0,
          'blockType': 'text',
        }))
        ..applyLiveFrame(frame('chunk', 1, chunk: {
          'type': 'text-delta',
          'index': 0,
          'text': 'streamed',
        }));
      expect(transcript.live, isNotNull);
      transcript.applyEvent(event(1, 'assistant/message', {
        'turn': 1,
        'step': 1,
        'message': {
          'content': [
            {'type': 'text', 'text': 'streamed'},
          ],
        },
      }));
      // Otherwise the user sees the same text twice.
      expect(transcript.live, isNull);
    });

    test('seeds the preview from a reconnect baseline', () {
      final baseline = AssistantStreamBaseline(
        revision: 3,
        activeAttempt: AssistantStreamAttempt(
          attemptId: 'a1',
          startedAfterSeq: 10,
          turn: 1,
          step: 1,
          nextIndex: 2,
          stream: [
            {'type': 'block-start', 'index': 0, 'blockType': 'text'},
            {'type': 'text-delta', 'index': 0, 'text': 'partial'},
          ],
        ),
      );
      final transcript = Transcript()..seedLive(baseline);
      expect(transcript.live!.text, 'partial');
      expect(transcript.live!.revision, 3);
    });
  });

  group('unknown shapes', () {
    test('an unknown content block is kept, not dropped', () {
      final transcript = Transcript()
        ..applyEvent(event(1, 'assistant/message', {
          'turn': 1,
          'step': 1,
          'message': {
            'content': [
              {'type': 'future-block', 'payload': 1},
            ],
          },
        }));
      final assistant = transcript.entries.single as AssistantEntry;
      expect(assistant.blocks.single, isA<UnknownBlock>());
      expect((assistant.blocks.single as UnknownBlock).kind, 'future-block');
    });

    test('an unknown event type does not break the transcript', () {
      final transcript = Transcript()
        ..applyEvent(event(1, 'brand/new-event', {'anything': jsonEncode(1)}));
      expect(transcript.entries, isEmpty);
      expect(transcript.lastSeq, 1);
    });
  });
}
