/// Release configuration.
///
/// BEFORE PUBLISHING: replace the Google *test* ad IDs below (and the
/// APPLICATION_ID meta-data in android/app/src/main/AndroidManifest.xml) with
/// the IDs from your AdMob account. Shipping test IDs earns nothing; using
/// real IDs while developing can get your AdMob account suspended, so switch
/// only for the release build.
class AppConfig {
  AppConfig._();

  static const String appName = 'Habit Builder';

  /// Google's sample adaptive banner unit (always serves test ads).
  static const String bannerAdUnitId = 'ca-app-pub-3940256099942544/9214589741';

  /// One-time, non-consumable product created in Play Console
  /// (Monetize > Products > In-app products). Price: ₹99 / $1.99.
  static const String removeAdsProductId = 'remove_ads';

  /// Hosted privacy policy (GitHub Pages / Google Sites). Shown in Settings.
  static const String privacyPolicyUrl = 'https://example.com/habit-builder/privacy';
}
