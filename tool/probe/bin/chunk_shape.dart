/// Prints distinct live-chunk shapes from one real turn.
///
/// Streaming text rendering depends on these; guessing them produces a renderer
/// that silently shows nothing.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_client/generated.dart';

Future<void> main(List<String> argv) async {
  final parsed = parseLaunchUrl(argv.first)!;
  final session = await exchangeLaunchToken(
      authority: parsed.authority, launchToken: parsed.token);
  final mux = await MuxConnection.connect(session);
  final rpc = UnaryRpc(session: session);
  final api = SessionApi(rpc, mux);

  final created = await api.create(const <String, Object?>{});
  final id = (created! as Map<String, Object?>)['sessionId']! as String;
  final stream = api.follow(buildFollowRequest(SessionAddress.session(id)));

  final samples = <String, Object?>{};
  final done = Completer<void>();
  final sub = stream.items.listen((item) {
    final frame = SessionFollowFrame.fromJson(item);
    if (frame is SessionAssistantStreamFrame && frame.kind == 'chunk') {
      final chunk = frame.chunk;
      if (chunk is Map) {
        final key = '${chunk['type']}';
        samples.putIfAbsent(key, () => chunk);
      }
    }
    if (frame is SessionEventFrame && frame.event.type == 'turn/end') {
      if (!done.isCompleted) done.complete();
    }
  });

  await rpc.call('session/prompt', <String, Object?>{
    'request': <String, Object?>{
      'requestId': 'shape-${DateTime.now().microsecondsSinceEpoch}',
      'sessionId': id,
      'mode': 'queue',
      'content': [
        {'type': 'text', 'text': 'Count from 1 to 5 slowly.'},
      ],
    },
  });
  await done.future.timeout(const Duration(seconds: 120), onTimeout: () {});
  await sub.cancel();
  stream.cancel();
  await mux.close();
  rpc.close();

  stdout.writeln('distinct chunk types: ${samples.keys.join(", ")}');
  for (final e in samples.entries) {
    final s = const JsonEncoder.withIndent('  ').convert(e.value);
    stdout.writeln('\n### ${e.key}\n${s.length > 500 ? '${s.substring(0, 500)}…' : s}');
  }
}
