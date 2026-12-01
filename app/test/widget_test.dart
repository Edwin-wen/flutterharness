import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harness_mobile/src/app.dart';
import 'package:harness_mobile/src/platform/credential_store.dart';

/// A store that answers immediately and remembers nothing.
///
/// Without it a launch would read real platform storage, and the tree would
/// flip to the restore spinner mid-test.
final class EmptyStore implements CredentialStore {
  PairingRecord? record;

  @override
  String get protectionLabel => 'test';

  @override
  Future<PairingRecord?> read() async => record;

  @override
  Future<void> write(PairingRecord value) async => record = value;

  @override
  Future<void> clear() async => record = null;
}

Future<void> pumpApp(WidgetTester tester, {CredentialStore? store}) async {
  await tester.pumpWidget(HarnessApp(credentialStore: store ?? EmptyStore()));
  // The launch tries a saved pairing first; settle that before asserting.
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('unpaired app shows the pairing screen', (tester) async {
    await pumpApp(tester);

    expect(find.text('连接 Harness'), findsOneWidget);
    // The hint exists because the three failure modes (403 / 401 / unreachable)
    // are indistinguishable to a user without it.
    expect(find.text('连不上？'), findsOneWidget);
  });

  testWidgets('pairing rejects an empty input', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('连接'));
    await tester.pump();

    expect(find.textContaining('请输入'), findsOneWidget);
  });

  testWidgets('pairing explains a token-less line instead of failing silently',
      (tester) async {
    await pumpApp(tester);

    await tester.enterText(find.byType(TextField), 'http://192.168.1.5:3080/');
    await tester.tap(find.text('连接'));
    await tester.pump();

    // A wrong paste must not look like a network problem.
    expect(find.textContaining('地址里没有 token'), findsOneWidget);
  });

  testWidgets('a failed restore explains itself instead of showing a blank form',
      (tester) async {
    final store = EmptyStore()
      ..record = const PairingRecord(launchUrl: 'http://127.0.0.1:1/?token=x');
    await tester.pumpWidget(HarnessApp(credentialStore: store));
    // Restoring performs real IO/network work, which the fake clock does not
    // advance; runAsync lets it actually finish before asserting.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();

    // The Host is unreachable here, so the restore fails. The user must be told
    // why rather than being dropped on a form with no context.
    expect(find.text('连接 Harness'), findsOneWidget);
    expect(find.textContaining('：'), findsWidgets);
    expect(
      tester.widgetList<Text>(find.byType(Text)).any(
            (text) => (text.data ?? '').contains('interactions')
                || (text.data ?? '').contains('网络')
                || (text.data ?? '').contains('协议'),
          ),
      isTrue,
      reason: 'the failure reason should be visible',
    );
  });
}
