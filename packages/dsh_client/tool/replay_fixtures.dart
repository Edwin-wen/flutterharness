import 'dart:convert';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';

/// Replays a recorded fixture through the real decoders.
///
/// The point is not to re-test JSON parsing in the abstract, but to guarantee
/// that a frame shape captured from an actual Host still decodes. When the Host
/// changes a frame, this fails here — in CI, with no device involved — instead
/// of in a UI on a phone.
void main() {
  final dir = Directory('test/fixtures');
  if (!dir.existsSync()) {
    stdout.writeln('no fixtures directory; skipping replay');
    return;
  }
  final files = dir
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.json'))
      .toList();
  if (files.isEmpty) {
    stdout.writeln('no fixtures recorded yet; skipping replay');
    return;
  }
  for (final file in files) {
    final name = file.uri.pathSegments.last;
    final decoded = jsonDecode(file.readAsStringSync());
    switch (name.replaceAll('.json', '')) {
      case 'session_list':
        final summaries = decodeSessionList(decoded);
        stdout.writeln('$name: ${summaries.length} summaries');
      case 'session_follow_snapshot':
        final frame = SessionFollowFrame.fromJson(decoded);
        final snapshot = (frame as SessionSnapshotFrame).snapshot;
        stdout.writeln('$name: cursor=${snapshot.cursor} records=${snapshot.records.length}');
      case 'session_follow_event':
        final frame = SessionFollowFrame.fromJson(decoded);
        final event = (frame as SessionEventFrame).event;
        stdout.writeln('$name: seq=${event.seq} type=${event.type}');
      case 'session_follow_chunk':
        final frame = SessionFollowFrame.fromJson(decoded);
        stdout.writeln('$name: revision=${(frame as SessionAssistantStreamFrame).revision}');
      case 'events_ready':
        final ready = RemoteEventReady.fromJson(decoded);
        stdout.writeln('$name: clientId present=${ready.clientId.isNotEmpty}');
      default:
        stdout.writeln('$name: no replay rule, ignored');
    }
  }
}
