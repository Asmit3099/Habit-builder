import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/config.dart';
import 'package:habit_builder/logic/feedback.dart';
import 'package:habit_builder/screens/feedback_screen.dart';

void main() {
  group('rating card', () {
    final now = DateTime(2026, 12, 26);
    bool ask({DateTime? firstUse, DateTime? lastAsked, int days = 5}) => shouldAskForReview(
          now: now,
          firstUse: firstUse,
          lastAsked: lastAsked,
          daysWithTicks: days,
        );

    test('only after a week of real use', () {
      expect(ask(firstUse: DateTime(2026, 12, 19)), isTrue);
      expect(ask(firstUse: DateTime(2026, 12, 20)), isFalse);
      expect(ask(firstUse: DateTime(2026, 12, 1), days: 4), isFalse);
      expect(ask(), isFalse);
    });

    test('at most once in 30 days', () {
      final first = DateTime(2026, 10, 1);
      expect(ask(firstUse: first, lastAsked: DateTime(2026, 11, 27)), isFalse);
      expect(ask(firstUse: first, lastAsked: DateTime(2026, 11, 26)), isTrue);
    });
  });

  test('phone details are only in the email when included', () {
    final bare = composeFeedback(kind: FeedbackKind.idea, message: ' Add tags \n');
    expect(bare.subject, 'Habit Builder: Suggestion');
    expect(bare.body, 'Add tags');
    final full = composeFeedback(kind: FeedbackKind.problem, message: 'It broke', details: 'Android 15');
    expect(full.body, 'It broke\n\n---\nAndroid 15');
  });

  testWidgets('needs a message, then opens the email app with it', (tester) async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('habit_builder/native');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const MaterialApp(home: FeedbackScreen()));
    final send = find.text('Continue in email');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pump();
    expect(find.text('Write a short message first'), findsOneWidget);
    expect(calls, isEmpty);

    await tester.tap(find.text('Problem'));
    await tester.enterText(find.byType(TextField), 'The timer stopped');
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(find.text('Write a short message first'), findsNothing);
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pump();
    expect(calls.single.method, 'sendEmail');
    expect(calls.single.arguments, {
      'to': AppConfig.feedbackEmail,
      'subject': 'Habit Builder: Problem',
      'body': 'The timer stopped',
    });
    expect(find.textContaining('Thank you!'), findsOneWidget);
  });
}
