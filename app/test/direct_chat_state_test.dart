import 'dart:async';
import 'dart:io';

import 'package:direct_llm/direct_llm.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harness_mobile/src/platform/local_file_store.dart';
import 'package:harness_mobile/src/state/direct_chat_state.dart';
import 'package:harness_mobile/src/state/direct_conversations.dart';

/// A transport that emits a fixed script.
final class ScriptedSource implements ChatSource {
  ScriptedSource(this.events, {this.error});

  final List<ChatEvent> events;
  final Object? error;
  final List<List<ChatMessage>> requests = <List<ChatMessage>>[];

  @override
  Stream<ChatEvent> streamChat(List<ChatMessage> history) async* {
    requests.add(List<ChatMessage>.of(history));
    for (final event in events) {
      yield event;
    }
    final failure = error;
    if (failure != null) throw failure;
  }

  @override
  void close() {}
}

const _config = DirectConfig(
  baseUrl: 'http://127.0.0.1:1',
  apiKey: 'sk-test',
  model: 'deepseek-flash',
);

void main() {
  late Directory dir;
  late DirectConversationsRepository repo;
  late DirectConversation conversation;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('dsh_state_');
    repo = DirectConversationsRepository(store: LocalFileStore(directory: dir));
    final now = DateTime.now();
    conversation = DirectConversation(
      id: 'c1',
      createdAt: now,
      updatedAt: now,
      model: 'deepseek-flash',
    );
  });

  tearDown(() => dir.deleteSync(recursive: true));

  DirectChatState make(ChatSource source) => DirectChatState(
        conversation: conversation,
        conversations: repo,
        config: _config,
        client: source,
      );

  test('a settled turn is written to the store', () async {
    final state = make(ScriptedSource(const [
      TextDelta('durable'),
      ChatFinished(finishReason: 'stop'),
    ]));

    await state.send('q');

    // A direct mode has no server-side session, so this file *is* the history.
    final stored = await repo.load('c1');
    expect(stored, isNotNull);
    expect(stored!.messages, hasLength(2));
    expect(stored.messages.first.text, 'q');
    expect(stored.messages.last.text, 'durable');
    state.dispose();
  });

  test('a partial answer is stored even when the stream fails', () async {
    final state = make(ScriptedSource(
      const [TextDelta('partial')],
      error: const DirectTransportError('connection reset'),
    ));

    await state.send('q');

    final stored = await repo.load('c1');
    expect(stored!.messages.last.text, 'partial');
    expect(state.error, contains('connection reset'));
    state.dispose();
  });

  test('an error leaves the state ready for another turn', () async {
    final state = make(ScriptedSource(const [], error: const DirectAuthError('nope')));

    await state.send('q');

    expect(state.sending, isFalse);
    expect(state.error, contains('API key'));
    state.dispose();
  });

  test('reasoning is stored separately from the answer', () async {
    final state = make(ScriptedSource(const [
      ReasoningDelta('chain'),
      TextDelta('answer'),
      ChatFinished(finishReason: 'stop'),
    ]));

    await state.send('q');

    final stored = await repo.load('c1');
    expect(stored!.messages.last.text, 'answer');
    expect(stored.messages.last.reasoning, 'chain');
    state.dispose();
  });

  test('the next request does not replay reasoning', () async {
    final source = ScriptedSource(const [
      ReasoningDelta('secret'),
      TextDelta('visible'),
      ChatFinished(finishReason: 'stop'),
    ]);
    final state = make(source);

    await state.send('one');
    await state.send('two');

    final wire = source.requests.last
        .map((message) => '${message.role.wire}:${message.text}')
        .join('|');
    // Echoing reasoning back is not part of the protocol and doubles the prompt.
    expect(wire, isNot(contains('secret')));
    expect(wire, contains('assistant:visible'));
    expect(wire, contains('user:two'));
    state.dispose();
  });

  test('stopping keeps what already arrived', () async {
    final controller = StreamController<ChatEvent>();
    final state = make(_LiveSource(controller.stream));

    final sending = state.send('q');
    controller.add(const TextDelta('half'));
    await Future<void>.delayed(Duration.zero);
    await state.stop();
    controller.close();
    await sending;

    final stored = await repo.load('c1');
    expect(stored!.messages.last.text, 'half');
    expect(state.sending, isFalse);
    state.dispose();
  });

  test('clearing messages keeps the conversation record', () async {
    final state = make(ScriptedSource(const [
      TextDelta('answer'),
      ChatFinished(finishReason: 'stop'),
    ]));
    await state.send('q');

    await state.clearMessages();

    expect(state.messages, isEmpty);
    expect(await repo.load('c1'), isNotNull);
    state.dispose();
  });
}

final class _LiveSource implements ChatSource {
  _LiveSource(this.stream);

  final Stream<ChatEvent> stream;

  @override
  Stream<ChatEvent> streamChat(List<ChatMessage> history) => stream;

  @override
  void close() {}
}
