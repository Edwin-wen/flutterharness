import 'dart:async';
import 'dart:convert';

import 'package:direct_llm/direct_llm.dart';
import 'package:flutter/foundation.dart';

import '../platform/image_source.dart';
import '../platform/repositories.dart';
import 'direct_conversations.dart';

/// One direct-endpoint conversation.
///
/// Explicitly **not** an agent: the endpoint returns text, nothing executes, and
/// there is no session log with turn/step semantics. This class therefore owns a
/// plain message list instead of a transcript projection.
///
/// What it does keep from the Harness client is the discipline that matters for
/// usability: streaming text, a separate reasoning channel, cancellation, the
/// provider's own error text, and durable history per conversation.
final class DirectChatState extends ChangeNotifier {
  DirectChatState({
    required this.conversation,
    required DirectConversationsRepository conversations,
    required this.config,
    ChatSource? client,
    DirectConfigRepository? configs,
  })  : _conversations = conversations,
        _configs = configs,
        _client = client ?? DirectLlmClient(config: config);

  // ignore_for_file: prefer_initializing_formals — public named parameters keep
  // the private seams out of the surface.
  final DirectConversation conversation;
  final DirectConfig config;
  final DirectConversationsRepository _conversations;
  final DirectConfigRepository? _configs;
  final ChatSource _client;

  String _streamingText = '';
  String _streamingReasoning = '';
  bool _sending = false;
  String? _error;
  StreamSubscription<ChatEvent>? _subscription;
  bool _disposed = false;

  /// Signals the streaming loop that the turn is over.
  ///
  /// Cancelling the subscription alone does not fire `onDone`, so without this
  /// `send()` would stay suspended forever after a stop.
  Completer<void>? _streamDone;

  /// The in-flight send, awaited by [stop] so a stop settles the same commit
  /// path instead of writing a second copy of the partial answer.
  Future<void>? _activeSend;

  List<ChatMessage> get messages => List<ChatMessage>.unmodifiable(conversation.messages);
  bool get sending => _sending;
  String? get error => _error;
  String get title => conversation.displayTitle;

  /// Text arriving for the turn in flight.
  String get streamingText => _streamingText;

  /// Reasoning arriving for the turn in flight, shown collapsed.
  String get streamingReasoning => _streamingReasoning;

  /// Whether anything has been said yet.
  bool get isEmpty => conversation.messages.isEmpty && _streamingText.isEmpty;

  /// Send one user turn and stream the answer.
  ///
  /// [images] become inline data URLs: a direct endpoint has no attachment store
  /// to upload into, so base64 is the only channel.
  Future<void> send(String text, {List<PickedImage> images = const <PickedImage>[]}) async {
    final trimmed = text.trim();
    if (_sending) return;
    if (trimmed.isEmpty && images.isEmpty) return;

    conversation.messages.add(ChatMessage(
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
    _streamDone = completer;

    _subscription = _client.streamChat(conversation.messages).listen(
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

    _activeSend = completer.future;
    await completer.future;
    _streamDone = null;
    await _subscription?.cancel();
    _subscription = null;

    // Commit whatever arrived, even after an error: partial output is still the
    // answer the user saw on screen, and dropping it would make the transcript
    // disagree with what was displayed.
    _activeSend = null;
    if (bufferText.isNotEmpty || bufferReasoning.isNotEmpty) {
      conversation.messages.add(ChatMessage(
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
  ///
  /// Delegates the commit to the in-flight [send]: doing it here as well would
  /// append the partial answer twice.
  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    final done = _streamDone;
    if (done != null && !done.isCompleted) done.complete();
    final active = _activeSend;
    _activeSend = null;
    if (active != null) await active;
  }

  /// Discard the messages, keeping the conversation itself.
  Future<void> clearMessages() async {
    await _subscription?.cancel();
    _subscription = null;
    final done = _streamDone;
    if (done != null && !done.isCompleted) done.complete();
    conversation.messages.clear();
    _streamingText = '';
    _streamingReasoning = '';
    _sending = false;
    _error = null;
    _notify();
    await _persist();
  }

  /// Persist the current messages.
  Future<void> _persist() async {
    // A disposed page must not lose the turn: the write is independent of the
    // widget tree.
    await _conversations.save(conversation);
  }

  /// Forget the endpoint entirely.
  Future<void> forgetEndpoint() async {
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
