import 'dart:async';
import 'dart:io';
import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_client/generated.dart';

Future<void> main(List<String> a) async {
  final p = parseLaunchUrl(a.first)!;
  final s = await exchangeLaunchToken(authority: p.authority, launchToken: p.token);
  final mux = await MuxConnection.connect(s);
  final api = SessionApi(UnaryRpc(session: s), mux);
  final list = decodeSessionList(await api.list(const <String, Object?>{}));
  final id = list.first.sessionId;
  final st = api.follow(buildFollowRequest(SessionAddress.session(id), maxMessages: 400));
  await for (final item in st.items.timeout(const Duration(seconds: 8), onTimeout: (x) => x.close())) {
    final f = SessionFollowFrame.fromJson(item);
    final evs = switch (f) {
      SessionSnapshotFrame(:final snapshot) => snapshot.records,
      SessionEventFrame(:final event) => [event],
      _ => <SessionWireEvent>[],
    };
    for (final e in evs) {
      if (e.type == 'session/title') {
        stdout.writeln('title event data keys=${e.data.keys} data=${e.data}');
      }
    }
  }
  st.cancel();
  await mux.close();
}
