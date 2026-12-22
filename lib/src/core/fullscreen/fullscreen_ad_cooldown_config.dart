/// Cooldown rules for fullscreen ads.
class FullscreenAdCooldownConfig {
  /// Creates fullscreen ad cooldown configuration.
  const FullscreenAdCooldownConfig({
    this.interstitialInterval = const Duration(seconds: 7),
    this.appOpenInterval = const Duration(seconds: 7),
    this.interstitialAppOpenInterval = const Duration(seconds: 7),
    this.ignoredInterstitialPlacementKeys = const {},
    this.ignoredAppOpenPlacementKeys = const {},
  });

  /// Minimum duration between two interstitial ads.
  final Duration interstitialInterval;

  /// Concrete interstitial placement keys that skip [interstitialInterval]
  /// (`inter_gap_ignore`). They still wait [interstitialAppOpenInterval]
  /// after an app open ad, and their shows still start every gap, like the
  /// Android base.
  final Set<String> ignoredInterstitialPlacementKeys;

  /// Concrete app open placement keys that no gap blocks (the Splash app open
  /// ad, like the Android base). Their shows still start every gap.
  final Set<String> ignoredAppOpenPlacementKeys;

  /// Minimum duration between two app open ads.
  final Duration appOpenInterval;

  /// Minimum duration between interstitial and app open ads.
  final Duration interstitialAppOpenInterval;
}
