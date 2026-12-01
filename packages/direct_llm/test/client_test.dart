import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:direct_llm/direct_llm.dart';
import 'package:test/test.dart';

/// Serves canned responses on a loopback port.
///
/// A fake transport would test less: this exercises the real chunked transfer,
/// the real SSE framing over a socket, and the real status handling.
final class FakeEndpoint {
  late HttpServer _server;
  final List<({String method, String path, Map<String, String> headers, String body})>
      requests = [];

  /// Value returned by the next chat request, as already-framed SSE text.
  String sseBody = '';
  int status = 200;
  String errorBody = '';

  String get baseUrl => 'http://127.0.0.1:${_server.port}';

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    unawaited(_serve());
  }

  Future<void> _serve() async {
    await for (final request in _server) {
      final body = await utf8.decoder.bind(request).join();
      requests.add((
        method: request.method,
        path: request.uri.path,
        headers: <String, String>{
          'authorization': request.headers.value(HttpHeaders.authorizationHeader) ?? '',
        },
        body: body,
      ));

      if (request.uri.path.endsWith('/models')) {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'data': [
            {
              'id': 'deepseek-flash',
              'name': 'DeepSeek-V4.1-Flash',
              'context_window': 1048576,
              'input_modalities': ['text', 'image'],
              'effort': {
                'supported_levels': ['low', 'high', 'max'],
              },
            },
          ],
        }));
        await request.response.close();
        continue;
      }

      request.response.statusCode = status;
      if (status == 200) {
        request.response.headers.contentType =
            ContentType('text', 'event-stream', charset: 'utf-8');
        // Write in small pieces so the parser must survive split JSON.
        const size = 17;
        for (var i = 0; i < sseBody.length; i += size) {
          request.response.write(
            sseBody.substring(i, i + size > sseBody.length ? sseBody.length : i + size),
          );
          await request.response.flush();
        }
      } else {
        request.response.headers.contentType = ContentType.json;
        request.response.write(errorBody);
      }
      await request.response.close();
    }
  }

  Future<void> stop() => _server.close(force: true);
}

String chunk({
  String? content,
  String? reasoning,
  String? finish,
  Map<String, Object?>? usage,
}) =>
    'data: ${jsonEncode({
      'choices': [
        {
          'index': 0,
          'delta': {
            if (content != null) 'content': content,
            if (reasoning != null) 'reasoning_content': reasoning,
          },
          'finish_reason': finish,
        },
      ],
      if (usage != null) 'usage': usage,
    })}\n\n';

void main() {
  late FakeEndpoint endpoint;
  late DirectLlmClient client;

  setUp(() async {
    endpoint = FakeEndpoint();
    await endpoint.start();
    client = DirectLlmClient(
      config: DirectConfig(
        baseUrl: endpoint.baseUrl,
        apiKey: 'sk-test',
        model: 'deepseek-flash',
      ),
    );
  });

  tearDown(() async {
    client.close();
    await endpoint.stop();
  });

  group('streamChat', () {
    test('yields text deltas then a finish', () async {
      endpoint.sseBody = [
        chunk(reasoning: 'thinking'),
        chunk(content: 'ok'),
        chunk(content: '!', finish: 'stop', usage: {'total_tokens': 7}),
        'data: [DONE]\n\n',
      ].join();

      final events = await client.streamChat([
        const ChatMessage(role: ChatRole.user, text: 'hi'),
      ]).toList();

      expect(events.whereType<ReasoningDelta>().single.text, 'thinking');
      expect(events.whereType<TextDelta>().map((e) => e.text).join(), 'ok!');
      final finish = events.whereType<ChatFinished>().single;
      expect(finish.finishReason, 'stop');
      expect(finish.usage?['total_tokens'], 7);
    });

    test('sends the bearer token and the stream flag', () async {
      endpoint.sseBody = 'data: [DONE]\n\n';
      await client.streamChat([
        const ChatMessage(role: ChatRole.user, text: 'hi'),
      ]).toList();

      final request = endpoint.requests.single;
      expect(request.path, '/chat/completions');
      expect(request.headers['authorization'], 'Bearer sk-test');
      final body = jsonDecode(request.body) as Map<String, Object?>;
      expect(body['stream'], true);
      expect(body['model'], 'deepseek-flash');
    });

    test('includes the system prompt only when configured', () async {
      endpoint.sseBody = 'data: [DONE]\n\n';
      await client.streamChat([
        const ChatMessage(role: ChatRole.user, text: 'hi'),
      ]).toList();
      var body = jsonDecode(endpoint.requests.single.body) as Map<String, Object?>;
      expect((body['messages']! as List), hasLength(1));

      final withPrompt = DirectLlmClient(
        config: DirectConfig(
          baseUrl: endpoint.baseUrl,
          apiKey: 'k',
          model: 'm',
          systemPrompt: 'be terse',
        ),
      );
      await withPrompt.streamChat([
        const ChatMessage(role: ChatRole.user, text: 'hi'),
      ]).toList();
      body = jsonDecode(endpoint.requests.last.body) as Map<String, Object?>;
      final messages = body['messages']! as List;
      expect(messages, hasLength(2));
      expect((messages.first as Map)['role'], 'system');
      withPrompt.close();
    });

    test('survives a stream that ends without [DONE]', () async {
      endpoint.sseBody = chunk(content: 'partial', finish: 'length');
      final events = await client.streamChat([
        const ChatMessage(role: ChatRole.user, text: 'hi'),
      ]).toList();
      // A gateway that closes early must not cost the user the answer it did send.
      expect(events.whereType<TextDelta>().single.text, 'partial');
      expect(events.whereType<ChatFinished>().single.finishReason, 'length');
    });

    test('reports an error delivered inside a 200 stream', () async {
      endpoint.sseBody =
          'data: ${jsonEncode({'error': {'code': 'overloaded', 'message': 'busy'}})}\n\n';
      await expectLater(
        client.streamChat([const ChatMessage(role: ChatRole.user, text: 'hi')]).toList(),
        throwsA(isA<DirectApiError>().having((e) => e.code, 'code', 'overloaded')),
      );
    });
  });

  group('failures', () {
    test('401 becomes an auth error with the provider message', () async {
      endpoint.status = 401;
      endpoint.errorBody = jsonEncode({
        'error': {'code': 'invalid_api_key', 'message': 'Authentication Fails'},
      });
      await expectLater(
        client.streamChat([const ChatMessage(role: ChatRole.user, text: 'hi')]).toList(),
        throwsA(isA<DirectAuthError>()
            .having((e) => e.message, 'message', contains('Authentication'))),
      );
    });

    test('402 surfaces the provider text rather than a bare status', () async {
      endpoint.status = 402;
      endpoint.errorBody = jsonEncode({
        'error': {'type': 'insufficient_balance', 'message': '余额不足'},
      });
      await expectLater(
        client.streamChat([const ChatMessage(role: ChatRole.user, text: 'hi')]).toList(),
        throwsA(isA<DirectApiError>()
            .having((e) => e.statusCode, 'status', 402)
            .having((e) => e.message, 'message', contains('余额'))),
      );
    });

    test('an unreachable host is a transport error', () async {
      final broken = DirectLlmClient(
        config: const DirectConfig(
          baseUrl: 'http://127.0.0.1:1',
          apiKey: 'k',
          model: 'm',
        ),
        timeout: const Duration(seconds: 2),
      );
      await expectLater(
        broken.streamChat([const ChatMessage(role: ChatRole.user, text: 'hi')]).toList(),
        throwsA(isA<DirectTransportError>()),
      );
      broken.close();
    });
  });

  group('listModels', () {
    test('parses ids, modalities and effort levels', () async {
      final models = await client.listModels();
      final model = models.single;
      expect(model.id, 'deepseek-flash');
      expect(model.displayName, 'DeepSeek-V4.1-Flash');
      expect(model.supportsImages, isTrue);
      expect(model.effortLevels, ['low', 'high', 'max']);
      expect(model.contextWindow, 1048576);
    });
  });
}
