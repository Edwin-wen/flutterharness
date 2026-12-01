import 'dart:convert';
import 'dart:io';
import 'package:dsh_client/dsh_client.dart';

Future<void> main(List<String> a) async {
  final p = parseLaunchUrl(a.first)!;
  final s = await exchangeLaunchToken(authority: p.authority, launchToken: p.token);
  final mux = await MuxConnection.connect(s);
  final rpc = UnaryRpc(session: s);
  final value = await rpc.call('permissionPresets/catalog', const <String, Object?>{});
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(value));
  await mux.close();
  rpc.close();
}
