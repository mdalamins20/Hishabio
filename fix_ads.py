import os

ad_helper_content = """import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdHelperService {
  // Test Ad Units (Safe from bans)
  static String get bannerAdUnitId {
    if (kIsWeb) return '';
    if (Platform.isAndroid) return 'ca-app-pub-3940256099942544/6300978111'; // Test ID
    if (Platform.isIOS) return 'ca-app-pub-3940256099942544/2934735716'; // Test ID
    return '';
  }

  static String get interstitialAdUnitId {
    if (kIsWeb) return '';
    if (Platform.isAndroid) return 'ca-app-pub-3940256099942544/1033173712'; // Test ID
    if (Platform.isIOS) return 'ca-app-pub-3940256099942544/4411468910'; // Test ID
    return '';
  }

  static String get rewardedAdUnitId {
    if (kIsWeb) return '';
    if (Platform.isAndroid) return 'ca-app-pub-3940256099942544/5224354917'; // Test ID
    if (Platform.isIOS) return 'ca-app-pub-3940256099942544/1712485313'; // Test ID
    return '';
  }

  static void showInterstitialAd() {
    if (kIsWeb) return;
    InterstitialAd.load(
      adUnitId: interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (ad) => ad.dispose(),
            onAdFailedToShowFullScreenContent: (ad, error) => ad.dispose(),
          );
          ad.show();
        },
        onAdFailedToLoad: (error) => debugPrint('Interstitial failed: $error'),
      ),
    );
  }

  static void showRewardedAd({required Function() onUserEarnedReward, Function(String)? onError}) {
    if (kIsWeb) {
      onUserEarnedReward();
      return;
    }

    bool adLoadedOrFailed = false;
    
    // Safety timeout: 10 seconds
    Future.delayed(const Duration(seconds: 10), () {
      if (!adLoadedOrFailed) {
        adLoadedOrFailed = true;
        if (onError != null) onError("Network issue, try again later.");
      }
    });

    RewardedAd.load(
      adUnitId: rewardedAdUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          if (adLoadedOrFailed) {
            ad.dispose();
            return;
          }
          adLoadedOrFailed = true;
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (ad) => ad.dispose(),
            onAdFailedToShowFullScreenContent: (ad, error) {
              ad.dispose();
              onUserEarnedReward();
            },
          );
          ad.show(onUserEarnedReward: (ad, reward) => onUserEarnedReward());
        },
        onAdFailedToLoad: (error) {
          if (adLoadedOrFailed) return;
          adLoadedOrFailed = true;
          debugPrint('Rewarded ad failed to load: $error');
          if (onError != null) {
            onError("Failed to load ad. Please try again.");
          } else {
            onUserEarnedReward(); // Fallback for stability
          }
        },
      ),
    );
  }
}

class SmartBannerAd extends StatefulWidget {
  const SmartBannerAd({super.key});

  @override
  State<SmartBannerAd> createState() => _SmartBannerAdState();
}

class _SmartBannerAdState extends State<SmartBannerAd> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadAd();
  }

  void _loadAd() {
    if (kIsWeb) return;
    _bannerAd = BannerAd(
      adUnitId: AdHelperService.bannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() {
            _isLoaded = true;
          });
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint('BannerAd failed to load: $error');
          ad.dispose();
        },
      ),
    );
    _bannerAd!.load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || _bannerAd == null) return const SizedBox.shrink();
    if (!_isLoaded) {
      return SizedBox(
        width: AdSize.banner.width.toDouble(),
        height: AdSize.banner.height.toDouble(),
      );
    }
    return SafeArea(
      child: SizedBox(
        width: _bannerAd!.size.width.toDouble(),
        height: _bannerAd!.size.height.toDouble(),
        child: AdWidget(ad: _bannerAd!),
      ),
    );
  }
}
"""

def replace_in_file(filepath, old_str, new_str):
    if os.path.exists(filepath):
        with open(filepath, 'r', encoding='utf-8') as f:
            content = f.read()
        content = content.replace(old_str, new_str)
        with open(filepath, 'w', encoding='utf-8') as f:
            f.write(content)

if __name__ == '__main__':
    ad_helper_path = 'lib/services/ad_helper_service.dart'
    with open(ad_helper_path, 'w', encoding='utf-8') as f:
        f.write(ad_helper_content)
    print(f"Updated {ad_helper_path}")

    # Fix Dashboard Screen
    dash_path = 'lib/features/dashboard/dashboard_screen.dart'
    old_dash_ad = '''          AdHelperService.getBannerAdWidget(
            adSize: AdSize.banner,
            onAdLoaded: (ad) => setState(() {}),
          ),'''
    new_dash_ad = '          const SmartBannerAd(),'
    replace_in_file(dash_path, old_dash_ad, new_dash_ad)
    print(f"Updated {dash_path}")

    # Fix History Screen
    hist_path = 'lib/features/transactions/history_screen.dart'
    old_hist_ad = '''          AdHelperService.getBannerAdWidget(
            adSize: AdSize.banner,
            onAdLoaded: (ad) => setState(() {}),
          ),'''
    new_hist_ad = '          const SmartBannerAd(),'
    replace_in_file(hist_path, old_hist_ad, new_hist_ad)
    print(f"Updated {hist_path}")
