import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harness_mobile/src/app.dart';

void main() {
  testWidgets('unpaired app shows the pairing screen', (tester) async {
    await tester.pumpWidget(const HarnessApp());

    expect(find.text('连接 Harness'), findsOneWidget);
    // The hint exists because the three failure modes (403 / 401 / unreachable)
    // are indistinguishable to a user without it.
    expect(find.text('连不上？'), findsOneWidget);
  });

  testWidgets('pairing rejects an empty or token-less input', (tester) async {
    await tester.pumpWidget(const HarnessApp());

    await tester.tap(find.text('连接'));
    await tester.pump();

    expect(find.textContaining('请输入'), findsOneWidget);
  });

  testWidgets('pairing explains a token-less line instead of failing silently',
      (tester) async {
    await tester.pumpWidget(const HarnessApp());

    await tester.enterText(find.byType(TextField), 'http://192.168.1.5:3080/');
    await tester.tap(find.text('连接'));
    await tester.pump();

    // A wrong paste must not look like a network problem.
    expect(find.textContaining('地址里没有 token'), findsOneWidget);
  });
}
