/// One conversation turn, in the shape the endpoint accepts.
library;

/// Who produced a message.
enum ChatRole {
  system('system'),
  user('user'),
  assistant('assistant');

  const ChatRole(this.wire);

  final String wire;

  static ChatRole fromWire(String value) => ChatRole.values.firstWhere(
        (role) => role.wire == value,
        orElse: () => ChatRole.user,
      );
}

/// An attachment inside a user message.
sealed class ChatPart {
  const ChatPart();

  Map<String, Object?> toJson();
}

/// Plain text.
final class TextPart extends ChatPart {
  const TextPart(this.text);

  final String text;

  @override
  Map<String, Object?> toJson() => <String, Object?>{'type': 'text', 'text': text};
}

/// An inline image, base64 encoded.
///
/// Sent as a data URL, which is the only form a direct endpoint accepts: there
/// is no attachment store to upload into.
final class ImagePart extends ChatPart {
  const ImagePart({required this.mediaType, required this.base64});

  final String mediaType;
  final String base64;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
        'type': 'image_url',
        'image_url': <String, Object?>{'url': 'data:$mediaType;base64,$base64'},
      };
}

/// One message in the transcript.
final class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.text,
    this.parts = const <ChatPart>[],
    this.reasoning,
  });

  final ChatRole role;

  /// Visible text. Empty is legal for an assistant turn that only reasoned.
  final String text;

  /// Non-text content, ordered as sent. Text parts are not duplicated here.
  final List<ChatPart> parts;

  /// Provider reasoning, when it returned any. Never sent back: only visible
  /// text belongs in the next request's history.
  final String? reasoning;

  bool get isEmpty => text.trim().isEmpty && parts.isEmpty;

  /// History entry for the next request.
  ///
  /// Images are included; reasoning is not, because echoing it back is not part
  /// of the protocol and inflates the prompt.
  Map<String, Object?> toWire() {
    if (parts.isEmpty) {
      return <String, Object?>{'role': role.wire, 'content': text};
    }
    return <String, Object?>{
      'role': role.wire,
      'content': <Object?>[
        if (text.trim().isNotEmpty) TextPart(text).toJson(),
        for (final part in parts) part.toJson(),
      ],
    };
  }

  ChatMessage copyWith({String? text, String? reasoning}) => ChatMessage(
        role: role,
        text: text ?? this.text,
        parts: parts,
        reasoning: reasoning ?? this.reasoning,
      );
}
