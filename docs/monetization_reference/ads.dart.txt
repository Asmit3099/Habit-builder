import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart' hide AppState;
import 'package:provider/provider.dart';

import '../config.dart';
import '../data/app_state.dart';

/// AdMob setup behind Google's User Messaging Platform consent (EEA/UK).
class AdsService {
  AdsService._();

  static final ValueNotifier<bool> canRequestAds = ValueNotifier(false);
  static bool _mobileAdsStarted = false;

  /// Gathers consent if required, then starts the Mobile Ads SDK.
  /// Never throws; offline simply means no ads (MON-3).
  static Future<void> init() async {
    try {
      // Consent from a previous session lets ads start right away.
      await _startIfAllowed();
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () async {
          await ConsentForm.loadAndShowConsentFormIfRequired((FormError? e) async {
            await _startIfAllowed();
          });
        },
        (FormError e) async {
          await _startIfAllowed();
        },
      );
    } catch (e) {
      debugPrint('Ads init failed: $e');
    }
  }

  static Future<void> _startIfAllowed() async {
    if (!await ConsentInformation.instance.canRequestAds()) return;
    if (!_mobileAdsStarted) {
      _mobileAdsStarted = true;
      await MobileAds.instance.initialize();
    }
    canRequestAds.value = true;
  }

  static Future<bool> privacyOptionsRequired() async {
    try {
      return await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } catch (_) {
      return false;
    }
  }

  static Future<void> showPrivacyOptions() async {
    await ConsentForm.showPrivacyOptionsForm((FormError? e) {});
  }
}

/// Adaptive banner (MON-1). Takes no space until an ad has loaded, so there
/// is never a blank gap when offline (MON-3). Hidden once ads are removed.
class BannerAdSlot extends StatefulWidget {
  const BannerAdSlot({super.key});

  @override
  State<BannerAdSlot> createState() => _BannerAdSlotState();
}

class _BannerAdSlotState extends State<BannerAdSlot> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _loading = false;
  int? _width;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    AdsService.canRequestAds.addListener(_maybeLoad);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final w = MediaQuery.sizeOf(context).width.truncate();
    if (w != _width) {
      _width = w;
      _disposeAd();
      _maybeLoad();
    }
  }

  void _maybeLoad() {
    if (!mounted || _loading || _ad != null) return;
    if (!AdsService.canRequestAds.value || context.read<AppState>().adsRemoved) return;
    _load();
  }

  Future<void> _load() async {
    _loading = true;
    final size = await AdSize.getLargeAnchoredAdaptiveBannerAdSizeWithOrientation(
      MediaQuery.orientationOf(context),
      _width ?? 320,
    );
    if (!mounted || size == null) {
      _loading = false;
      return;
    }
    final ad = BannerAd(
      adUnitId: AppConfig.bannerAdUnitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          if (!mounted) return;
          setState(() {
            _ad = null;
            _loaded = false;
          });
          _retry?.cancel();
          _retry = Timer(const Duration(seconds: 90), _maybeLoad);
        },
      ),
    );
    _ad = ad;
    _loading = false;
    await ad.load();
  }

  void _disposeAd() {
    _ad?.dispose();
    _ad = null;
    _loaded = false;
  }

  @override
  void dispose() {
    _retry?.cancel();
    AdsService.canRequestAds.removeListener(_maybeLoad);
    _disposeAd();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final removed = context.select<AppState, bool>((s) => s.adsRemoved);
    if (removed) {
      if (_ad != null) WidgetsBinding.instance.addPostFrameCallback((_) => _disposeAd());
      return const SizedBox.shrink();
    }
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      bottom: false,
      child: SizedBox(
        width: ad.size.width.toDouble(),
        height: ad.size.height.toDouble(),
        child: AdWidget(ad: ad),
      ),
    );
  }
}
