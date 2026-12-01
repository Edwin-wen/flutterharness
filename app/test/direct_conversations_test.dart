import 'dart:convert';
import 'dart:io';

import 'package:direct_llm/direct_llm.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harness_mobile/src/platform/local_file_store.dart';
import 'package:harness_mobile/src/state/direct_conversations.dart';

void main() {
  late Directory dir;
  late LocalFileStore store;
  late DirectConversationsRepository repo;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('dsh_conv_');
    store = LocalFileStore(directory: dir);
    repo = DirectConversationsRepository(store: store);
  });

  tearDown(() => dir.deleteSync(recursive: true));

  DirectConversation make({
    required String id,
    List<ChatMessage> messages = const <ChatMessage>[],
    DateTime? updatedAt,
  }) {
    final now = updatedAt ?? DateTime.now();
    return DirectConversation(
      id: id,
      createdAt: now,
      updatedAt: now,
      model: 'deepseek-flash',
      messages: messages,
    );
  }

  const userMessage = ChatMessage(role: ChatRole.user, text: '什么是流式输出');
  const assistantMessage = ChatMessage(
    role: ChatRole.assistant,
    text: '边生成边返回。',
    reasoning: 'internal',
  );

  group('round trip', () {
    test('saves and reloads messages including reasoning', () async {
      await repo.save(make(id: 'a', messages: [userMessage, assistantMessage]));

      final loaded = (await repo.list()).single;
      expect(loaded.id, 'a');
      expect(loaded.messages, hasLength(2));
      expect(loaded.messages[0].text, '什么是流式输出');
      expect(loaded.messages[1].reasoning, 'internal');
    });

    test('keeps image parts so a later turn can resend them', () async {
      final withImage = make(id: 'img', messages: [
        ChatMessage(
          role: ChatRole.user,
          text: 'look',
          parts: const [ImagePart(mediaType: 'image/png', base64: 'AAAA')],
        ),
      ]);
      await repo.save(withImage);

      final part = (await repo.list()).single.messages.single.parts.single;
      expect(part, isA<ImagePart>());
      expect((part as ImagePart).base64, 'AAAA');
    });

    test('a conversation with no explicit title derives one from the first message',
        () async {
      await repo.save(make(id: 'a', messages: [userMessage]));
      // A generated title would need another model call; the first line is what
      // the user remembers.
      expect((await repo.list()).single.displayTitle, '什么是流式输出');
    });

    test('a long first message is truncated with an ellipsis', () async {
      final long = make(id: 'a', messages: const [
        ChatMessage(role: ChatRole.user, text: '一二三四五六七八九十一二三四五六七八九十一二三四五六七八九十多出来的字'),
      ]);
      await repo.save(long);
      final title = (await repo.list()).single.displayTitle;
      expect(title.endsWith('…'), isTrue);
      expect(title.length, lessThan(32));
    });

    test('an empty conversation is titled for the list', () async {
      await repo.save(make(id: 'empty'));
      expect((await repo.list()).single.displayTitle, '新对话');
    });
  });

  group('ordering and deletion', () {
    test('the list is newest first', () async {
      await repo.save(make(
        id: 'old',
        messages: const [ChatMessage(role: ChatRole.user, text: 'old')],
        updatedAt: DateTime.now().subtract(const Duration(hours: 2)),
      ));
      await repo.save(make(
        id: 'new',
        messages: const [ChatMessage(role: ChatRole.user, text: 'new')],
      ));
      // save() stamps updatedAt to now, so re-stamp the old one after the fact.
      final old = await repo.load('old');
      old!.updatedAt = DateTime.now().subtract(const Duration(hours: 2));
      await store.write(
        'direct.conv.v1.old',
        jsonEncode(old.toJson()),
      );

      expect((await repo.list()).map((c) => c.id), ['new', 'old']);
    });

    test('deleting removes the body and the index entry', () async {
      await repo.save(make(id: 'a', messages: [userMessage]));
      await repo.save(make(id: 'b'));
      await repo.delete('a');

      expect((await repo.list()).map((c) => c.id), ['b']);
      expect(await repo.load('a'), isNull);
    });

    test('deleteAll clears everything', () async {
      await repo.save(make(id: 'a'));
      await repo.save(make(id: 'b'));
      await repo.deleteAll();
      expect(await repo.list(), isEmpty);
      expect(await store.keys('direct.conv.'), isEmpty);
    });

    test('a missing body does not break the list', () async {
      await repo.save(make(id: 'a'));
      await store.delete('direct.conv.v1.a');
      // The index still names it; the list must skip rather than throw.
      expect(await repo.list(), isEmpty);
    });
  });

  group('resilience', () {
    test('a corrupted index is rebuilt from the files on disk', () async {
      await repo.save(make(id: 'a', messages: [userMessage]));
      await store.write('direct.index.v1', '{broken');
      final list = await repo.list();
      // Losing the index must not lose the conversations.
      expect(list.map((c) => c.id), ['a']);
    });

    test('a corrupted body is skipped', () async {
      await repo.save(make(id: 'a'));
      await store.write('direct.conv.v1.a', 'not json');
      expect(await repo.list(), isEmpty);
    });

    test('independent of file names outside the prefix', () async {
      await store.write('unrelated', '{"x":1}');
      await repo.save(make(id: 'a'));
      expect((await repo.list()).map((c) => c.id), ['a']);
    });
  });

  group('migration from the single-conversation layout', () {
    test('a legacy transcript becomes one conversation', () async {
      await store.write('direct_chat_v1', jsonEncode([
        {'role': 'user', 'text': '旧消息'},
        {'role': 'assistant', 'text': '旧回答', 'reasoning': 'r'},
      ]));

      final list = await repo.list();
      // Otherwise upgrading the app would silently discard the user's history.
      expect(list, hasLength(1));
      expect(list.single.messages, hasLength(2));
      expect(list.single.messages.first.text, '旧消息');
      expect(await store.read('direct_chat_v1'), isNull);
    });

    test('an empty legacy file is dropped without creating a conversation',
        () async {
      await store.write('direct_chat_v1', '[]');
      expect(await repo.list(), isEmpty);
      expect(await store.read('direct_chat_v1'), isNull);
    });
  });
}
