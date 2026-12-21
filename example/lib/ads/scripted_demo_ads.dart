import 'package:core_ads/core_ads.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'demo_ad_config.dart';
import 'demo_ad_keys.dart';
import 'demo_adjust.dart';
import 'example_ad_unit_ids.dart';
import 'native_ui_preview_catalog.dart';

/// Config v2 là nguồn cấu hình duy nhất của example.
/// Khi tích hợp thật, thay [demoAdConfigSource] bằng JSON từ Remote Config.
abstract final class ScriptedDemoAds {
  static AdScenarioController loadConfig({bool isPremium = false}) =>
      fromJson(demoAdConfigSource, isPremium: isPremium);

  /// Package tự chọn bộ quảng cáo theo `ads_profile`, Premium và kết quả nhận
  /// diện user / máy test.
  static AdScenarioController fromJson(String json, {bool isPremium = false}) {
    // Placement banner_collapsible (ở cả 2 bộ) dùng ad unit test collapsible
    // của Google để thấy được phần mở rộng / thu gọn.
    final collapsibleBanners = {
      for (final profile in [AdScriptScenario.full, AdScriptScenario.basic])
        for (final placement in AdScript.parse(
          json,
          scenario: profile,
          useTestIds: true,
        ).placements.values)
          if (placement.configFormat == AdConfigFormat.bannerCollapsible)
            placement.key,
    };
    return AdScenarioController(
      initialScript: AdScript.parse(json, useTestIds: true),
      useTestIds: true,
      isPremium: isPremium,
      // Có token Adjust thì Splash lần cài đầu chờ attribution.
      adjustEnabled: DemoAdjust.enabled,
      // Native của `native_check` (ads_profile 3) được native chân màn Home
      // dùng lại, vẽ theo template của Home.
      nativeCheckReuseKey: DemoAdKeys.nativeHomeFeed,
      // Cùng danh sách chiều với Info.plist / AndroidManifest của example: đóng
      // native toàn màn thì trả lại các chiều này.
      appOrientations: const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ],
      resolveAdUnitIds: (name, type) => [
        switch (type) {
          AdType.appOpen => ExampleAdUnitIds.appOpen,
          AdType.interstitial => ExampleAdUnitIds.interstitial,
          AdType.native => ExampleAdUnitIds.native,
          AdType.banner when collapsibleBanners.contains(name) =>
            ExampleAdUnitIds.collapsibleBanner,
          AdType.banner => ExampleAdUnitIds.banner,
          AdType.rewarded => ExampleAdUnitIds.rewarded,
          AdType.rewardedInterstitial => ExampleAdUnitIds.rewardedInterstitial,
        },
      ],
      buildAdsConfig: (ids) => AdsConfig(
        environment: AdsEnvironment.test,
        adUnitIds: NativeUiPreviewCatalog.withTestIds(ids),
        // Mặc định tắt UMP cho nhanh. Thử UMP: chạy với
        // `--dart-define=DEMO_CONSENT=true` (thêm
        // `ADS_CONSENT_DEBUG_GEOGRAPHY=eea` và `ADS_CONSENT_RESET=true` để
        // form GDPR test của Google hiện lại mỗi lần mở app).
        consent: const AdsConsentConfig(
          enabled: bool.fromEnvironment('DEMO_CONSENT'),
        ),
        enableDebugLogs: true,
        // In mốc thời gian của từng sự kiện toàn màn để soi trên máy ảo
        // (`flutter run` / logcat): so với dòng lifecycle của app.
        callbacks: AdsCallbacks(
          onShown: (event) => _trace('shown ${event.placement.key}'),
          onImpression: (event) => _trace('impression ${event.placement.key}'),
          onDismissed: (event) => _trace('dismissed ${event.placement.key}'),
          onFailed: (event) =>
              _trace('failed ${event.placement.key}: ${event.failure.code}'),
        ),
      ),
    );
  }

  /// Dòng log có mốc thời gian, lọc bằng `CORE_ADS_TRACE`.
  static void _trace(String message) {
    if (kDebugMode) {
      debugPrint('CORE_ADS_TRACE ${DateTime.now().toIso8601String()} $message');
    }
  }
}
