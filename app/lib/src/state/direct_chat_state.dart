import 'dart:async';
import 'dart:convert';

import 'package:direct_llm/direct_llm.dart';
import 'package:flutter/foundation.dart';

import '../platform/image_source.dart';
import '../platform/local_file_store.dart';
import '../platform/repositories.dart';

/// One direct-endpoint conversation.
///
/// Explicitly **not** an agent: the endpoint returns text, nothing executes, and
/// there is no session log with turn/step semantics. This class therefore owns a
/// plain message list instead of a transcript projection.
///
/// What it does keep from the Harness client is the discipline that matters for
/// usability: streaming text, a separate reasoning channel, cancellation, and the
/// provider's own error text.
final class DirectChatState extends ChangeNotifier {
  DirectChatState({
    required this.config,
    ChatSource? client,
    LocalFileStore? store,
    DirectConfigRepository? configs,
  })  : _client = client ?? DirectLlmClient(config: config),
        _store = store ?? LocalFileStore(),
        _configs = configs;

  // ignore_for_file: prefer_initializing_formals — public named parameters keep
  // the private seams out of the public surface.

  final DirectConfig config;
  final ChatSource _client;
  final LocalFileStore _store;
  final DirectConfigRepository? _configs;

  static const String _historyKey = 'direct_chat_v1';

  final List<ChatMessage> _messages = <ChatMessage>[];
  String _streamingText = '';
  String _streamingReasoning = '';
  bool _sending = false;
  String? _error;
  StreamSubscription<ChatEvent>? _subscription;
  bool _loaded = false;
  bool _disposed = false;

  List<ChatMessage> get messages => List<ChatMessage>.unmodifiable(_messages);
  bool get sending => _sending;
  String? get error => _error;

  /// Text arriving for the turn in flight.
  String get streamingText => _streamingText;

  /// Reasoning arriving for the turn in flight, shown collapsed.
  String get streamingReasoning => _streamingReasoning;

  /// Whether anything has been said yet.
  bool get isEmpty => _messages.isEmpty && _streamingText.isEmpty;

  /// Load persisted history once.
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final raw = await _store.read(_historyKey);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      for (final entry in decoded) {
        if (entry is! Map<String, Object?>) continue;
        final role = entry['role'];
        final text = entry['text'];
        if (role is! String || text is! String) continue;
        _messages.add(ChatMessage(
          role: ChatRole.fromWire(role),
          text: text,
          reasoning: entry['reasoning'] as String?,
        ));
      }
    } on FormatException {
      // A corrupt transcript is not worth failing a launch over.
      await _store.delete(_historyKey);
    }
    _notify();
  }

  Future<void> _persist() async {
    final payload = <Object?>[
      for (final message in _messages)
        <String, Object?>{
          'role': message.role.wire,
          'text': message.text,
          if (message.reasoning != null) 'reasoning': message.reasoning,
        },
    ];
    await _store.write(_historyKey, jsonEncode(payload));
  }

  /// Send one user turn and stream the answer.
  ///
  /// [images] become inline data URLs: a direct endpoint has no attachment store
  /// to upload into, so base64 is the only channel.
  Future<void> send(String text, {List<PickedImage> images = const <PickedImage>[]}) async {
    final trimmed = text.trim();
    if (_sending) return;
    if (trimmed.isEmpty && images.isEmpty) return;

    _messages.add(ChatMessage(
      role: ChatRole.user,
      text: trimmed,
      parts: <ChatPart>[
        for (final image in images)
          ImagePart(mediaType: image.mediaType, base64: base64Encode(image.bytes)),
      ],
    ));
    _sending = true;
    _error = null;
    _streamingText = '';
    _streamingReasoning = '';
    _notify();

    final bufferText = StringBuffer();
    final bufferReasoning = StringBuffer();
    final completer = Completer<void>();

    _subscription = _client.streamChat(_messages).listen(
      (event) {
        switch (event) {
          case TextDelta(:final text):
            bufferText.write(text);
            _streamingText = bufferText.toString();
            _notify();
          case ReasoningDelta(:final text):
            bufferReasoning.write(text);
            _streamingReasoning = bufferReasoning.toString();
            _notify();
          case ChatFinished(:final finishReason):
            // `length` means the answer was cut off mid-sentence; silently
            // accepting it would look like the model simply stopped.
            if (finishReason == 'length') {
              _error = '回答被截断（达到模型输出上限）。';
            }
            if (!completer.isCompleted) completer.complete();
        }
      },
      onError: (Object error) {
        _error = describeDirectFailure(error);
        if (!completer.isCompleted) completer.complete();
      },
      onDone: () {
        if (!completer.isCompleted) completer.complete();
      },
    );

    await completer.future;
    await _subscription?.cancel();
    _subscription = null;

    // Commit whatever arrived, even after an error: partial output is still the
    // answer the user saw on screen, and dropping it would make the transcript
    // disagree with what was displayed.
    if (bufferText.isNotEmpty || bufferReasoning.isNotEmpty) {
      _messages.add(ChatMessage(
        role: ChatRole.assistant,
        text: bufferText.toString(),
        reasoning: bufferReasoning.isEmpty ? null : bufferReasoning.toString(),
      ));
    }
    _streamingText = '';
    _streamingReasoning = '';
    _sending = false;
    _notify();
    await _persist();
  }

  /// Stop the turn in flight. Whatever arrived is kept.
  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    if (_streamingText.isNotEmpty || _streamingReasoning.isNotEmpty) {
      _messages.add(ChatMessage(
        role: ChatRole.assistant,
        text: _streamingText,
        reasoning: _streamingReasoning.isEmpty ? null : _streamingReasoning,
      ));
    }
    _streamingText = '';
    _streamingReasoning = '';
    _sending = false;
    _notify();
    await _persist();
  }

  /// Discard the conversation, keeping the endpoint configuration.
  Future<void> clear() async {
    await _subscription?.cancel();
    _subscription = null;
    _messages.clear();
    _streamingText = '';
    _streamingReasoning = '';
    _sending = false;
    _error = null;
    await _store.delete(_historyKey);
    _notify();
  }

  /// Forget the endpoint entirely.
  Future<void> forgetEndpoint() async {
    await clear();
    await _configs?.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription?.cancel());
    _client.close();
    super.dispose();
  }

  /// Notify only while the page still exists.
  void _notify() {
    if (!_disposed) notifyListeners();
  }
}

/// Turn a failure into one actionable line.
String describeDirectFailure(Object error) => switch (error) {
      DirectAuthError(:final message) => 'API key 被拒绝：$message',
      DirectApiError(:final statusCode, :final message) => '[$statusCode] $message',
      DirectTransportError(:final message) => '网络错误：$message',
      DirectProtocolError(:final message) => '响应格式异常：$message',
      _ => '$error',
    };
