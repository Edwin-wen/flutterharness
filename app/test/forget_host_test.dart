import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harness_mobile/src/app.dart';
import 'package:harness_mobile/src/pages/sessions_page.dart';
import 'package:harness_mobile/src/platform/repositories.dart';
import 'package:harness_mobile/src/state/app_state.dart';

import 'support/fake_secret_store.dart';

Future<(AppState, FakeSecretStore)> buildApp() async {
  final store = FakeSecretStore(label: '测试存储');
  final pairings = PairingRepository(store: store);
  await pairings.save('http://h/?token=SECRET');
  return (AppState(pairings: pairings), store);
}

Future<void> openMenu(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.more_vert));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('forgetting the Host clears the stored credential', (tester) async {
    final (app, store) = await buildApp();

    await tester.pumpWidget(
      AppScope(
        state: app,
        child: MaterialApp(home: SessionsPage(app: app)),
      ),
    );

    await openMenu(tester);

    // The menu states how the credential is protected, so the user can judge it.
    expect(find.textContaining('测试存储'), findsOneWidget);
    await tester.tap(find.text('忘记此 Host'));
    await tester.pumpAndSettle();

    // Confirmed first: the token is printed once and cannot be recovered.
    expect(find.text('忘记此 Host？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '忘记'));
    await tester.pumpAndSettle();

    expect(store.values, isEmpty);
    // Forgetting must also drop the live connection rather than keep talking to
    // a Host the user just disowned.
    expect(app.isConnected, isFalse);
    app.dispose();
  });

  testWidgets('cancelling the dialog keeps the pairing', (tester) async {
    final (app, store) = await buildApp();

    await tester.pumpWidget(
      AppScope(
        state: app,
        child: MaterialApp(home: SessionsPage(app: app)),
      ),
    );

    await openMenu(tester);
    await tester.tap(find.text('忘记此 Host'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(store.values, isNotEmpty);
    app.dispose();
  });
}
