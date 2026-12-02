import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harness_mobile/src/app.dart';
import 'package:harness_mobile/src/platform/repositories.dart';
import 'package:direct_llm/direct_llm.dart';

import 'dart:io';

import 'package:harness_mobile/src/platform/local_file_store.dart';
import 'package:harness_mobile/src/state/direct_conversations.dart';

import 'support/fake_secret_store.dart';

final class Harness {
  Harness({String? launchUrl, DirectConfig? direct}) {
    pairings = PairingRepository(store: FakeSecretStore());
    directConfigs = DirectConfigRepository(store: FakeSecretStore());
    conversations = DirectConversationsRepository(
      store: LocalFileStore(
        directory: Directory.systemTemp.createTempSync('dsh_conv_test_'),
      ),
    );
    if (launchUrl != null) pairings.save(launchUrl);
    if (direct != null) directConfigs.save(direct);
  }

  late final PairingRepository pairings;
  late final DirectConfigRepository directConfigs;
  late final DirectConversationsRepository conversations;
}

Future<void> pumpApp(WidgetTester tester, Harness harness) async {
  await tester.pumpWidget(HarnessApp(
    pairings: harness.pairings,
    directConfigs: harness.directConfigs,
    conversations: harness.conversations,
  ));
  // The list reads real files; let that settle before asserting.
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  });
  await tester.pumpAndSettle();
}

/// Walk from the mode picker into the Harness pairing form.
Future<void> openHarnessMode(WidgetTester tester) async {
  await tester.tap(find.text('连接 Harness Host'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an unconfigured app offers both modes', (tester) async {
    await pumpApp(tester, Harness());

    // The two modes are not equivalent, so the choice is presented up front
    // rather than defaulting to one.
    expect(find.text('连接 Harness Host'), findsOneWidget);
    expect(find.text('直连模型 API'), findsOneWidget);
    expect(find.textContaining('只有对话'), findsOneWidget);
  });

  testWidgets('the Harness mode shows the pairing form', (tester) async {
    await pumpApp(tester, Harness());
    await openHarnessMode(tester);

    expect(find.text('连接 Harness'), findsOneWidget);
    // The hint exists because the three failure modes (403 / 401 / unreachable)
    // are indistinguishable to a user without it.
    expect(find.text('连不上？'), findsOneWidget);
  });

  testWidgets('pairing rejects an empty input', (tester) async {
    await pumpApp(tester, Harness());
    await openHarnessMode(tester);

    await tester.tap(find.text('连接'));
    await tester.pump();

    expect(find.textContaining('请输入'), findsOneWidget);
  });

  testWidgets('pairing explains a token-less line instead of failing silently',
      (tester) async {
    await pumpApp(tester, Harness());
    await openHarnessMode(tester);

    await tester.enterText(find.byType(TextField), 'http://192.168.1.5:3080/');
    await tester.tap(find.text('连接'));
    await tester.pump();

    // A wrong paste must not look like a network problem.
    expect(find.textContaining('地址里没有 token'), findsOneWidget);
  });

  testWidgets('a link-local IPv6 line is explained, not dialled',
      (tester) async {
    await pumpApp(tester, Harness());
    await openHarnessMode(tester);

    await tester.enterText(
      find.byType(TextField),
      'http://[fe80::1]:3080/?token=abc',
    );
    await tester.tap(find.text('连接'));
    await tester.pump();

    // Dialing it would spend 15 seconds timing out and then blame the network.
    expect(find.textContaining('链路本地'), findsOneWidget);
  });

  testWidgets('a saved direct endpoint skips the picker entirely',
      (tester) async {
    await pumpApp(
      tester,
      Harness(
        direct: const DirectConfig(
          baseUrl: 'https://api.deepseek.com',
          apiKey: 'sk-test',
          model: 'deepseek-flash',
        ),
      ),
    );

    // A user who only ever configured an endpoint should never see Host screens;
    // they land on their local conversation list.
    expect(find.text('直连对话'), findsOneWidget);
    expect(find.text('deepseek-flash'), findsWidgets);
    expect(find.text('连接 Harness Host'), findsNothing);
  });

  testWidgets('a failed restore explains itself instead of a blank form',
      (tester) async {
    final harness = Harness(launchUrl: 'http://127.0.0.1:1/?token=x');
    await tester.pumpWidget(HarnessApp(
      pairings: harness.pairings,
      directConfigs: harness.directConfigs,
      conversations: harness.conversations,
    ));
    // Restoring performs real IO/network work, which the fake clock does not
    // advance; runAsync lets it actually finish before asserting.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();

    // The Host is unreachable, so the pairing form returns with the reason
    // rather than silently dropping the user on the picker.
    expect(find.text('连接 Harness'), findsOneWidget);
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
