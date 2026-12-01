/// Captures live wire frames into replayable fixtures.
///
/// Redaction policy: ids, paths and message text are replaced with stable
/// placeholders, but field names, nesting and value types are preserved. Replay
/// therefore tests decoding, not content — which is exactly what breaks when the
/// Host changes a frame.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_client/src/generated/namespaces/session.g.dart';

Future<void> main(List<String> argv) async {
  final url = argv.isNotEmpty ? argv.first : null;
  final outDir = argv.length > 1 ? argv[1] : 'packages/dsh_client/test/fixtures';
  if (url == null) {
    stderr.writeln('usage: record_fixtures <launch-url> [out-dir]');
    exit(64);
  }
  Directory(outDir).createSync(recursive: true);

  final parsed = parseLaunchUrl(url)!;
  final session = await exchangeLaunchToken(
    authority: parsed.authority,
    launchToken: parsed.token,
  );
  final mux = await MuxConnection.connect(session);
  final rpc = UnaryRpc(session: session);
  final api = SessionApi(rpc, mux);

  // 1. session/list
  final list = await api.list(const <String, Object?>{});
  _write(outDir, 'session_list', _redact(list));

  // 2. follow a brand-new session so frame shapes are predictable
  final created = await api.create(const <String, Object?>{});
  final sessionId = (created! as Map<String, Object?>)['sessionId']! as String;
  final stream = api.follow(buildFollowRequest(SessionAddress.session(sessionId)));

  var savedSnapshot = false;
  var savedEvent = false;
  var savedChunk = false;
  final gotChunk = Completer<void>();
  final sub = stream.items.listen((item) {
    final raw = _redact(item);
    final frame = SessionFollowFrame.fromJson(item);
    switch (frame) {
      case SessionSnapshotFrame():
        if (!savedSnapshot) {
          _write(outDir, 'session_follow_snapshot', raw);
          savedSnapshot = true;
        }
      case SessionEventFrame():
        if (!savedEvent) {
          _write(outDir, 'session_follow_event', raw);
          savedEvent = true;
        }
      case SessionAssistantStreamFrame(kind: 'chunk'):
        if (!savedChunk) {
          _write(outDir, 'session_follow_chunk', raw);
          savedChunk = true;
          if (!gotChunk.isCompleted) gotChunk.complete();
        }
      default:
        break;
    }
  });

  await rpc.call('session/prompt', <String, Object?>{
    'request': <String, Object?>{
      'requestId': 'record-${DateTime.now().microsecondsSinceEpoch}',
      'sessionId': sessionId,
      'mode': 'queue',
      'content': [
        {'type': 'text', 'text': 'Say exactly: hello'},
      ],
    },
  });
  await gotChunk.future.timeout(const Duration(seconds: 120), onTimeout: () {});
  await Future<void>.delayed(const Duration(seconds: 2));
  await sub.cancel();
  stream.cancel();

  // 3. $events ready frame
  final events = mux.open(remoteEventStreamEndpoint, const <String, Object?>{});
  final ready = Completer<void>();
  final eventsSub = events.items.listen((item) {
    if (item is Map<String, Object?> && item['type'] == 'ready') {
      _write(outDir, 'events_ready', _redact(item));
      if (!ready.isCompleted) ready.complete();
    }
  });
  await ready.future.timeout(const Duration(seconds: 20), onTimeout: () {});
  await eventsSub.cancel();
  events.cancel();

  await mux.close();
  rpc.close();
  stdout.writeln('recorded into $outDir');
}

void _write(String dir, String name, Object? value) {
  final file = File('$dir/$name.json');
  file.writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(value),
  );
  stdout.writeln('  wrote ${file.path}');
}

/// Replace volatile values while keeping every key and the value's shape.
Object? _redact(Object? value) {
  if (value is Map) {
    final out = <String, Object?>{};
    for (final entry in value.entries) {
      final key = entry.key as String;
      out[key] = _redactValue(key, entry.value);
    }
    return out;
  }
  if (value is List) return value.map(_redact).toList();
  return value;
}

Object? _redactValue(String key, Object? value) {
  // Identities and timestamps change every run; content does not matter for
  // decoding, so both are replaced but keep their JSON type.
  const idKeys = <String>{
    'sessionId', 'id', 'requestId', 'rpcId', 'clientId', 'eventId', 'agentId',
    'parentSessionId', 'childSessionId', 'callId', 'attemptId', 'cursor',
  };
  const pathKeys = <String>{'cwd', 'home', 'path'};
  const timeKeys = <String>{'time', 'createdAt', 'updatedAt'};
  const textKeys = <String>{'text', 'title', 'snippet', 'question', 'reason'};

  if (key.toLowerCase().contains('token') || key.toLowerCase().contains('secret')) {
    return '<redacted>';
  }
  if (idKeys.contains(key) && value is String) return 'id-placeholder';
  if (idKeys.contains(key) && value is int) return 0;
  final lowerKey = key.toLowerCase();
  final looksLikePath = pathKeys.contains(key)
      || lowerKey.endsWith('directory')
      || lowerKey.endsWith('dir')
      || lowerKey.endsWith('path');
  if (looksLikePath && value is String) return '/placeholder/path';
  if (timeKeys.contains(key) && value is int) return 1730000000000;
  if (textKeys.contains(key) && value is String) return 'placeholder text';
  return _redact(value);
}
