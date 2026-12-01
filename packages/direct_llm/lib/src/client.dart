import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'errors.dart';
import 'messages.dart';
import 'sse.dart';
import 'stream_events.dart';
import 'config.dart';

/// The one operation the chat UI needs.
///
/// Depending on an interface rather than the concrete client is what lets a test
/// drive streaming text into the widget tree, which is otherwise only verifiable
/// by hand on a device.
abstract interface class ChatSource {
  /// Stream one answer for [history].
  Stream<ChatEvent> streamChat(List<ChatMessage> history);

  /// Release resources.
  void close();
}

/// Talks to an OpenAI-compatible endpoint.
///
/// Scope: one request in, one streamed answer out. There is no agent loop, no
/// tool execution, and no session log — those belong to a Harness Host, and
/// pretending otherwise would produce a client that silently does less than the
/// user expects.
final class DirectLlmClient implements ChatSource {
  DirectLlmClient({
    required this.config,
    HttpClient? httpClient,
    Duration timeout = const Duration(minutes: 5),
  })  : _http = httpClient ?? HttpClient(),
        _ownsClient = httpClient == null,
        _timeout = timeout;

  final DirectConfig config;
  final HttpClient _http;
  final bool _ownsClient;
  final Duration _timeout;

  /// List the models the endpoint advertises.
  ///
  /// Used by the settings screen so the user picks from real ids instead of
  /// typing one and discovering a typo only when a chat fails.
  Future<List<ModelInfo>> listModels() async {
    final response = await _send('GET', config.modelsUrl);
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) {
      throw _failure(response.statusCode, body);
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException catch (error) {
      throw DirectProtocolError('model list is not JSON', cause: error);
    }
    if (decoded is! Map<String, Object?>) {
      throw const DirectProtocolError('model list is not an object');
    }
    final data = decoded['data'];
    if (data is! List) {
      throw const DirectProtocolError('model list has no data array');
    }
    return data.map(ModelInfo.fromJson).toList(growable: false);
  }

  /// Stream one answer.
  ///
  /// [history] is sent as given; the caller owns what belongs in it. Reasoning is
  /// excluded by [ChatMessage.toWire] on purpose.
  @override
  Stream<ChatEvent> streamChat(List<ChatMessage> history) async* {
    final response = await _send('POST', config.chatCompletionsUrl, body: <String, Object?>{
      'model': config.model,
      'stream': true,
      'messages': <Object?>[
        if (config.systemPrompt != null && config.systemPrompt!.trim().isNotEmpty)
          <String, Object?>{'role': 'system', 'content': config.systemPrompt},
        for (final message in history) message.toWire(),
      ],
      if (config.reasoningEffort != null) 'reasoning_effort': config.reasoningEffort,
      // Ask for usage on the final chunk; the endpoint omits it otherwise.
      'stream_options': <String, Object?>{'include_usage': true},
    });

    if (response.statusCode != 200) {
      final body = await response.transform(utf8.decoder).join();
      throw _failure(response.statusCode, body);
    }

    final parser = SseParser();
    var sawDone = false;
    String? finishReason;
    Map<String, Object?>? usage;

    void absorb(_ParsedChunk chunk) {
      finishReason = chunk.finishReason ?? finishReason;
      usage = chunk.usage ?? usage;
    }

    await for (final piece in response.transform(utf8.decoder)) {
      for (final event in parser.add(piece)) {
        final chunk = _parseEvent(event);
        if (chunk == null) {
          sawDone = true;
          break;
        }
        absorb(chunk);
        if (chunk.reasoning != null) yield ReasoningDelta(chunk.reasoning!);
        if (chunk.text != null) yield TextDelta(chunk.text!);
      }
      if (sawDone) break;
    }

    if (!sawDone) {
      // Some gateways close without `[DONE]`; flush whatever completed so a
      // truncated-but-usable answer is not thrown away.
      final tail = parser.flush();
      if (tail != null) {
        final chunk = _parseEvent(tail);
        if (chunk != null) {
          absorb(chunk);
          if (chunk.reasoning != null) yield ReasoningDelta(chunk.reasoning!);
          if (chunk.text != null) yield TextDelta(chunk.text!);
        }
      }
    }

    if (finishReason != null || usage != null) {
      yield ChatFinished(finishReason: finishReason, usage: usage);
    }
  }

  /// Parse one SSE event.
  ///
  /// Returns every field the chunk carries rather than one event, because an
  /// endpoint may put content and `finish_reason` in the same chunk and a single
  /// Stream cannot yield two events for one chunk.
  _ParsedChunk? _parseEvent(SseEvent event) {
    final data = event.data.trim();
    if (data == '[DONE]') return null;
    if (data.isEmpty) return null;

    final Object? decoded;
    try {
      decoded = jsonDecode(data);
    } on FormatException catch (error) {
      throw DirectProtocolError('stream chunk is not JSON', cause: error);
    }
    if (decoded is! Map<String, Object?>) {
      throw const DirectProtocolError('stream chunk is not an object');
    }

    // An error can arrive inside the stream after a 200.
    final error = decoded['error'];
    if (error is Map<String, Object?>) {
      throw DirectApiError(
        statusCode: 200,
        code: '${error['code'] ?? error['type'] ?? 'stream_error'}',
        message: '${error['message'] ?? 'stream error'}',
      );
    }

    final usage = decoded['usage'];
    final usageMap = usage is Map<String, Object?> ? usage : null;
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      // Usage-only chunk.
      return _ParsedChunk(usage: usageMap);
    }
    final choice = choices.first;
    if (choice is! Map<String, Object?>) {
      throw const DirectProtocolError('stream choice is not an object');
    }

    String? text;
    String? reasoning;
    final delta = choice['delta'];
    if (delta is Map<String, Object?>) {
      final reasoningValue = delta['reasoning_content'];
      if (reasoningValue is String && reasoningValue.isNotEmpty) {
        reasoning = reasoningValue;
      }
      final content = delta['content'];
      if (content is String && content.isNotEmpty) text = content;
    }

    final finish = choice['finish_reason'];
    return _ParsedChunk(
      text: text,
      reasoning: reasoning,
      finishReason: finish is String ? finish : null,
      usage: usageMap,
    );
  }

  Future<HttpClientResponse> _send(
    String method,
    String url, {
    Map<String, Object?>? body,
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      throw DirectTransportError('无效的地址：$url');
    }
    try {
      final request = await _http.openUrl(method, uri).timeout(_timeout);
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${config.apiKey}');
      request.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
      if (body != null) {
        request.headers.contentType = ContentType.json;
        final encoded = utf8.encode(jsonEncode(body));
        request.headers.contentLength = encoded.length;
        request.add(encoded);
      }
      return await request.close().timeout(_timeout);
    } on SocketException catch (error) {
      throw DirectTransportError('无法连接 ${uri.host}', cause: error);
    } on TimeoutException catch (error) {
      throw DirectTransportError('连接 ${uri.host} 超时', cause: error);
    } on HandshakeException catch (error) {
      throw DirectTransportError('TLS 握手失败：${uri.host}', cause: error);
    }
  }

  /// Turn a non-200 body into the most specific failure available.
  DirectLlmException _failure(int status, String body) {
    String? code;
    String? message;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, Object?>) {
        final error = decoded['error'];
        if (error is Map<String, Object?>) {
          code = error['code']?.toString() ?? error['type']?.toString();
          message = error['message']?.toString();
        } else if (decoded['message'] is String) {
          message = decoded['message'] as String;
        }
      }
    } on FormatException {
      // Non-JSON body: fall through to the status-based message.
    }

    if (status == 401 || status == 403) {
      return DirectAuthError(message ?? 'API key 被拒绝', statusCode: status);
    }
    return DirectApiError(
      statusCode: status,
      code: code ?? 'http_$status',
      message: message ?? 'HTTP $status',
      details: body.length > 500 ? '${body.substring(0, 500)}…' : body,
    );
  }

  /// Release the underlying client.
  @override
  void close() {
    if (_ownsClient) _http.close(force: true);
  }
}

/// One parsed stream chunk: everything it carried.
final class _ParsedChunk {
  const _ParsedChunk({this.text, this.reasoning, this.finishReason, this.usage});

  final String? text;
  final String? reasoning;
  final String? finishReason;
  final Map<String, Object?>? usage;
}
