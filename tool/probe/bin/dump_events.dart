/// Prints one real sample of every Session event type, so rendering is designed
/// against observed shapes rather than guessed ones.
library;

import 'dart:convert';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_client/generated.dart';

Future<void> main(List<String> argv) async {
  final url = argv.isNotEmpty ? argv.first : null;
  if (url == null) {
    stderr.writeln('usage: dump_events <launch-url> [sessionId]');
    exit(64);
  }
  final parsed = parseLaunchUrl(url)!;
  final session = await exchangeLaunchToken(
    authority: parsed.authority,
    launchToken: parsed.token,
  );
  final mux = await MuxConnection.connect(session);
  final api = SessionApi(UnaryRpc(session: session), mux);

  final list = decodeSessionList(await api.list(const <String, Object?>{}));
  final target = argv.length > 1
      ? argv[1]
      : list.firstWhere((s) => s.updatedAt > 0).sessionId;
  stdout.writeln('session $target\n');

  final stream = api.follow(buildFollowRequest(
    SessionAddress.session(target),
    maxMessages: 200,
  ));
  final samples = <String, Map<String, Object?>>{};
  final counts = <String, int>{};
  await for (final item in stream.items.timeout(
    const Duration(seconds: 12),
    onTimeout: (sink) => sink.close(),
  )) {
    final frame = SessionFollowFrame.fromJson(item);
    if (frame is SessionEventFrame) {
      final event = frame.event;
      counts[event.type] = (counts[event.type] ?? 0) + 1;
      samples.putIfAbsent(
        event.type,
        () => {'type': event.type, 'data': event.data},
      );
    } else if (frame is SessionSnapshotFrame) {
      for (final event in frame.snapshot.records) {
        counts[event.type] = (counts[event.type] ?? 0) + 1;
        samples.putIfAbsent(
          event.type,
          () => {'type': event.type, 'data': event.data},
        );
      }
    }
  }
  stream.cancel();
  await mux.close();

  stdout.writeln('event types (${samples.length}):');
  for (final entry in counts.entries) {
    stdout.writeln('  ${entry.key.padRight(28)} ${entry.value}');
  }
  stdout.writeln('\n--- one sample per type ---');
  for (final entry in samples.entries) {
    final encoded = const JsonEncoder.withIndent('  ').convert(entry.value['data']);
    stdout.writeln('\n### ${entry.key}');
    stdout.writeln(encoded.length > 1800 ? '${encoded.substring(0, 1800)}\n…' : encoded);
  }
}
