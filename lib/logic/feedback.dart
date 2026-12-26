/// Pure rules for feedback and the Google Play rating card.
library;

enum FeedbackKind {
  idea('Suggestion', 'What would make Habit Builder better for you?'),
  problem('Problem', 'What went wrong, and what were you doing just before?'),
  question('Question', 'What would you like to know?'),
  praise('Something I like', 'What is working well for you?');

  const FeedbackKind(this.label, this.hint);

  final String label;
  final String hint;
}

/// Subject and body of the email the user sends from their own email app.
({String subject, String body}) composeFeedback({
  required FeedbackKind kind,
  required String message,
  String? details,
}) =>
    (
      subject: 'Habit Builder: ${kind.label}',
      body: [
        message.trim(),
        if (details != null) '---\n$details',
      ].join('\n\n'),
    );

/// Whether to offer Google Play's rating card after a celebration: only to
/// people who have really used the app, and at most once a month.
bool shouldAskForReview({
  required DateTime now,
  required DateTime? firstUse,
  required DateTime? lastAsked,
  required int daysWithTicks,
}) =>
    firstUse != null &&
    now.difference(firstUse).inDays >= 7 &&
    daysWithTicks >= 5 &&
    (lastAsked == null || now.difference(lastAsked).inDays >= 30);
