import 'dart:io';
import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_client/generated.dart';

Future<void> main(List<String> argv) async {
  final parsed = parseLaunchUrl(argv.first)!;
  final session = await exchangeLaunchToken(
      authority: parsed.authority, launchToken: parsed.token);
  final mux = await MuxConnection.connect(session);
  final api = SessionApi(UnaryRpc(session: session), mux);
  final list = decodeSessionList(await api.list(const <String, Object?>{}));
  final id = list.first.sessionId;

  final stream = api.follow(buildFollowRequest(
      SessionAddress.session(id), maxMessages: 60));
  final keys = <String, Set<String>>{};
  final callIdsFromMessage = <String>{};
  final callIdsFromEvent = <String>{};
  await for (final item in stream.items.timeout(
      const Duration(seconds: 10), onTimeout: (s) => s.close())) {
    final frame = SessionFollowFrame.fromJson(item);
    final events = switch (frame) {
      SessionSnapshotFrame(:final snapshot) => snapshot.records,
      SessionEventFrame(:final event) => [event],
      _ => <SessionWireEvent>[],
    };
    for (final e in events) {
      keys.putIfAbsent(e.type, () => <String>{}).addAll(e.data.keys);
      if (e.type == 'tool/call') {
        callIdsFromEvent.add('${e.data['callId']}');
      }
      if (e.type == 'assistant/message') {
        final msg = e.data['message'];
        if (msg is Map) {
          final content = msg['content'];
          if (content is List) {
            for (final block in content) {
              if (block is Map && block['type'] == 'tool-call') {
                callIdsFromMessage.add('${block['id']}');
              }
            }
          }
        }
      }
    }
  }
  stream.cancel();
  await mux.close();
  for (final entry in keys.entries) {
    stdout.writeln('${entry.key}: ${entry.value.toList()..sort()}');
  }
  stdout.writeln('\ntool/call ids: ${callIdsFromEvent.length}');
  stdout.writeln('assistant block ids: ${callIdsFromMessage.length}');
  stdout.writeln('shared: ${callIdsFromEvent.intersection(callIdsFromMessage).length}');
}
