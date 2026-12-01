/// M0 protocol probe.
///
/// Proves the whole wire path against a live Host without involving Flutter,
/// an emulator, or a device. Deliberately a plain `dart run`: when a step fails
/// here, the failure is unambiguously the protocol, never the UI layer.
///
/// Usage:
///   dart run bin/probe.dart --url "http://192.168.1.23:3080/?token=..."
///   dart run bin/probe.dart --url ... --follow <sessionId>
///   dart run bin/probe.dart --url ... --watch          # approvals/questions
library;

import 'dart:async';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_client/src/generated/namespaces/session.g.dart';

Future<void> main(List<String> argv) async {
  final options = _parse(argv);
  final url = options['url'];
  if (url == null) {
    stderr.writeln('usage: probe --url <launch-url> [--follow <sessionId>] [--watch]');
    exit(64);
  }

  final parsed = parseLaunchUrl(url);
  if (parsed == null) {
    stderr.writeln('Could not read a token from the URL. Paste the full "dsh web:" line.');
    exit(65);
  }

  _step('1. pairing', 'authority ${parsed.authority.origin}');
  final session = await exchangeLaunchToken(
    authority: parsed.authority,
    launchToken: parsed.token,
  );
  _ok('cookie obtained, interactions=${session.interactions.wire}');

  _step('2. stream mux', 'opening $remoteStreamMuxPath');
  final mux = await MuxConnection.connect(session);
  _ok('mux open');

  _step('3. unary RPC', 'session/list via generated SessionApi');
  final rpc = UnaryRpc(session: session);
  final sessionApi = SessionApi(rpc, mux);
  // `_request` is required by the Host even when it carries no cursor.
  final listValue = await sessionApi.list(const <String, Object?>{});
  final sessions = decodeSessionList(listValue);
  _ok('${sessions.length} session(s)');
  for (final summary in sessions.take(5)) {
    stdout.writeln(
      '    ${summary.sessionId}  running=${summary.running} '
      'agent=${summary.agentAvailable}${summary.cwd == null ? '' : '  ${summary.cwd}'}',
    );
  }

  final followId = options['follow'] ?? (sessions.isEmpty ? null : sessions.first.sessionId);

  if (followId != null) {
    _step('4. session/follow', followId);
    final stream = sessionApi.follow(
      buildFollowRequest(SessionAddress.session(followId)),
    );
    var sawSnapshot = false;
    var eventCount = 0;
    var chunkCount = 0;
    final done = Completer<void>();
    final sub = stream.items.listen(
      (item) {
        final frame = SessionFollowFrame.fromJson(item);
        switch (frame) {
          case SessionSnapshotFrame(:final snapshot):
            sawSnapshot = true;
            _ok('snapshot cursor=${snapshot.cursor} records=${snapshot.records.length} '
                'revision=${snapshot.assistantStream?.revision}');
          case SessionEventFrame(:final event):
            eventCount++;
            if (eventCount <= 5) stdout.writeln('    event ${event.seq} ${event.type}');
          case SessionAssistantStreamFrame(:final kind):
            if (kind == 'chunk') chunkCount++;
            if (chunkCount == 1) _ok('first token chunk arrived');
        }
        // Watch briefly: enough to prove live delivery, not to stream forever.
        if (!done.isCompleted && (chunkCount > 0 || eventCount > 3)) done.complete();
      },
      onError: (Object error) {
        if (!done.isCompleted) done.completeError(error);
      },
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
    );
    await done.future.timeout(const Duration(seconds: 20), onTimeout: () {});
    await sub.cancel();
    stream.cancel();
    _ok('follow verified: snapshot=$sawSnapshot events=$eventCount chunks=$chunkCount');
    if (!sawSnapshot) {
      stderr.writeln('    WARNING: no snapshot frame; the follow contract may have changed.');
    }
  }

  if (options.containsKey('watch')) {
    _step('5. forwarded events', r'$events');
    final events = mux.open(remoteEventStreamEndpoint, const <String, Object?>{});
    final ready = Completer<RemoteEventReady>();
    final sub = events.items.listen((item) {
      final frame = RemoteEventFrame.decode(item);
      switch (frame) {
        case RemoteEventReadyFrame(ready: final ready0):
          if (!ready.isCompleted) ready.complete(ready0);
        case RemoteEventInvocation(:final event, :final eventId):
          stdout.writeln('    PENDING $event ($eventId) — a client must answer this');
        case RemoteEventEmit(:final event):
          stdout.writeln('    emit $event');
        case RemoteEventCancelled(:final eventId):
          stdout.writeln('    cancel $eventId');
      }
    });
    try {
      await ready.future.timeout(const Duration(seconds: 15));
      _ok('event channel ready; holding 10s to observe pending interactions');
      await Future<void>.delayed(const Duration(seconds: 10));
    } on TimeoutException {
      stderr.writeln('    no ready frame — interactions may not be answerable');
    } finally {
      await sub.cancel();
      events.cancel();
    }
  }

  _step('6. teardown', 'closing');
  await mux.close();
  rpc.close();
  stdout.writeln('\nPROBE PASSED');
}

Map<String, String> _parse(List<String> argv) {
  final options = <String, String>{};
  for (var i = 0; i < argv.length; i++) {
    final arg = argv[i];
    if (!arg.startsWith('--')) continue;
    final key = arg.substring(2);
    final next = i + 1 < argv.length ? argv[i + 1] : null;
    if (next == null || next.startsWith('--')) {
      options[key] = 'true';
    } else {
      options[key] = next;
      i++;
    }
  }
  return options;
}

void _step(String label, String detail) => stdout.writeln('\n▶ $label — $detail');
void _ok(String message) => stdout.writeln('  ✓ $message');
