import 'package:core_ads/core_ads.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'demo_ad_config.dart';
import 'example_ad_unit_ids.dart';
import 'native_ui_preview_catalog.dart';

/// Config v2 là nguồn cấu hình duy nhất của example.
/// Khi tích hợp thật, thay [demoAdConfigJson] bằng JSON từ Remote Config.
abstract final class ScriptedDemoAds {
  static AdScenarioController loadConfig(AdScriptScenario scenario) =>
      fromJson(demoAdConfigJson, scenario: scenario);

  static AdScenarioController fromJson(
    String json, {
    required AdScriptScenario scenario,
  }) {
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
      initialScript: AdScript.parse(json, scenario: scenario, useTestIds: true),
      useTestIds: true,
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
