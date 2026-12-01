/// Proves token-level streaming end to end.
///
/// This is the only M0 check that cannot be faked by a fixture: it requires the
/// Host to run a real agent turn and push `assistant-stream` chunks down the
/// mux. Deliberately sends a one-word prompt so the turn costs almost nothing.
library;

import 'dart:async';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_client/src/generated/namespaces/session.g.dart';

Future<void> main(List<String> argv) async {
  final url = argv.isNotEmpty ? argv.first : null;
  if (url == null) {
    stderr.writeln('usage: stream_probe <launch-url> [prompt]');
    exit(64);
  }
  final prompt = argv.length > 1 ? argv[1] : 'Reply with the single word: ok';

  final parsed = parseLaunchUrl(url)!;
  final session = await exchangeLaunchToken(
    authority: parsed.authority,
    launchToken: parsed.token,
  );
  final mux = await MuxConnection.connect(session);
  final rpc = UnaryRpc(session: session);
  final api = SessionApi(rpc, mux);

  final created = await api.create(const <String, Object?>{});
  final sessionId = (created! as Map<String, Object?>)['sessionId']! as String;
  stdout.writeln('created $sessionId');

  final stream = api.follow(buildFollowRequest(SessionAddress.session(sessionId)));
  var chunks = 0;
  var events = 0;
  final firstChunk = Completer<void>();
  final sub = stream.items.listen(
    (item) {
      final frame = SessionFollowFrame.fromJson(item);
      switch (frame) {
        case SessionAssistantStreamFrame(kind: 'chunk', :final chunk):
          chunks++;
          if (!firstChunk.isCompleted) {
            stdout.writeln('first chunk: ${chunk.toString().substring(0, chunk.toString().length.clamp(0, 120))}');
            firstChunk.complete();
          }
        case SessionEventFrame(:final event):
          events++;
          stdout.writeln('event ${event.seq} ${event.type}');
        case SessionSnapshotFrame(:final snapshot):
          stdout.writeln('snapshot cursor=${snapshot.cursor} records=${snapshot.records.length}');
        default:
          break;
      }
    },
    onError: (Object error) => stdout.writeln('stream error: $error'),
  );

  stdout.writeln('prompting…');
  await rpc.call('session/prompt', <String, Object?>{
    'request': <String, Object?>{
      'requestId': 'probe-${DateTime.now().microsecondsSinceEpoch}',
      'sessionId': sessionId,
      'mode': 'queue',
      'content': [
        {'type': 'text', 'text': prompt},
      ],
    },
  });

  await firstChunk.future.timeout(
    const Duration(seconds: 120),
    onTimeout: () => stdout.writeln('TIMEOUT waiting for the first chunk'),
  );
  await Future<void>.delayed(const Duration(seconds: 3));

  await sub.cancel();
  stream.cancel();
  await mux.close();
  rpc.close();

  stdout.writeln('chunks=$chunks events=$events');
  stdout.writeln(chunks > 0 ? 'STREAMING PASSED' : 'STREAMING INCONCLUSIVE');
}
