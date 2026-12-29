import 'package:flutter/services.dart' show appFlavor;

/// Release configuration.
///
/// v1 ships with NO ads and NO purchases (decided 3 Dec 2026). The AdMob
/// banner + "Remove ads" code is kept in docs/monetization_reference/; see
/// README "Adding ads later" to bring it back.
class AppConfig {
  AppConfig._();

  /// The name on the phone. The dev version is installed next to the real app,
  /// so texts that send people to Android's settings have to name the right one.
  static const String appName = appFlavor == 'dev' ? 'Habit Dev' : 'Habit Builder';

  /// Where "Send feedback" goes. The same address as in the privacy policy.
  static const String feedbackEmail = 'infinity44212@gmail.com';

  /// Hosted privacy policy (GitHub Pages / Google Sites). Shown in Settings.
  static const String privacyPolicyUrl = 'https://asmit3099.github.io/Habit-builder/privacy-policy.html';
}
