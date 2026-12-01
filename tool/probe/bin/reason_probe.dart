import 'dart:io';
import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_client/generated.dart';

Future<void> main(List<String> a) async {
  final p = parseLaunchUrl(a.first)!;
  final s = await exchangeLaunchToken(authority: p.authority, launchToken: p.token);
  final mux = await MuxConnection.connect(s);
  final api = SessionApi(UnaryRpc(session: s), mux);
  final list = decodeSessionList(await api.list(const <String, Object?>{}));
  final reasons = <String>{};
  for (final summary in list.take(6)) {
    final st = api.follow(buildFollowRequest(
        SessionAddress.session(summary.sessionId), maxMessages: 200));
    await for (final item in st.items.timeout(
        const Duration(seconds: 6), onTimeout: (x) => x.close())) {
      final f = SessionFollowFrame.fromJson(item);
      final evs = switch (f) {
        SessionSnapshotFrame(:final snapshot) => snapshot.records,
        SessionEventFrame(:final event) => [event],
        _ => <SessionWireEvent>[],
      };
      for (final e in evs) {
        if (e.type == 'turn/end') reasons.add('${e.data['reason']}');
      }
    }
    st.cancel();
  }
  await mux.close();
  for (final r in reasons) stdout.writeln(r);
}
