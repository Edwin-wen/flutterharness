import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harness_mobile/src/state/app_state.dart';
import 'package:harness_mobile/src/widgets/interaction_cards.dart';

/// Drives the interaction cards directly.
///
/// Blind coordinate taps on an emulator prove nothing about wiring: the content
/// under the finger moves as the agent streams. Pumping the widget and tapping
/// by finder is deterministic, and it is the part that can actually regress —
/// the wire protocol is covered separately by the CLI approval probe.
PendingApproval approvalRequest({
  String eventId = 'e1',
  String toolName = 'bash',
  String reason = 'escalate sandbox to danger-full-access',
}) =>
    PendingApproval(
      eventId: eventId,
      agentId: 'session-1',
      request: ApprovalRequest(toolName: toolName, reason: reason),
    );

PendingQuestion questionRequest({
  List<QuestionItem>? questions,
  bool timed = true,
}) =>
    PendingQuestion(
      eventId: 'q1',
      agentId: 'session-1',
      question: UserQuestion(
        timed: timed,
        questions: questions ??
            const [
              QuestionItem(
                id: 'q1',
                question: '用哪个方案？',
                options: [
                  QuestionOption(label: 'A'),
                  QuestionOption(label: 'B'),
                ],
              ),
            ],
      ),
    );

void main() {
  group('ApprovalCard', () {
    testWidgets('shows the tool and the Host reason', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ApprovalCard(
            approval: approvalRequest(),
            onDecide: (_) {},
            onDecline: () {},
          ),
        ),
      ));
      expect(find.text('需要授权'), findsOneWidget);
      expect(find.text('bash'), findsOneWidget);
      // The reason is the only thing that tells the user what they are approving.
      expect(
        find.textContaining('danger-full-access'),
        findsOneWidget,
      );
    });

    testWidgets('允许一次 reports allowedOnce', (tester) async {
      ApprovalOutcome? outcome;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ApprovalCard(
            approval: approvalRequest(),
            onDecide: (value) => outcome = value,
            onDecline: () {},
          ),
        ),
      ));
      await tester.tap(find.text('允许一次'));
      await tester.pump();
      expect(outcome, ApprovalOutcome.allowedOnce);
    });

    testWidgets('拒绝 reports rejected', (tester) async {
      ApprovalOutcome? outcome;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ApprovalCard(
            approval: approvalRequest(),
            onDecide: (value) => outcome = value,
            onDecline: () {},
          ),
        ),
      ));
      await tester.tap(find.text('拒绝'));
      await tester.pump();
      expect(outcome, ApprovalOutcome.rejected);
    });

    testWidgets('a queue shows its position and the remaining count',
        (tester) async {
      // A single user action can trigger several escalations; without a counter
      // the user answers one and is surprised by the next.
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ApprovalCard(
            approval: approvalRequest(),
            position: 1,
            total: 3,
            onDecide: (_) {},
            onDecline: () {},
          ),
        ),
      ));
      expect(find.text('需要授权（1 / 3）'), findsOneWidget);
      expect(find.text('答完这个还有 2 个'), findsOneWidget);
    });

    testWidgets('a long reason does not displace the actions', (tester) async {
      final longReason = List.filled(40, 'escalate sandbox to danger-full-access:').join(' ');
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const Spacer(),
              ApprovalCard(
                approval: approvalRequest(reason: longReason),
                onDecide: (_) {},
                onDecline: () {},
              ),
            ],
          ),
        ),
      ));
      // The buttons must remain tappable at a bounded height; a thumb that
      // reaches them must not be thrown off by a verbose justification.
      final allow = find.text('允许一次');
      expect(allow, findsOneWidget);
      final size = tester.getSize(find.byType(ApprovalCard));
      expect(size.height, lessThan(400));
    });

    testWidgets('交给其他端 hands the request back', (tester) async {
      var declined = false;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ApprovalCard(
            approval: approvalRequest(),
            onDecide: (_) {},
            onDecline: () => declined = true,
          ),
        ),
      ));
      await tester.tap(find.text('交给其他端'));
      await tester.pump();
      expect(declined, isTrue);
    });
  });

  group('QuestionCard', () {
    testWidgets('cannot submit before an answer exists', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: QuestionCard(
            pending: questionRequest(),
            onAnswer: (_) {},
            onDecline: () {},
          ),
        ),
      ));
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '提交'),
      );
      // Submitting nothing would stall the Host on an unusable answer.
      expect(button.onPressed, isNull);
    });

    testWidgets('submits the selected option', (tester) async {
      List<QuestionAnswer>? answers;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: QuestionCard(
            pending: questionRequest(),
            onAnswer: (value) => answers = value,
            onDecline: () {},
          ),
        ),
      ));
      await tester.tap(find.text('A'));
      await tester.pump();
      await tester.tap(find.text('提交'));
      await tester.pump();

      expect(answers, isNotNull);
      expect(answers!.single.id, 'q1');
      expect(answers!.single.selected, ['A']);
    });

    testWidgets('a single-select question replaces the previous choice',
        (tester) async {
      List<QuestionAnswer>? answers;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: QuestionCard(
            pending: questionRequest(),
            onAnswer: (value) => answers = value,
            onDecline: () {},
          ),
        ),
      ));
      await tester.tap(find.text('A'));
      await tester.pump();
      await tester.tap(find.text('B'));
      await tester.pump();
      await tester.tap(find.text('提交'));
      await tester.pump();
      expect(answers!.single.selected, ['B']);
    });

    testWidgets('a free-text question accepts a typed answer', (tester) async {
      List<QuestionAnswer>? answers;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: QuestionCard(
            pending: questionRequest(
              questions: const [
                QuestionItem(id: 'free', question: 'describe the failure'),
              ],
            ),
            onAnswer: (value) => answers = value,
            onDecline: () {},
          ),
        ),
      ));
      await tester.enterText(find.byType(TextField), 'build broke');
      await tester.pump();
      await tester.tap(find.text('提交'));
      await tester.pump();
      expect(answers!.single.custom, 'build broke');
    });

    testWidgets('an unknown intent still renders its options', (tester) async {
      // A Host that adds an intent must not break an older client.
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: QuestionCard(
            pending: questionRequest(
              questions: const [
                QuestionItem(
                  id: 'x',
                  question: 'which?',
                  intent: QuestionIntent(kind: 'brand-new-intent'),
                  options: [QuestionOption(label: 'one')],
                ),
              ],
            ),
            onAnswer: (_) {},
            onDecline: () {},
          ),
        ),
      ));
      expect(find.text('one'), findsOneWidget);
    });
  });
}
