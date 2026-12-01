/// What one streamed chat response produces.
library;

/// A delta from the endpoint.
sealed class ChatEvent {
  const ChatEvent();
}

/// Visible answer text.
final class TextDelta extends ChatEvent {
  const TextDelta(this.text);

  final String text;
}

/// Provider reasoning that is not part of the answer.
///
/// Shown collapsed: it explains a bad turn and is noise otherwise. It is never
/// fed back into the next request.
final class ReasoningDelta extends ChatEvent {
  const ReasoningDelta(this.text);

  final String text;
}

/// The endpoint finished the response.
final class ChatFinished extends ChatEvent {
  const ChatFinished({this.finishReason, this.usage});

  /// `stop`, `length`, `tool_calls`, `content_filter`…
  final String? finishReason;

  /// Token accounting, when the endpoint reports it (usually on the last chunk).
  final Map<String, Object?>? usage;
}
