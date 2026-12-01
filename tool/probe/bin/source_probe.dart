import 'dart:convert';
import 'dart:io';
import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_client/generated.dart';

Future<void> main(List<String> a) async {
  final p = parseLaunchUrl(a.first)!;
  final s = await exchangeLaunchToken(authority: p.authority, launchToken: p.token);
  final mux = await MuxConnection.connect(s);
  final api = SessionApi(UnaryRpc(session: s), mux);
  final list = decodeSessionList(await api.list(const <String, Object?>{}));
  final seen = <String>{};
  for (final summary in list.take(4)) {
    final st = api.follow(buildFollowRequest(
        SessionAddress.session(summary.sessionId), maxMessages: 120));
    await for (final item in st.items.timeout(
        const Duration(seconds: 6), onTimeout: (x) => x.close())) {
      final f = SessionFollowFrame.fromJson(item);
      final evs = switch (f) {
        SessionSnapshotFrame(:final snapshot) => snapshot.records,
        SessionEventFrame(:final event) => [event],
        _ => <SessionWireEvent>[],
      };
      for (final e in evs) {
        if (e.type != 'user/message') continue;
        final src = e.data['source'];
        final key = jsonEncode(src);
        if (!seen.add(key)) continue;
        final text = (e.data['content'] as List?)
                ?.whereType<Map>()
                .map((b) => b['text'])
                .whereType<String>()
                .join(' ')
                .replaceAll('\n', ' ') ??
            '';
        stdout.writeln('source=$key');
        stdout.writeln('  text=${text.length > 90 ? '${text.substring(0, 90)}…' : text}');
      }
    }
    st.cancel();
  }
  await mux.close();
}
