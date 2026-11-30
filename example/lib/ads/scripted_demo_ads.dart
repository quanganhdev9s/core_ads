import 'package:core_ads/core_ads.dart';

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
        consent: const AdsConsentConfig(enabled: false),
        enableDebugLogs: true,
      ),
    );
  }
}
