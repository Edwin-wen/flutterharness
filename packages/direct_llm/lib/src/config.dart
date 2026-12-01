/// Endpoint configuration.
library;

/// Where and how to reach a model endpoint.
final class DirectConfig {
  const DirectConfig({
    required this.baseUrl,
    required this.apiKey,
    required this.model,
    this.reasoningEffort,
    this.systemPrompt,
  });

  /// HTTP(S) root, e.g. `https://api.deepseek.com`.
  final String baseUrl;

  /// Bearer credential. Never logged.
  final String apiKey;

  /// Model id the endpoint advertises.
  final String model;

  /// `low` | `high` | `max`, when the model advertises effort levels.
  final String? reasoningEffort;

  /// Optional standing instruction prepended to every request.
  ///
  /// A direct endpoint has no prompt assembly of its own, so this is the only
  /// place a persona can come from.
  final String? systemPrompt;

  /// The chat completions URL for this root.
  ///
  /// Accepts a root, a root with `/v1`, or an explicit endpoint, because people
  /// paste all three.
  String get chatCompletionsUrl {
    var base = baseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (base.endsWith('/chat/completions')) return base;
    return '$base/chat/completions';
  }

  /// The model listing URL for this root.
  String get modelsUrl {
    var base = baseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    // A pasted endpoint means the root still needs discovering.
    if (base.endsWith('/chat/completions')) {
      base = base.substring(0, base.length - '/chat/completions'.length);
    }
    return '$base/models';
  }

  DirectConfig copyWith({
    String? baseUrl,
    String? apiKey,
    String? model,
    String? reasoningEffort,
    String? systemPrompt,
  }) =>
      DirectConfig(
        baseUrl: baseUrl ?? this.baseUrl,
        apiKey: apiKey ?? this.apiKey,
        model: model ?? this.model,
        reasoningEffort: reasoningEffort ?? this.reasoningEffort,
        systemPrompt: systemPrompt ?? this.systemPrompt,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'baseUrl': baseUrl,
        'apiKey': apiKey,
        'model': model,
        if (reasoningEffort != null) 'reasoningEffort': reasoningEffort,
        if (systemPrompt != null) 'systemPrompt': systemPrompt,
      };

  static DirectConfig? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final baseUrl = json['baseUrl'];
    final model = json['model'];
    if (baseUrl is! String || baseUrl.trim().isEmpty) return null;
    if (model is! String || model.isEmpty) return null;
    final key = json['apiKey'];
    return DirectConfig(
      baseUrl: baseUrl,
      apiKey: key is String ? key : '',
      model: model,
      reasoningEffort: json['reasoningEffort'] as String?,
      systemPrompt: json['systemPrompt'] as String?,
    );
  }

  /// Never print the key.
  @override
  String toString() => 'DirectConfig($baseUrl, $model)';
}

/// One model the endpoint advertises.
final class ModelInfo {
  const ModelInfo({
    required this.id,
    this.displayName,
    this.contextWindow,
    this.inputModalities = const <String>[],
    this.effortLevels = const <String>[],
  });

  final String id;
  final String? displayName;
  final int? contextWindow;

  /// e.g. `text`, `image`.
  final List<String> inputModalities;

  /// Supported `reasoning_effort` values; empty when the model has none.
  final List<String> effortLevels;

  /// Whether this model accepts images.
  bool get supportsImages => inputModalities.contains('image');

  static ModelInfo fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw const FormatException('model entry is not an object');
    }
    final id = json['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('model entry has no id');
    }
    final modalities = json['input_modalities'];
    final effort = json['effort'];
    return ModelInfo(
      id: id,
      displayName: json['name'] as String?,
      contextWindow: (json['context_window'] as num?)?.toInt(),
      inputModalities: modalities is List
          ? modalities.whereType<String>().toList(growable: false)
          : const <String>[],
      effortLevels: effort is Map<String, Object?> && effort['supported_levels'] is List
          ? (effort['supported_levels']! as List).whereType<String>().toList(growable: false)
          : const <String>[],
    );
  }
}
