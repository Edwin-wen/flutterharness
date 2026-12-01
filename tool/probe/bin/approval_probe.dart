/// Drives one real approval round trip: trigger an escalation, answer it, and
/// confirm the turn continues. Isolates protocol correctness from the UI.
library;

import 'dart:async';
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

  // The events channel must be mounted before the prompt, or the request can
  // arrive and time out before anyone is listening.
  final events = mux.open(remoteEventStreamEndpoint, const <String, Object?>{});
  String? clientId;
  final approvals = <String>[];
  var answered = 0;
  final sub = events.items.listen((item) {
    final frame = RemoteEventFrame.decode(item);
    switch (frame) {
      case RemoteEventReadyFrame(:final ready):
        clientId = ready.clientId;
        stdout.writeln('events ready');
      case RemoteEventInvocation() when frame.isApproval:
        final request = ApprovalRequest.fromEvent(frame);
        stdout.writeln('APPROVAL #${approvals.length + 1} ${request.toolName}: ${request.reason}');
        approvals.add(frame.eventId);
        // A single user action can trigger several escalations as the model
        // retries; answer each one so the turn can finish.
        unawaited(_answer(rpc, () => clientId, frame.eventId).then((_) => answered++));
      default:
        break;
    }
  });

  final created = await api.create(const <String, Object?>{});
  final id = (created! as Map<String, Object?>)['sessionId']! as String;
  stdout.writeln('session $id');

  final follow = api.follow(buildFollowRequest(SessionAddress.session(id)));
  var finished = false;
  final done = Completer<void>();
  final followSub = follow.items.listen((item) {
    final frame = SessionFollowFrame.fromJson(item);
    if (frame is SessionEventFrame && frame.event.type == 'turn/end') {
      finished = true;
      if (!done.isCompleted) done.complete();
    }
  });

  await rpc.call('session/prompt', <String, Object?>{
    'request': <String, Object?>{
      'requestId': 'approval-probe-${DateTime.now().microsecondsSinceEpoch}',
      'sessionId': id,
      'mode': 'queue',
      'content': [
        {
          'type': 'text',
          'text': 'Use bash to write the text hello into /Users/edwin/Desktop/dsh_probe.txt. '
              'Request wider sandbox permissions if needed.',
        },
      ],
    },
  });
  stdout.writeln('prompt sent; waiting for approval…');

  await done.future.timeout(const Duration(seconds: 150), onTimeout: () {});
  stdout.writeln('approvals seen=$approvals length answered=$answered');
  stdout.writeln(finished ? 'TURN COMPLETED AFTER APPROVAL' : 'NO TURN END');
  await followSub.cancel();
  follow.cancel();
  await sub.cancel();
  events.cancel();
  await mux.close();
  rpc.close();
}

/// Answer one approval; used for every request so the turn can progress.
Future<void> _answer(UnaryRpc rpc, String? Function() clientId, String eventId) async {
  final id = clientId();
  if (id == null) return;
  try {
    await rpc.call(
      remoteEventResultEndpoint,
      buildEventResultArgs(
        clientId: id,
        eventId: eventId,
        reply: const RemoteEventReply.result('allowed-once'),
      ),
    );
    stdout.writeln('  answered $eventId');
  } on DshException catch (error) {
    stderr.writeln('  reply failed: $error');
  }
}
