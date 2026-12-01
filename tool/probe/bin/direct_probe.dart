/// Drives the direct-endpoint client against a real provider.
///
/// The key comes from the environment so it is never in the repository:
///   DEEPSEEK_KEY=sk-… dart run tool/probe/bin/direct_probe.dart
library;

import 'dart:io';

import 'package:direct_llm/direct_llm.dart';

Future<void> main(List<String> argv) async {
  final key = Platform.environment['DEEPSEEK_KEY'];
  if (key == null || key.isEmpty) {
    stderr.writeln('set DEEPSEEK_KEY');
    exit(64);
  }
  final baseUrl = argv.isNotEmpty ? argv.first : 'https://api.deepseek.com';
  final config = DirectConfig(
    baseUrl: baseUrl,
    apiKey: key,
    model: 'deepseek-flash',
    reasoningEffort: 'low',
  );
  final client = DirectLlmClient(config: config);

  try {
    stdout.writeln('models:');
    for (final model in await client.listModels()) {
      stdout.writeln('  ${model.id}  images=${model.supportsImages} '
          'effort=${model.effortLevels.join("/")}');
    }

    stdout.writeln('\nstreaming:');
    final answer = StringBuffer();
    var reasoning = 0;
    await for (final event in client.streamChat([
      const ChatMessage(role: ChatRole.user, text: '用一句话解释什么是流式输出。'),
    ])) {
      switch (event) {
        case TextDelta(text: final delta):
          answer.write(delta);
          stdout.write(delta);
        case ReasoningDelta(text: final delta):
          reasoning += delta.length;
        case ChatFinished(:final finishReason, :final usage):
          stdout.writeln('\nfinish=$finishReason usage=${usage?['total_tokens']}');
      }
    }
    stdout.writeln('reasoning chars: $reasoning');
    stdout.writeln('answer chars   : ${answer.length}');
    stdout.writeln(answer.isEmpty ? 'DIRECT PROBE FAILED' : 'DIRECT PROBE PASSED');
  } on DirectLlmException catch (error) {
    stderr.writeln('FAILED: $error');
    exit(1);
  } finally {
    client.close();
  }
}
