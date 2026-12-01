import 'dart:async';

import 'package:direct_llm/direct_llm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harness_mobile/src/pages/direct_chat_page.dart';

import 'support/fake_secret_store.dart';
import 'package:harness_mobile/src/platform/repositories.dart';
import 'package:harness_mobile/src/state/direct_conversations.dart';

/// A transport that emits a scripted stream.
///
/// The point of this test is the widget path: deltas must appear as they arrive,
/// reasoning must stay separate, and the turn must settle into a durable message.
final class FakeSource implements ChatSource {
  FakeSource(this.events);

  final List<ChatEvent> events;
  final List<List<ChatMessage>> requests = <List<ChatMessage>>[];
  bool closed = false;

  @override
  Stream<ChatEvent> streamChat(List<ChatMessage> history) async* {
    requests.add(List<ChatMessage>.of(history));
    for (final event in events) {
      yield event;
      await Future<void>.delayed(Duration.zero);
    }
  }

  @override
  void close() => closed = true;
}

DirectConfig config() => const DirectConfig(
      baseUrl: 'http://127.0.0.1:1',
      apiKey: 'sk-test',
      model: 'deepseek-flash',
    );

DirectConversation newConversation() {
  final now = DateTime.now();
  return DirectConversation(
    id: 'test-1',
    createdAt: now,
    updatedAt: now,
    model: 'deepseek-flash',
  );
}

DirectChatPage chatPage(ChatSource source, {DirectConversation? conversation}) =>
    DirectChatPage(
      config: config(),
      conversation: conversation ?? newConversation(),
      configs: DirectConfigRepository(store: FakeSecretStore()),
      chatForTest: source,
    );

Future<void> pumpChat(WidgetTester tester, FakeSource source, {String? text}) async {
  await tester.pumpWidget(MaterialApp(home: chatPage(source)));
  await tester.pumpAndSettle();

  if (text != null) {
    await tester.enterText(find.byType(TextField), text);
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('streamed text appears in the transcript', (tester) async {
    final source = FakeSource(const <ChatEvent>[
      TextDelta('流式'),
      TextDelta('输出'),
      ChatFinished(finishReason: 'stop'),
    ]);
    await pumpChat(tester, source, text: 'explain');

    expect(find.text('explain'), findsAtLeastNWidgets(1));
    expect(find.textContaining('流式输出'), findsOneWidget);
  });

  testWidgets('reasoning is kept out of the answer', (tester) async {
    final source = FakeSource(const <ChatEvent>[
      ReasoningDelta('thinking hard'),
      TextDelta('answer'),
      ChatFinished(finishReason: 'stop'),
    ]);
    await pumpChat(tester, source, text: 'q');

    // Reasoning collapses into its own disclosure; it must not appear as the
    // answer text.
    expect(find.text('思考过程'), findsOneWidget);
    expect(find.text('answer'), findsOneWidget);
  });

  testWidgets('the request carries only visible text, not reasoning',
      (tester) async {
    final source = FakeSource(const <ChatEvent>[
      ReasoningDelta('secret chain of thought'),
      TextDelta('visible'),
      ChatFinished(finishReason: 'stop'),
    ]);
    await pumpChat(tester, source, text: 'hi');
    await tester.enterText(find.byType(TextField), 'again');
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pumpAndSettle();

    final second = source.requests.last;
    final wire = second.map((message) => '${message.role.wire}:${message.text}').join('|');
    // Echoing reasoning back is not part of the protocol and doubles the prompt.
    expect(wire, isNot(contains('secret chain of thought')));
    expect(wire, contains('assistant:visible'));
  });

  testWidgets('a truncated answer says so', (tester) async {
    final source = FakeSource(const <ChatEvent>[
      TextDelta('half an ans'),
      ChatFinished(finishReason: 'length'),
    ]);
    await pumpChat(tester, source, text: 'q');

    // Silently accepting a cut-off answer looks like the model simply stopped.
    expect(find.textContaining('截断'), findsOneWidget);
  });

  testWidgets('an auth failure is reported in the banner', (tester) async {
    final source = _FailingSource(const DirectAuthError('API key 被拒绝'));
    await tester.pumpWidget(MaterialApp(home: chatPage(source)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'q');
    await tester.tap(find.byIcon(Icons.arrow_upward));
    // The failure is delivered through real async; runAsync lets it settle while
    // the spinner would otherwise keep pumpAndSettle spinning.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();

    expect(find.textContaining('API key 被拒绝'), findsOneWidget);
    // The composer must be usable again, or the user cannot retry.
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.enabled, isTrue);
  });

  testWidgets('a partial answer survives a mid-stream failure', (tester) async {
    final source = _FailingMidStream(const <ChatEvent>[TextDelta('partial')]);
    await tester.pumpWidget(MaterialApp(home: chatPage(source)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'q');
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pumpAndSettle();

    // What the user saw on screen must remain in the transcript.
    expect(find.text('partial'), findsOneWidget);
  });

  testWidgets('an empty app tells the user this mode has no tools',
      (tester) async {
    await pumpChat(tester, FakeSource(const <ChatEvent>[]));

    expect(find.textContaining('没有工具'), findsOneWidget);
    expect(find.textContaining('直连'), findsWidgets);
  });
}

final class _FailingSource implements ChatSource {
  _FailingSource(this.error);

  final Object error;

  @override
  Stream<ChatEvent> streamChat(List<ChatMessage> history) async* {
    yield* Stream<ChatEvent>.error(error);
  }

  @override
  void close() {}
}

final class _FailingMidStream implements ChatSource {
  _FailingMidStream(this.events);

  final List<ChatEvent> events;

  @override
  Stream<ChatEvent> streamChat(List<ChatMessage> history) async* {
    for (final event in events) {
      yield event;
    }
    throw const DirectTransportError('connection reset');
  }

  @override
  void close() {}
}
