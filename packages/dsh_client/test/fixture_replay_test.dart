import 'dart:convert';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';
import 'package:test/test.dart';

/// Replays frames recorded from a live Host (0.2.2-rc.5).
///
/// These matter more than hand-written literals: a hand-written frame encodes
/// what we *think* the Host sends, while these encode what it actually sent. A
/// Host upgrade that changes a frame breaks this test in CI, with no device.
void main() {
  Map<String, Object?> load(String name) {
    final file = File('test/fixtures/$name.json');
    if (!file.existsSync()) {
      fail('fixture test/fixtures/$name.json is missing; re-record it');
    }
    return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  }

  test('session/list from the live Host decodes', () {
    final summaries = decodeSessionList(load('session_list'));
    expect(summaries, isNotEmpty);
    final first = summaries.first;
    expect(first.sessionId, isNotEmpty);
    // These two are independent facts the UI must not conflate.
    expect(first.running, isA<bool>());
    expect(first.agentAvailable, isA<bool>());
  });

  test('follow snapshot from the live Host decodes', () {
    final frame = SessionFollowFrame.fromJson(load('session_follow_snapshot'));
    final snapshot = (frame as SessionSnapshotFrame).snapshot;
    expect(snapshot.cursor, isA<int>());
    expect(snapshot.header.id, isNotEmpty);
    expect(snapshot.records, isNotEmpty);
    // The opening snapshot must carry a cursor or gap detection is impossible.
    expect(snapshot.cursor, greaterThanOrEqualTo(0));
  });

  test('durable event frame from the live Host decodes', () {
    final frame = SessionFollowFrame.fromJson(load('session_follow_event'));
    final event = (frame as SessionEventFrame).event;
    expect(event.type, isNotEmpty);
    expect(event.seq, greaterThan(0));
  });

  test('assistant chunk frame from the live Host decodes', () {
    final frame = SessionFollowFrame.fromJson(load('session_follow_chunk'));
    final chunk = frame as SessionAssistantStreamFrame;
    expect(chunk.kind, 'chunk');
    expect(chunk.index, isNotNull);
    expect(chunk.revision, greaterThanOrEqualTo(0));
  });

  test('events ready frame from the live Host decodes', () {
    final ready = RemoteEventReady.fromJson(load('events_ready'));
    expect(ready.clientId, isNotEmpty);
  });

  test('every recorded fixture has redacted its volatile identities', () {
    for (final name in [
      'session_list',
      'session_follow_snapshot',
      'session_follow_event',
      'session_follow_chunk',
      'events_ready',
    ]) {
      final text = File('test/fixtures/$name.json').readAsStringSync();
      // A real user path or token must never enter the repository.
      expect(text, isNot(contains('/Users/')), reason: '$name leaks a path');
      expect(text.toLowerCase(), isNot(contains('token=')), reason: '$name leaks a token');
    }
  });
}
