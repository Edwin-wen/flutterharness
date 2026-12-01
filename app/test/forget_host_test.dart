import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harness_mobile/src/app.dart';
import 'package:harness_mobile/src/pages/sessions_page.dart';
import 'package:harness_mobile/src/platform/credential_store.dart';
import 'package:harness_mobile/src/state/app_state.dart';

final class RecordingStore implements CredentialStore {
  PairingRecord? record;
  int clears = 0;

  @override
  String get protectionLabel => '测试存储';

  @override
  Future<PairingRecord?> read() async => record;

  @override
  Future<void> write(PairingRecord value) async => record = value;

  @override
  Future<void> clear() async {
    clears++;
    record = null;
  }
}

void main() {
  testWidgets('forgetting the Host clears the stored credential', (tester) async {
    final store = RecordingStore()
      ..record = const PairingRecord(launchUrl: 'http://h/?token=SECRET');
    final app = AppState(store: store);

    await tester.pumpWidget(
      AppScope(
        state: app,
        child: MaterialApp(home: SessionsPage(app: app)),
      ),
    );

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();

    // The menu states how the credential is protected, so the user can judge it.
    expect(find.textContaining('测试存储'), findsOneWidget);
    await tester.tap(find.text('忘记此 Host'));
    await tester.pumpAndSettle();

    // Confirmed first: the token is printed once and cannot be recovered.
    expect(find.text('忘记此 Host？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '忘记'));
    await tester.pumpAndSettle();

    expect(store.clears, 1);
    expect(store.record, isNull);
    // Forgetting must also drop the live connection rather than keep talking to
    // a Host the user just disowned.
    expect(app.isConnected, isFalse);
    app.dispose();
  });

  testWidgets('cancelling the dialog keeps the pairing', (tester) async {
    final store = RecordingStore()
      ..record = const PairingRecord(launchUrl: 'http://h/?token=SECRET');
    final app = AppState(store: store);

    await tester.pumpWidget(
      AppScope(
        state: app,
        child: MaterialApp(home: SessionsPage(app: app)),
      ),
    );

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('忘记此 Host'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(store.clears, 0);
    expect(store.record, isNotNull);
    app.dispose();
  });
}
