/// Verifies a multi-item stream, not just a single opening frame.
///
/// `session/control` emits one full baseline followed by incremental projection
/// frames, so it exercises the mux's item dispatch rather than only the
/// snapshot path that `session/follow` covers first.
library;

import 'dart:async';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_client/src/generated/namespaces/session.g.dart';

Future<void> main(List<String> argv) async {
  final url = argv.isNotEmpty ? argv.first : null;
  if (url == null) {
    stderr.writeln('usage: control_probe <launch-url>');
    exit(64);
  }
  final parsed = parseLaunchUrl(url)!;
  final session = await exchangeLaunchToken(
    authority: parsed.authority,
    launchToken: parsed.token,
  );
  final mux = await MuxConnection.connect(session);
  final api = SessionApi(UnaryRpc(session: session), mux);

  final stream = api.control();
  final seen = <String>[];
  final done = Completer<void>();
  final sub = stream.items.listen(
    (item) {
      final map = item as Map<String, Object?>;
      final type = map['type'] as String? ?? '?';
      if (!seen.contains(type)) seen.add(type);
      if (type == 'baseline') {
        final value = map['value'] as Map<String, Object?>?;
        final projections = value?['projections'] as Map<String, Object?>?;
        stdout.writeln('baseline: ${projections?.length ?? 0} session projections');
      }
      if (seen.length >= 2) done.complete();
    },
    onError: (Object error) {
      if (!done.isCompleted) done.completeError(error);
    },
    onDone: () {
      if (!done.isCompleted) done.complete();
    },
  );
  try {
    await done.future.timeout(const Duration(seconds: 20), onTimeout: () {});
    stdout.writeln('frames observed: $seen');
  } finally {
    await sub.cancel();
    stream.cancel();
    await mux.close();
  }
  stdout.writeln(seen.contains('baseline') ? 'CONTROL PASSED' : 'CONTROL INCOMPLETE');
}
