/// Sends a real image prompt and reports whether the Host accepts it.
///
/// The Host verifies the declared media type against the decoded bytes and
/// applies its own size limits, so this is the only way to prove an attachment
/// path works before wiring a picker.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_client/generated.dart';

Future<void> main(List<String> argv) async {
  final url = argv.isNotEmpty ? argv.first : null;
  final imagePath = argv.length > 1 ? argv[1] : '/tmp/probe.png';
  if (url == null) {
    stderr.writeln('usage: image_probe <launch-url> [image-path]');
    exit(64);
  }
  final bytes = File(imagePath).readAsBytesSync();
  final parsed = parseLaunchUrl(url)!;
  final session = await exchangeLaunchToken(
      authority: parsed.authority, launchToken: parsed.token);
  final mux = await MuxConnection.connect(session);
  final rpc = UnaryRpc(session: session);
  final api = SessionApi(rpc, mux);

  final created = await api.create(const <String, Object?>{});
  final id = (created! as Map<String, Object?>)['sessionId']! as String;
  stdout.writeln('session $id, image ${bytes.length} bytes');

  final follow = api.follow(buildFollowRequest(SessionAddress.session(id)));
  var accepted = false;
  final done = Completer<void>();
  final sub = follow.items.listen((item) {
    final frame = SessionFollowFrame.fromJson(item);
    if (frame is SessionEventFrame && frame.event.type == 'turn/end') {
      accepted = true;
      if (!done.isCompleted) done.complete();
    }
  });

  try {
    await rpc.call('session/prompt', <String, Object?>{
      'request': <String, Object?>{
        'requestId': 'image-probe-${DateTime.now().microsecondsSinceEpoch}',
        'sessionId': id,
        'mode': 'queue',
        'content': [
          {'type': 'text', 'text': 'What colour is this image? Answer in one word.'},
          {
            'type': 'image',
            'mediaType': 'image/png',
            'data': base64Encode(bytes),
            'name': 'probe.png',
          },
        ],
      },
    });
    stdout.writeln('prompt accepted');
  } on DshException catch (error) {
    stderr.writeln('PROMPT REJECTED: $error');
    await sub.cancel();
    follow.cancel();
    await mux.close();
    exit(1);
  }

  await done.future.timeout(const Duration(seconds: 120), onTimeout: () {});
  await sub.cancel();
  follow.cancel();
  await mux.close();
  rpc.close();
  stdout.writeln(accepted ? 'IMAGE TURN COMPLETED' : 'NO TURN END');
}
