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

  /// Concrete interstitial placement keys outside every fullscreen gap: they
  /// are never blocked by a gap and their shows do not start one. Also holds
  /// rewarded / rewarded interstitial keys whose shows must not start the
  /// interstitial gap.
  final Set<String> ignoredInterstitialPlacementKeys;

  /// Concrete app open placement keys outside every fullscreen gap, like
  /// [ignoredInterstitialPlacementKeys].
  final Set<String> ignoredAppOpenPlacementKeys;

  /// Minimum duration between two app open ads.
  final Duration appOpenInterval;

  /// Minimum duration between interstitial and app open ads.
  final Duration interstitialAppOpenInterval;
}
