import 'dart:convert';

import 'package:direct_llm/direct_llm.dart';

import '../platform/local_file_store.dart';

/// One stored direct-mode conversation.
///
/// Deliberately small: a direct endpoint has no session log, so this is the whole
/// record — the messages, plus enough metadata to list and sort it.
final class DirectConversation {
  DirectConversation({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    required this.model,
    List<ChatMessage> messages = const <ChatMessage>[],
    this.title,
  }) : messages = List<ChatMessage>.of(messages);

  final String id;
  final DateTime createdAt;
  DateTime updatedAt;
  final String model;
  final List<ChatMessage> messages;

  /// Explicit name, when one was stored. Falls back to the first user message.
  final String? title;

  /// A name a human can scan.
  ///
  /// Derived from the first user message rather than generated: a direct endpoint
  /// would have to be called again for a title, and the first line is what the
  /// user actually remembers.
  String get displayTitle {
    final explicit = title;
    if (explicit != null && explicit.trim().isNotEmpty) return explicit;
    for (final message in messages) {
      if (message.role != ChatRole.user) continue;
      final text = message.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isEmpty) continue;
      return text.length > 28 ? '${text.substring(0, 28)}…' : text;
    }
    return '新对话';
  }

  bool get isEmpty => messages.isEmpty;

  /// One-line preview for the list.
  String get preview {
    for (final message in messages.reversed) {
      if (message.role != ChatRole.assistant) continue;
      final text = message.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isEmpty) continue;
      return text.length > 60 ? '${text.substring(0, 60)}…' : text;
    }
    return '';
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
        'model': model,
        if (title != null) 'title': title,
        'messages': <Object?>[
          for (final message in messages) _messageToJson(message),
        ],
      };

  static Map<String, Object?> _messageToJson(ChatMessage message) => <String, Object?>{
        'role': message.role.wire,
        'text': message.text,
        if (message.reasoning != null) 'reasoning': message.reasoning,
        if (message.parts.isNotEmpty)
          'parts': <Object?>[
            for (final part in message.parts) _partToJson(part),
          ],
      };

  static Map<String, Object?> _partToJson(ChatPart part) => switch (part) {
        TextPart(:final text) => <String, Object?>{'type': 'text', 'text': text},
        ImagePart(:final mediaType, :final base64) => <String, Object?>{
            'type': 'image',
            'mediaType': mediaType,
            'base64': base64,
          },
      };

  static DirectConversation? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    final model = json['model'];

    final messages = <ChatMessage>[];
    final raw = json['messages'];
    if (raw is List) {
      for (final entry in raw) {
        final message = _messageFromJson(entry);
        if (message != null) messages.add(message);
      }
    }
    return DirectConversation(
      id: id,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (json['createdAt'] as num?)?.toInt() ?? 0,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['updatedAt'] as num?)?.toInt() ?? 0,
      ),
      model: model is String && model.isNotEmpty ? model : '',
      messages: messages,
      title: json['title'] as String?,
    );
  }

  static ChatMessage? _messageFromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final role = json['role'];
    final text = json['text'];
    if (role is! String || text is! String) return null;

    final parts = <ChatPart>[];
    final rawParts = json['parts'];
    if (rawParts is List) {
      for (final entry in rawParts) {
        if (entry is! Map<String, Object?>) continue;
        if (entry['type'] == 'image') {
          final mediaType = entry['mediaType'];
          final base64 = entry['base64'];
          if (mediaType is String && base64 is String) {
            parts.add(ImagePart(mediaType: mediaType, base64: base64));
          }
        } else if (entry['type'] == 'text' && entry['text'] is String) {
          parts.add(TextPart(entry['text']! as String));
        }
      }
    }
    return ChatMessage(
      role: ChatRole.fromWire(role),
      text: text,
      parts: parts,
      reasoning: json['reasoning'] as String?,
    );
  }
}

/// Stores conversations as one file each, with a small index for the list.
///
/// Splitting them matters: the list must stay cheap to open even when individual
/// conversations are long, and a single document would rewrite every message on
/// each turn.
final class DirectConversationsRepository {
  DirectConversationsRepository({LocalFileStore? store})
      : _store = store ?? LocalFileStore();

  static const String _indexKey = 'direct.index.v1';
  static const String _conversationPrefix = 'direct.conv.v1.';

  /// Legacy single-conversation key, migrated on first read.
  static const String _legacyKey = 'direct_chat_v1';

  final LocalFileStore _store;

  String _keyFor(String id) => '$_conversationPrefix$id';

  /// Read the index, newest first.
  Future<List<DirectConversation>> list() async {
    await _migrateLegacy();
    final raw = await _store.read(_indexKey);
    if (raw == null) return const <DirectConversation>[];

    final ids = <String>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?> && decoded['ids'] is List) {
        ids.addAll((decoded['ids']! as List).whereType<String>());
      }
    } on FormatException {
      // Fall through to the disk scan below: a damaged index must not hide the
      // conversations that are still there.
    }

    // Always reconcile with what is actually on disk. A crash between writing a
    // body and updating the index would otherwise orphan that conversation, and a
    // corrupted index would hide all of them.
    final onDisk = (await _store.keys(_conversationPrefix))
        .map((key) => key.substring(_conversationPrefix.length));
    final repaired = <String>[];
    final seen = <String>{};
    for (final id in <String>[...ids, ...onDisk]) {
      if (seen.add(id)) repaired.add(id);
    }
    if (repaired.length != ids.length) {
      await _store.write(_indexKey, jsonEncode(<String, Object?>{'ids': repaired}));
    }
    ids
      ..clear()
      ..addAll(repaired);

    final items = <DirectConversation>[];
    for (final id in ids) {
      final conversation = await load(id);
      // A index entry without a body is a leftover from a failed write; drop it
      // rather than showing a conversation that cannot open.
      if (conversation != null) items.add(conversation);
    }
    items.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return items;
  }

  Future<DirectConversation?> load(String id) async {
    final raw = await _store.read(_keyFor(id));
    if (raw == null) return null;
    try {
      return DirectConversation.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  Future<void> save(DirectConversation conversation) async {
    conversation.updatedAt = DateTime.now();
    await _store.write(_keyFor(conversation.id), jsonEncode(conversation.toJson()));
    await _rewriteIndex(conversation.id);
  }

  Future<void> delete(String id) async {
    await _store.delete(_keyFor(id));
    await _rewriteIndex(null, removed: id);
  }

  Future<void> deleteAll() async {
    for (final key in await _store.keys(_conversationPrefix)) {
      await _store.delete(key);
    }
    await _store.delete(_indexKey);
  }

  Future<void> _rewriteIndex(String? added, {String? removed}) async {
    final raw = await _store.read(_indexKey);
    final ids = <String>[];
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, Object?> && decoded['ids'] is List) {
          ids.addAll((decoded['ids']! as List).whereType<String>());
        }
      } on FormatException {
        // Rebuild from whatever files exist instead of losing the list.
        ids.addAll((await _store.keys(_conversationPrefix))
            .map((key) => key.substring(_conversationPrefix.length)));
      }
    } else {
      ids.addAll((await _store.keys(_conversationPrefix))
          .map((key) => key.substring(_conversationPrefix.length)));
    }

    if (added != null && !ids.contains(added)) ids.add(added);
    if (removed != null) ids.remove(removed);
    await _store.write(_indexKey, jsonEncode(<String, Object?>{'ids': ids}));
  }

  /// Fold a pre-list conversation into the new layout.
  ///
  /// Users who already had a single chat would otherwise lose it on upgrade. The
  /// first build of this mode wrote the file with a `dsh_` prefix, so both names
  /// are checked.
  Future<void> _migrateLegacy() async {
    final raw =
        await _store.read(_legacyKey) ?? await _store.read('dsh_$_legacyKey');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List && decoded.isNotEmpty) {
        final messages = <ChatMessage>[];
        for (final entry in decoded) {
          final message = DirectConversation._messageFromJson(entry);
          if (message != null) messages.add(message);
        }
        if (messages.isNotEmpty) {
          final now = DateTime.now();
          final conversation = DirectConversation(
            id: 'legacy-${now.millisecondsSinceEpoch}',
            createdAt: now,
            updatedAt: now,
            model: '',
            messages: messages,
          );
          await _store.write(_keyFor(conversation.id), jsonEncode(conversation.toJson()));
          await _rewriteIndex(conversation.id);
        }
      }
    } on FormatException {
      // Nothing salvageable; the old file is removed below regardless.
    }
    await _store.delete(_legacyKey);
    await _store.delete('dsh_$_legacyKey');
  }
}
