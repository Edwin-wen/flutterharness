import 'package:flutter_test/flutter_test.dart';
import 'package:harness_mobile/src/app.dart';

void main() {
  testWidgets('pairing screen renders its single input', (tester) async {
    await tester.pumpWidget(const HarnessApp());

    // The M0 screen asks for one thing: the launch URL.
    expect(find.text('Connect to Host'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
  });
}
