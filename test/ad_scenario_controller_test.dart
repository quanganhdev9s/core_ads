import 'dart:async';
import 'dart:math' as math;

import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/ads/native/full_screen_native_backdrop.dart';
import 'package:core_ads/src/ads/native/template_scale.dart';
import 'package:core_ads/src/core/network/ads_network.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/ad_config_json.dart';

void main() {
  tearDown(AdsNetwork.instance.debugReset);

  String bannerScript(
    String? adType, {
    Map<String, Object?> extra = const {},
  }) => adConfigJson(
    full: {
      'banner_home': {
        'type': 'banner',
        'ad_type': adType ?? 'banner',
        'enable': adType != null,
        ...extra,
      },
    },
  );

  AdScenarioController controller(
    String source, {
    AdScriptScenario scenario = AdScriptScenario.full,
    bool Function()? shouldFail,
  }) => AdScenarioController(
    initialScript: AdScript.parse(source, scenario: scenario),
    resolveAdUnitIds: (name, type) => [name],
    buildAdsConfig: (ids) =>
        AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
    initializeAds: (config) async => shouldFail?.call() == true
        ? const AdResult.failure(
            AdFailure(code: 'init_failed', message: 'Test failure'),
          )
        : const AdResult.success(null),
  );

  AdScenarioController repositoryController(
    String source,
    AdsRepository repository,
  ) => AdScenarioController(
    initialScript: AdScript.parse(source),
    resolveAdUnitIds: (name, type) => [name],
    buildAdsConfig: (ids) =>
        AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
    initializeAds: (config) =>
        CoreAds.initialize(config, repository: repository),
  );

  testWidgets('one slot changes format when the active script changes', (
    tester,
  ) async {
    final ads = controller(bannerScript('banner'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CoreAdSlot(controller: ads, placementKey: 'banner_home'),
        ),
      ),
    );
    expect(find.byType(AdsBanner), findsNothing);

    expect((await ads.initialize()).isSuccess, isTrue);
    await tester.pump();
    expect(find.byType(AdsBanner), findsOneWidget);
    // Banner thường cũng là banner adaptive rộng bằng ô, như base Android.
    expect(
      tester.widget<AdsBanner>(find.byType(AdsBanner)).config,
      const BannerAdConfig.anchoredAdaptive(),
    );

    // banner_collapsible: collapsible banner của AdMob, neo theo
    // collapsible_position của config; app đọc cùng giá trị để đặt slot.
    expect(
      (await ads.applyRemoteJson(
        bannerScript(
          'banner_collapsible',
          extra: {'collapsible_position': 'top'},
        ),
      )).isSuccess,
      isTrue,
    );
    await tester.pump();
    var bannerCollapse = tester.widget<AdsBanner>(find.byType(AdsBanner));
    expect(bannerCollapse.placement.key, 'banner_home.banner');
    expect(bannerCollapse.config.collapsible, isTrue);
    expect(
      bannerCollapse.config.collapsiblePosition,
      AdCollapsiblePosition.top,
    );
    expect(
      ads.resolve('banner_home').collapsiblePosition,
      AdCollapsiblePosition.top,
    );
    // bannerConfig của app không đổi được hướng neo của config.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CoreAdSlot(
            controller: ads,
            placementKey: 'banner_home',
            bannerConfig: const BannerAdConfig(
              collapsiblePosition: AdCollapsiblePosition.bottom,
            ),
          ),
        ),
      ),
    );
    bannerCollapse = tester.widget<AdsBanner>(find.byType(AdsBanner));
    expect(
      bannerCollapse.config.collapsiblePosition,
      AdCollapsiblePosition.top,
    );

    // Không có key: bottom. ad_ids.native bị bỏ qua (không native, không
    // template).
    expect(
      (await ads.applyRemoteJson(
        bannerScript(
          'banner_collapsible',
          extra: {
            'ad_ids': {
              'native': ['banner_home.native'],
              'banner': ['banner_home.banner'],
            },
          },
        ),
      )).isSuccess,
      isTrue,
    );
    await tester.pump();
    expect(find.byType(AdsCollapsibleNative), findsNothing);
    expect(
      tester
          .widget<AdsBanner>(find.byType(AdsBanner))
          .config
          .collapsiblePosition,
      AdCollapsiblePosition.bottom,
    );

    expect(
      (await ads.applyRemoteJson(bannerScript('native_as_banner'))).isSuccess,
      isTrue,
    );
    await tester.pump();
    expect(find.byType(AdsCollapsibleNative), findsNothing);
    expect(
      tester
          .widget<AdsNative>(find.byType(AdsNative))
          .placement
          .nativeFactoryId,
      'Small1',
    );
    // Không thu gọn: app đặt slot theo thiết kế của màn.
    expect(ads.resolve('banner_home').collapsiblePosition, isNull);

    expect(
      (await ads.applyRemoteJson(
        bannerScript('native_as_banner_collap'),
      )).isSuccess,
      isTrue,
    );
    await tester.pump();
    var nativeCollapse = tester.widget<AdsCollapsibleNative>(
      find.byType(AdsCollapsibleNative),
    );
    expect(nativeCollapse.bannerPlacement, isNull);
    expect(nativeCollapse.collapsedNativePlacement, isNull);
    expect(nativeCollapse.nativePlacement.key, 'banner_home.native_collap');
    expect(nativeCollapse.nativePlacement.nativeFactoryId, 'Collap1Expanded');
    expect(
      NativeAdTemplate.forFactory(
        nativeCollapse.nativePlacement.nativeFactoryId,
      ).collapsedFactoryId,
      'Collap1Collapsed',
    );
    expect(nativeCollapse.collapsedFactoryId, 'Small1');
    // Không có collapsible_position: thu gọn về mép dưới, slot ở chân màn.
    expect(nativeCollapse.collapsedAlignment, Alignment.bottomCenter);
    expect(
      ads.resolve('banner_home').collapsiblePosition,
      AdCollapsiblePosition.bottom,
    );

    expect(
      (await ads.applyRemoteJson(
        bannerScript(
          'native_as_banner_collap',
          extra: {'collapsible_position': 'top'},
        ),
      )).isSuccess,
      isTrue,
    );
    await tester.pump();
    nativeCollapse = tester.widget<AdsCollapsibleNative>(
      find.byType(AdsCollapsibleNative),
    );
    // top: thu gọn về mép trên của khung ban đầu, slot ở đầu màn.
    expect(nativeCollapse.collapsedAlignment, Alignment.topCenter);
    expect(
      ads.resolve('banner_home').collapsiblePosition,
      AdCollapsiblePosition.top,
    );

    expect((await ads.applyRemoteJson(bannerScript(null))).isSuccess, isTrue);
    await tester.pump();
    expect(find.byType(AdsBanner), findsNothing);
    expect(find.byType(AdsNative), findsNothing);

    expect(
      (await ads.applyRemoteJson(bannerScript('invalid'))).isSuccess,
      isTrue,
    );
    await tester.pump();
    expect(ads.resolve('banner_home').isEnabled, isFalse);
    expect(find.byType(AdsBanner), findsNothing);
    expect(find.byType(AdsNative), findsNothing);
    ads.dispose();
  });

  testWidgets('fullscreen plan in CoreAdSlot does not stop sibling ads', (
    tester,
  ) async {
    final source = adConfigJson(
      full: {
        'inter_language': {'type': 'inter', 'ad_type': 'inter_then_native'},
        'native_home_feed': {
          'type': 'native',
          'ad_type': 'native',
          'template': 'Big1',
        },
      },
    );
    final ads = controller(source);
    expect((await ads.initialize()).isSuccess, isTrue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              CoreAdSlot(controller: ads, placementKey: 'inter_language'),
              CoreAdSlot(controller: ads, placementKey: 'native_home_feed'),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(AdsNative), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
  });

  testWidgets('Small1 native banner refreshes without a collapse widget', (
    tester,
  ) async {
    final source = adConfigJson(
      full: {
        'banner_result': {
          'type': 'banner',
          'ad_type': 'native_as_banner',
          'template': 'Small1',
          'refresh_ms': 30000,
          // Chỉ áp cho native_as_banner_collap nên bị bỏ qua ở đây.
          'open_ad_click_from': 2,
          'open_ad_percent': 50,
        },
      },
    );
    final ads = controller(source);
    expect((await ads.initialize()).isSuccess, isTrue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CoreAdSlot(controller: ads, placementKey: 'banner_result'),
        ),
      ),
    );
    expect(find.byType(AdsCollapsibleNative), findsNothing);
    expect(
      tester.widget<AdsNative>(find.byType(AdsNative)).refreshRate,
      const Duration(milliseconds: 30000),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
  });

  testWidgets(
    'invalid native config skips its ad and keeps navigation running',
    (tester) async {
      // Template lạ về mặc định; ad_ids rỗng mới làm placement sai cấu hình.
      String source({required bool valid}) => adConfigJson(
        full: {
          'native_result': {
            'type': 'native',
            'ad_type': 'native',
            'template': 'Big1',
            if (!valid) 'ad_ids': {'native': <String>[]},
          },
          'banner_home': {'type': 'banner', 'ad_type': 'banner'},
        },
      );
      final ads = controller(source(valid: true));
      expect((await ads.initialize()).isSuccess, isTrue);
      var continued = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                CoreAdSlot(controller: ads, placementKey: 'native_result'),
                CoreAdSlot(controller: ads, placementKey: 'banner_home'),
                Builder(
                  builder: (context) => FilledButton(
                    onPressed: () async {
                      await ads.showFullscreenAds(context, 'native_result');
                      continued = true;
                    },
                    child: const Text('Continue'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.byType(AdsNative), findsOneWidget);
      expect(find.byType(AdsBanner), findsOneWidget);
      expect(
        (await ads.applyRemoteJson(source(valid: false))).isSuccess,
        isTrue,
      );
      await tester.pump();
      expect(ads.lastError, isNull);
      expect(find.byType(AdsNative), findsNothing);
      expect(find.byType(AdsBanner), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(continued, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      ads.dispose();
    },
  );

  testWidgets('without an initial config there are no ads until the app '
      'applies one', (tester) async {
    final configs = <AdsConfig>[];
    final ads = AdScenarioController(
      resolveAdUnitIds: (name, type) => [name],
      buildAdsConfig: (ids) =>
          AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
      initializeAds: (config) async {
        configs.add(config);
        return const AdResult.success(null);
      },
    );
    expect(ads.script.isEmpty, isTrue);
    expect(ads.script.placements, isEmpty);
    expect((await ads.initialize()).isSuccess, isTrue);
    expect(ads.isInitialized, isTrue);
    // Chưa có ads_profile: kết quả nhận diện / Premium đổi không làm gì.
    ads.onAdjustAttribution('Facebook Installs');
    expect((await ads.setPremium(false)).isSuccess, isTrue);
    await tester.pump();
    expect(ads.script.isEmpty, isTrue);
    expect(configs, hasLength(1));

    final source = adConfigJson(
      full: {
        'native_result': {'type': 'native', 'ad_type': 'native'},
      },
    );
    expect((await ads.applyRemoteJson(source)).isSuccess, isTrue);
    expect(ads.script.scenario, AdScriptScenario.full);
    expect(ads.resolve('native_result').isEnabled, isTrue);
    expect(configs, hasLength(2));
    ads.dispose();
  });

  testWidgets('Collap template selects the matching slot sizes', (
    tester,
  ) async {
    final source = adConfigJson(
      full: {
        'banner_result': {
          'type': 'banner',
          'ad_type': 'native_as_banner_collap',
          'template': 'Collap2',
          'open_ad_click_from': 3,
          'open_ad_percent': 40,
          'open_ad_percent_step': 10,
        },
      },
    );
    // Native tải được: slot giữ kích thước theo template.
    final ads = repositoryController(source, _ScenarioRepository());
    expect((await ads.initialize()).isSuccess, isTrue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CoreAdSlot(controller: ads, placementKey: 'banner_result'),
        ),
      ),
    );
    final collapse = tester.widget<AdsCollapsibleNative>(
      find.byType(AdsCollapsibleNative),
    );
    final screenHeight = MediaQuery.sizeOf(
      tester.element(find.byType(AdsCollapsibleNative)),
    ).height;
    // Màn thử 800×600 (cạnh ngắn 600: mẫu nhân 1,5): 40% = 240 thấp hơn
    // phần cố định đã nhân + media 120 nên slot nâng lên mức đó, vẫn dưới
    // trần 75% màn của Collap mở rộng.
    final scale = TemplateScale.of(800, screenShortestSide: screenHeight);
    expect(scale, TemplateScale.maxScale);
    expect(
      collapse.nativeHeight,
      math.max(
        NativeAdType.collap2Expanded.resolveHeight(screenHeight)!,
        NativeAdType.collap2Expanded.minHeight(scale: scale)!.ceilToDouble(),
      ),
    );
    expect(collapse.nativeHeight, lessThanOrEqualTo(screenHeight * 0.75));
    expect(collapse.collapsedNativeHeight, isNull);
    expect(
      collapse.openAd,
      isA<CollapseOpenAdPolicy>()
          .having((policy) => policy.clickFrom, 'clickFrom', 3)
          .having((policy) => policy.percent, 'percent', 40)
          .having((policy) => policy.percentStep, 'percentStep', 10),
    );
    expect(collapse.collapsedNativePlacement, isNull);
    expect(
      NativeAdTemplate.forFactory(
        collapse.nativePlacement.nativeFactoryId,
      ).collapsedFactoryId,
      NativeAdType.collap2Collapsed.factoryId,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CoreAdSlot(
            controller: ads,
            placementKey: 'banner_result',
            expanded: false,
          ),
        ),
      ),
    );
    // Dải thu gọn cũng nhân theo tỉ lệ của ô.
    expect(
      tester.getSize(find.byType(AdsCollapsibleNative)).height,
      (NativeAdType.collap2Collapsed.height! * scale).ceilToDouble(),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  testWidgets('collapsible native slot shrinks to nothing when native fails', (
    tester,
  ) async {
    final source = adConfigJson(
      full: {
        'banner_result': {
          'type': 'banner',
          'ad_type': 'native_as_banner_collap',
          'template': 'Collap1',
        },
      },
    );
    final repository = _ScenarioRepository()..failLoadTypes.add(AdType.native);
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CoreAdSlot(controller: ads, placementKey: 'banner_result'),
        ),
      ),
    );
    await tester.pump();
    expect(tester.getSize(find.byType(AdsCollapsibleNative)).height, 0);
    expect(find.byType(NativeAdShimmer), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  test(
    'failed update retains the active script and its inter call count',
    () async {
      final interScript = adConfigJson(
        full: {
          'inter_home': {'type': 'inter', 'ad_type': 'inter', 'step': 2},
        },
      );
      var failNext = false;
      final ads = controller(interScript, shouldFail: () => failNext);
      expect((await ads.initialize()).isSuccess, isTrue);
      expect(
        (await ads.coordinator.showInterstitial('inter_home') as AdFailed<void>)
            .failure
            .code,
        'step_count_skipped',
      );

      final revision = ads.revision;
      failNext = true;
      expect((await ads.applyRemoteJson(interScript)).isFailure, isTrue);
      expect(ads.revision, revision);
      expect(ads.resolve('inter_home').interstitial, isNotNull);
      failNext = false;
      expect((await ads.applyRemoteJson(interScript)).isSuccess, isTrue);
      expect(
        (await ads.coordinator.showInterstitial('inter_home') as AdFailed<void>)
            .failure
            .code,
        'not_ready',
      );
      ads.dispose();
    },
  );

  test('malformed JSON keeps the active script available', () async {
    final ads = controller(bannerScript('banner'));
    expect((await ads.initialize()).isSuccess, isTrue);
    final revision = ads.revision;
    expect((await ads.applyRemoteJson('{invalid')).isFailure, isTrue);
    expect(ads.revision, revision);
    expect(ads.resolve('banner_home').inlineMode, AdInlineMode.banner);
    ads.dispose();
  });

  test('scenario applies the gaps of the selected profile', () async {
    String source(Map<String, Object?> fullSettings) => adConfigJson(
      fullSettings: fullSettings,
      full: {
        'ads_splash': {'type': 'splash', 'ad_type': 'aoa'},
        'on_resume': {'type': 'resume', 'ad_type': 'inter_then_native'},
      },
    );
    final configs = <AdsConfig>[];
    final ads = AdScenarioController(
      initialScript: AdScript.parse(
        source({
          'inter_gap_ms': 10000,
          'inter_gap_ignore': ['ads_splash', 'inter_language', 'inter_intro'],
          'open_gap_ms': 30000,
          'open_inter_gap_ms': 15000,
        }),
      ),
      resolveAdUnitIds: (name, type) => [name],
      buildAdsConfig: (ids) =>
          AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
      initializeAds: (config) async {
        configs.add(config);
        return const AdResult.success(null);
      },
    );

    expect((await ads.initialize()).isSuccess, isTrue);
    final first = configs.single.fullscreenCooldown;
    expect(first.interstitialInterval, const Duration(milliseconds: 10000));
    // Như base Android: ignore chỉ miễn inter_gap_ms cho luồng kiểu Inter,
    // không áp cho reward và App Open.
    expect(first.ignoredInterstitialPlacementKeys, {
      'ads_splash.inter',
      'inter_language.inter',
      'inter_intro.inter',
    });
    // App Open không bị chặn chỉ có App Open của Splash (type splash), dù
    // ads_splash có trong ignore hay không.
    expect(first.ignoredAppOpenPlacementKeys, {'ads_splash.app_open'});
    expect(first.appOpenInterval, const Duration(milliseconds: 30000));
    expect(
      first.interstitialAppOpenInterval,
      const Duration(milliseconds: 15000),
    );

    expect(
      (await ads.applyRemoteJson(
        source({
          'inter_gap_ms': 20,
          'inter_gap_ignore': ['inter_home'],
        }),
      )).isSuccess,
      isTrue,
    );
    final updated = configs.last.fullscreenCooldown;
    expect(updated.interstitialInterval, const Duration(milliseconds: 20));
    expect(updated.ignoredInterstitialPlacementKeys, {'inter_home.inter'});
    expect(updated.ignoredAppOpenPlacementKeys, {'ads_splash.app_open'});
    // Key không có dùng mặc định của tài liệu, không dùng cooldown của app.
    expect(updated.appOpenInterval, const Duration(milliseconds: 10000));
    expect(updated.interstitialAppOpenInterval, Duration.zero);
    ads.dispose();
  });

  test('basic profile uses its own gaps and inter_gap_ignore', () async {
    final source = adConfigJson(
      adsProfile: 2,
      fullSettings: {'inter_gap_ms': 1},
      basic: {
        'ads_splash': {'type': 'splash', 'ad_type': 'aoa'},
      },
      basicSettings: {
        'inter_gap_ms': 90000,
        'open_gap_ms': 90000,
        'open_inter_gap_ms': 30000,
        'inter_gap_ignore': ['ads_splash'],
      },
    );
    final configs = <AdsConfig>[];
    final ads = AdScenarioController(
      initialScript: AdScript.parse(source, scenario: AdScriptScenario.basic),
      resolveAdUnitIds: (name, type) => [name],
      buildAdsConfig: (ids) =>
          AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
      initializeAds: (config) async {
        configs.add(config);
        return const AdResult.success(null);
      },
    );

    expect((await ads.initialize()).isSuccess, isTrue);
    expect(ads.script.scenario, AdScriptScenario.basic);
    final cooldown = configs.single.fullscreenCooldown;
    expect(cooldown.interstitialInterval, const Duration(milliseconds: 90000));
    expect(cooldown.appOpenInterval, const Duration(milliseconds: 90000));
    expect(
      cooldown.interstitialAppOpenInterval,
      const Duration(milliseconds: 30000),
    );
    expect(cooldown.ignoredInterstitialPlacementKeys, {'ads_splash.inter'});
    expect(cooldown.ignoredAppOpenPlacementKeys, {'ads_splash.app_open'});
    ads.dispose();
  });

  test('a test device result switches full to basic', () async {
    final source = adConfigJson(
      adsProfile: 3,
      full: {
        'banner_home': {'type': 'banner', 'ad_type': 'native_as_banner'},
      },
      basic: {
        'banner_home': {'type': 'banner', 'ad_type': 'banner'},
      },
    );
    final ads = controller(source);
    expect(ads.script.scenario, AdScriptScenario.full);
    expect(ads.resolve('banner_home').inlineMode, AdInlineMode.native);

    ads.audience.onCheckNativeHeadline('Test Ad : Google Ads');
    await pumpEventQueue();
    expect(ads.script.scenario, AdScriptScenario.basic);
    expect(ads.resolve('banner_home').inlineMode, AdInlineMode.banner);

    // JSON mới vẫn theo kết quả đã có.
    expect((await ads.applyRemoteJson(source)).isSuccess, isTrue);
    expect(ads.script.scenario, AdScriptScenario.basic);
    ads.dispose();
  });

  test('invalid profile gaps fall back to documented defaults', () async {
    final source = adConfigJson(
      fullSettings: {
        'inter_gap_ms': 700000,
        'open_gap_ms': 'invalid',
        'open_inter_gap_ms': -1,
      },
    );
    AdsConfig? applied;
    final ads = AdScenarioController(
      initialScript: AdScript.parse(source),
      resolveAdUnitIds: (name, type) => [name],
      buildAdsConfig: (ids) => AdsConfig(
        environment: AdsEnvironment.test,
        adUnitIds: ids,
        fullscreenCooldown: const FullscreenAdCooldownConfig(
          appOpenInterval: Duration(seconds: 3),
          interstitialAppOpenInterval: Duration(seconds: 4),
        ),
      ),
      initializeAds: (config) async {
        applied = config;
        return const AdResult.success(null);
      },
    );

    expect((await ads.initialize()).isSuccess, isTrue);
    final cooldown = applied!.fullscreenCooldown;
    expect(cooldown.interstitialInterval, const Duration(milliseconds: 600000));
    expect(cooldown.appOpenInterval, const Duration(milliseconds: 10000));
    expect(cooldown.interstitialAppOpenInterval, Duration.zero);
    ads.dispose();
  });

  Future<List<AdScenarioShowResult>> pumpShowButton(
    WidgetTester tester,
    AdScenarioController ads,
    String key,
  ) async {
    final results = <AdScenarioShowResult>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async =>
                  results.add(await ads.showFullscreenAds(context, key)),
              child: const Text('Show'),
            ),
          ),
        ),
      ),
    );
    return results;
  }

  Future<void> tapShow(WidgetTester tester) async {
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
  }

  Future<void> closeNative(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
  }

  String? failureCode(AdScenarioShowResult result) =>
      switch (result.fullscreenResult) {
        AdFailed<void>(failure: final failure) => failure.code,
        _ => null,
      };

  testWidgets('step skips the whole inter_then_native flow', (tester) async {
    final source = adConfigJson(
      full: {
        'inter_home': {
          'type': 'inter',
          'ad_type': 'inter_then_native',
          'step': 2,
        },
      },
    );
    final repository = _ScenarioRepository();
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);
    final results = await pumpShowButton(tester, ads, 'inter_home');

    await tapShow(tester);
    expect(find.byType(AdsFullScreenNative), findsNothing);
    expect(repository.interstitialShows, 0);
    expect(failureCode(results.last), 'step_count_skipped');
    expect(results.last.adShown, isFalse);

    await tapShow(tester);
    expect(repository.interstitialShows, 1);
    expect(find.byType(AdsFullScreenNative), findsOneWidget);
    await closeNative(tester);
    expect(results.last.fullscreenResult?.isSuccess, isTrue);
    expect(results.last.nativeAdShown, isTrue);
    expect(repository.markedShown, ['interstitial:inter_home.inter']);

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  testWidgets('fullscreen gaps skip the whole flow', (tester) async {
    final source = adConfigJson(
      full: {
        'inter_home': {'type': 'inter', 'ad_type': 'inter_then_native'},
        'on_resume': {'type': 'resume', 'ad_type': 'aoa'},
      },
    );
    final repository = _ScenarioRepository()
      ..blockedGapKeys.addAll({'inter_home.inter', 'on_resume.app_open'});
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);

    for (final key in ['inter_home', 'on_resume']) {
      final results = await pumpShowButton(tester, ads, key);
      await tapShow(tester);
      expect(failureCode(results.single), 'fullscreen_gap_active');
      expect(find.byType(AdsFullScreenNative), findsNothing);
    }
    expect(repository.interstitialShows, 0);

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  testWidgets('native_as_inter follows step and counts as an interstitial', (
    tester,
  ) async {
    final source = adConfigJson(
      full: {
        'inter_home': {
          'type': 'inter',
          'ad_type': 'native_as_inter',
          'step': 2,
        },
      },
    );
    final repository = _ScenarioRepository();
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);
    final results = await pumpShowButton(tester, ads, 'inter_home');

    await tapShow(tester);
    expect(find.byType(AdsFullScreenNative), findsNothing);
    expect(failureCode(results.last), 'step_count_skipped');
    expect(repository.markedShown, isEmpty);

    await tapShow(tester);
    expect(find.byType(AdsFullScreenNative), findsOneWidget);
    // Khoảng cách tính từ lúc user đóng native, như Inter / App Open.
    expect(repository.markedShown, isEmpty);
    await closeNative(tester);
    expect(results.last.nativeAdShown, isTrue);
    expect(repository.markedShown, ['interstitial:inter_home.inter']);

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  group('Navigator lồng nhau (tab, ShellRoute)', () {
    // Nút Show nằm trong Navigator của tab; khung ngoài có thanh 'Shell bar'
    // (chỗ app hay đặt thanh tab, banner). Màn ad toàn màn phải phủ cả khung
    // ngoài, như Activity của base Android.
    Future<List<AdScenarioShowResult>> pumpNestedShowButton(
      WidgetTester tester,
      AdScenarioController ads,
      String key,
    ) async {
      final results = <AdScenarioShowResult>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (context) => FilledButton(
                  onPressed: () async => results.add(
                    await ads.showFullscreenAds(
                      context,
                      key,
                      loading: const Text('Loading'),
                    ),
                  ),
                  child: const Text('Show'),
                ),
              ),
            ),
            bottomNavigationBar: const Text('Shell bar'),
          ),
        ),
      );
      return results;
    }

    testWidgets('native toàn màn phủ cả khung ngoài', (tester) async {
      final source = adConfigJson(
        full: {
          'inter_home': {'type': 'inter', 'ad_type': 'native_as_inter'},
        },
      );
      final ads = repositoryController(source, _ScenarioRepository());
      expect((await ads.initialize()).isSuccess, isTrue);
      final results = await pumpNestedShowButton(tester, ads, 'inter_home');
      expect(find.text('Shell bar'), findsOneWidget);

      await tapShow(tester);
      expect(find.byType(AdsFullScreenNative), findsOneWidget);
      expect(find.text('Shell bar'), findsNothing);

      await closeNative(tester);
      expect(results.single.nativeAdShown, isTrue);
      expect(find.text('Shell bar'), findsOneWidget);
      expect(find.text('Show'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      ads.dispose();
      await CoreAds.dispose();
    });

    testWidgets('màn loading phủ cả khung ngoài', (tester) async {
      final source = adConfigJson(
        full: {
          'inter_home': {'type': 'inter', 'ad_type': 'inter'},
        },
      );
      final repository = _SlowLoadRepository({
        AdType.interstitial: const Duration(seconds: 2),
      });
      final ads = repositoryController(source, repository);
      expect((await ads.initialize()).isSuccess, isTrue);
      await pumpNestedShowButton(tester, ads, 'inter_home');

      await tester.tap(find.text('Show'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Loading'), findsOneWidget);
      expect(find.text('Shell bar'), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(repository.interstitialShows, 1);
      expect(find.text('Loading'), findsNothing);
      expect(find.text('Shell bar'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      ads.dispose();
      await CoreAds.dispose();
    });
  });

  testWidgets('a step turn that shows no ad is not counted', (tester) async {
    final source = adConfigJson(
      full: {
        'inter_home': {'type': 'inter', 'ad_type': 'inter', 'step': 2},
      },
    );
    final repository = _ScenarioRepository();
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);
    final results = await pumpShowButton(tester, ads, 'inter_home');

    await tapShow(tester); // lần 1: chưa tới nhịp
    expect(failureCode(results.last), 'step_count_skipped');

    // Lần 2 tới nhịp nhưng bị khoảng cách chặn: không tính.
    repository.blockedGapKeys.add('inter_home.inter');
    await tapShow(tester);
    expect(failureCode(results.last), 'fullscreen_gap_active');

    // Lần 2 tới nhịp nhưng không tải được: không tính.
    repository
      ..blockedGapKeys.clear()
      ..failLoadTypes.add(AdType.interstitial);
    await tapShow(tester);
    expect(results.last.adShown, isFalse);
    expect(failureCode(results.last), isNot('step_count_skipped'));

    repository.failLoadTypes.clear();
    await tapShow(tester); // vẫn là lần 2: hiện
    expect(repository.interstitialShows, 1);
    expect(results.last.adShown, isTrue);

    await tapShow(tester); // lần 3: chưa tới nhịp
    expect(failureCode(results.last), 'step_count_skipped');
    await tapShow(tester); // lần 4: hiện
    expect(repository.interstitialShows, 2);

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  testWidgets('showSplashAds waits as long as the app passes', (tester) async {
    // splash_timeout_ms do app xử lý: base không tự áp giá trị này.
    final source = adConfigJson(
      settings: {
        'splash_timeout_ms': 1000,
        'splash_fallback': ['inter_language'],
      },
      full: {
        'ads_splash': {'type': 'splash', 'ad_type': 'inter'},
        'inter_language': {'type': 'inter', 'ad_type': 'inter'},
      },
    );
    final repository = _SlowLoadRepository({
      AdType.interstitial: const Duration(milliseconds: 1500),
    });
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);

    var readyTimeout = Duration.zero;
    AdScenarioShowResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async => result = await ads.showSplashAds(
                context,
                'ads_splash',
                readyTimeout: readyTimeout,
              ),
              child: const Text('Splash'),
            ),
          ),
        ),
      ),
    );

    // App không truyền thời gian chờ: quá 1000 ms vẫn chờ, tải xong thì hiện.
    await tester.tap(find.text('Splash'));
    await tester.pump(const Duration(milliseconds: 1000));
    expect(result, isNull);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(repository.interstitialShows, 1);
    expect(result?.adShown, isTrue);
    expect(ads.isSplashFallbackPending, isFalse);

    // App truyền thời gian chờ: hết giờ thì trả về và đánh dấu bù.
    readyTimeout = const Duration(milliseconds: 100);
    result = null;
    await tester.tap(find.text('Splash'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(result?.adShown, isFalse);
    expect(repository.interstitialShows, 1);
    expect(ads.isSplashFallbackPending, isTrue);

    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  testWidgets('readyTimeout returns early while the ad keeps loading', (
    tester,
  ) async {
    final source = adConfigJson(
      full: {
        'inter_home': {'type': 'inter', 'ad_type': 'inter'},
      },
    );
    final repository = _SlowLoadRepository({
      AdType.interstitial: const Duration(milliseconds: 300),
    });
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);
    final results = <AdScenarioShowResult>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async => results.add(
                await ads.showFullscreenAds(
                  context,
                  'inter_home',
                  readyTimeout: const Duration(milliseconds: 100),
                ),
              ),
              child: const Text('Show'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Show'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(repository.interstitialShows, 0);
    expect(failureCode(results.single), 'not_ready');

    // Hàm đã trả về nhưng ad vẫn tải tiếp; lần gọi sau hiện ngay.
    await tester.pump(const Duration(milliseconds: 200));
    await tapShow(tester);
    expect(repository.interstitialShows, 1);
    expect(results.last.adShown, isTrue);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  testWidgets('fallback show_available shows whichever ad loaded', (
    tester,
  ) async {
    final source = adConfigJson(
      full: {
        'inter_home': {'type': 'inter', 'ad_type': 'inter_then_native'},
      },
    );
    final repository = _ScenarioRepository()..failLoadTypes.add(AdType.native);
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);
    final results = await pumpShowButton(tester, ads, 'inter_home');

    // Chỉ có Inter: hiện Inter, không mở trang native rỗng.
    await tapShow(tester);
    expect(repository.interstitialShows, 1);
    expect(find.byType(AdsFullScreenNative), findsNothing);
    expect(results.last.nativeAdShown, isFalse);
    expect(results.last.nativeLoadFailure?.code, 'no_fill');

    // Chỉ có Native: hiện Native.
    repository.failLoadTypes
      ..clear()
      ..add(AdType.interstitial);
    await tapShow(tester);
    expect(repository.interstitialShows, 1);
    expect(find.byType(AdsFullScreenNative), findsOneWidget);
    await closeNative(tester);
    expect(results.last.fullscreenResult?.isFailure, isTrue);
    expect(results.last.nativeAdShown, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  testWidgets('fallback skip needs both ads before showing either', (
    tester,
  ) async {
    final source = adConfigJson(
      full: {
        'inter_home': {
          'type': 'inter',
          'ad_type': 'inter_then_native',
          'fallback': 'skip',
        },
      },
    );
    final repository = _ScenarioRepository()..failLoadTypes.add(AdType.native);
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);
    final results = await pumpShowButton(tester, ads, 'inter_home');

    await tapShow(tester);
    expect(repository.interstitialShows, 0);
    expect(find.byType(AdsFullScreenNative), findsNothing);
    expect(failureCode(results.last), 'fallback_skipped');

    repository.failLoadTypes.clear();
    await tapShow(tester);
    expect(repository.interstitialShows, 1);
    expect(find.byType(AdsFullScreenNative), findsOneWidget);
    await closeNative(tester);
    expect(results.last.nativeAdShown, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  testWidgets('resume ads run only after the app returns from background', (
    tester,
  ) async {
    final source = adConfigJson(
      full: {
        'on_resume': {'type': 'resume', 'ad_type': 'inter_then_native'},
      },
    );
    final repository = _ScenarioRepository()..reportLoadedAsReady = true;
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);
    final navigatorKey = GlobalKey<NavigatorState>();
    final events = StreamController<AppState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: const Scaffold(body: Text('Home')),
      ),
    );
    ads.startResumeAds(
      navigatorKey: navigatorKey,
      appStateStream: events.stream,
    );
    // Quay lại app: màn Welcome Back mặc định, bấm Continue mới hiện ad.
    Future<void> returnToApp() async {
      events
        ..add(AppState.background)
        ..add(AppState.foreground);
      await tester.pumpAndSettle();
      if (find.text('Welcome Back').evaluate().isEmpty) return;
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }

    // Foreground lúc mở app (chưa từng xuống nền) không tính là quay lại.
    events.add(AppState.foreground);
    await tester.pumpAndSettle();
    expect(find.text('Welcome Back'), findsNothing);
    expect(repository.interstitialShows, 0);

    await returnToApp();
    expect(repository.interstitialShows, 1);
    expect(find.byType(AdsFullScreenNative), findsOneWidget);
    await closeNative(tester);
    expect(find.text('Welcome Back'), findsNothing);
    expect(find.text('Home'), findsOneWidget);

    ads.skipNextResume();
    await returnToApp();
    expect(repository.interstitialShows, 1);

    // skipNextResume chỉ bỏ 1 lần; lần quay lại sau hiện bình thường (kể cả
    // khi user vừa bấm vào 1 quảng cáo rồi quay lại).
    await returnToApp();
    expect(repository.interstitialShows, 2);
    await closeNative(tester);

    ads.dispose();
    // Subscription đã huỷ trong dispose nên không chờ done event.
    unawaited(events.close());
    await tester.pumpWidget(const SizedBox.shrink());
    await CoreAds.dispose();
  });

  group('resume waits at most 5 s', () {
    Future<
      ({
        AdScenarioController ads,
        _SlowLoadRepository repository,
        void Function() returnToApp,
        Future<void> Function() dispose,
      })
    >
    startResume(
      WidgetTester tester,
      String adType,
      Map<AdType, Duration> loadDelays, {
      bool customUi = false,
    }) async {
      final source = adConfigJson(
        full: {
          'on_resume': {
            'type': 'resume',
            'ad_type': adType,
            'custom_ui': customUi,
          },
        },
      );
      final repository = _SlowLoadRepository(loadDelays)
        ..reportLoadedAsReady = true;
      final ads = repositoryController(source, repository);
      expect((await ads.initialize()).isSuccess, isTrue);
      final navigatorKey = GlobalKey<NavigatorState>();
      final events = StreamController<AppState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: Text('Home')),
        ),
      );
      ads.startResumeAds(
        navigatorKey: navigatorKey,
        loading: const Text('Loading'),
        appStateStream: events.stream,
        welcomeBack: (context, request) => Scaffold(
          body: FilledButton(
            onPressed: request.onContinue,
            child: const Text('App continue'),
          ),
        ),
      );
      return (
        ads: ads,
        repository: repository,
        returnToApp: () => events
          ..add(AppState.background)
          ..add(AppState.foreground),
        dispose: () async {
          ads.dispose();
          // Subscription đã huỷ trong dispose nên không chờ done event.
          unawaited(events.close());
          await tester.pumpWidget(const SizedBox.shrink());
          await CoreAds.dispose();
        },
      );
    }

    testWidgets('then closes the loading screen; the load keeps going', (
      tester,
    ) async {
      final resume = await startResume(tester, 'aoa', {
        AdType.appOpen: const Duration(seconds: 8),
      });

      resume.returnToApp();
      await tester.pump();
      await tester.pump();
      expect(find.text('Loading'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 4900));
      expect(find.text('Loading'), findsOneWidget);
      expect(resume.ads.isFullscreenFlowActive, isTrue);

      // Hết 5 giây: đóng màn loading, user dùng app tiếp, không có ad.
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('Loading'), findsNothing);
      expect(find.text('Home'), findsOneWidget);
      expect(resume.repository.appOpenShows, 0);
      expect(resume.ads.isFullscreenFlowActive, isFalse);

      // Lượt tải không bị huỷ: xong ở giây thứ 8, ad không tự bật lên.
      await tester.pump(const Duration(seconds: 3));
      expect(resume.repository.appOpenShows, 0);

      // Lần quay lại sau hiện ngay ad đã tải, không qua màn loading.
      resume.returnToApp();
      await tester.pump();
      expect(find.text('Loading'), findsNothing);
      await tester.pumpAndSettle();
      expect(resume.repository.appOpenShows, 1);

      await resume.dispose();
    });

    testWidgets('in total when the interstitial is missing', (tester) async {
      // inter_then_native, màn Welcome Back của app: inter chưa về sau 5 giây
      // thì không chờ thêm native.
      final resume = await startResume(tester, 'inter_then_native', {
        AdType.interstitial: const Duration(seconds: 8),
        AdType.native: const Duration(seconds: 6),
      }, customUi: true);

      resume.returnToApp();
      await tester.pumpAndSettle();
      await tester.tap(find.text('App continue'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Loading'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.text('Loading'), findsNothing);
      expect(resume.ads.isFullscreenFlowActive, isFalse);

      await tester.pump(const Duration(seconds: 3));
      expect(find.byType(AdsFullScreenNative), findsNothing);
      expect(resume.repository.interstitialShows, 0);
      expect(find.text('Home'), findsOneWidget);

      await resume.dispose();
    });

    testWidgets('but the default Welcome Back waits 3 s, then shows only '
        'ready ads', (tester) async {
      final resume = await startResume(tester, 'inter_then_native', {
        AdType.interstitial: const Duration(seconds: 8),
        AdType.native: const Duration(seconds: 1),
      });

      resume.returnToApp();
      await tester.pump();
      await tester.pump();
      expect(find.text('Welcome Back'), findsOneWidget);
      // Mở không hiệu ứng: Home đã bị che hẳn, không chồng nửa trong suốt.
      expect(find.text('Home'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Continue'), findsNothing);
      await tester.pump(const Duration(milliseconds: 2900));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Hết 3 giây: Continue bấm được (không có native chân màn nên không
      // đếm ngược). Inter chưa về thì bỏ, native đã tải thì hiện; không mở
      // màn loading.
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.tap(find.text('Continue'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Loading'), findsNothing);
      await tester.pumpAndSettle();
      expect(resume.repository.interstitialShows, 0);
      expect(find.byType(AdsFullScreenNative), findsOneWidget);
      // Đóng native: Welcome Back gỡ cùng lúc, khung kế tiếp là Home luôn.
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(find.text('Welcome Back'), findsNothing);
      expect(find.text('Home'), findsOneWidget);

      // Lượt tải inter vẫn chạy tiếp tới giây thứ 8.
      await tester.pump(const Duration(seconds: 5));
      await resume.dispose();
    });

    testWidgets('offline with no ad ready opens nothing and sends nothing', (
      tester,
    ) async {
      final resume = await startResume(tester, 'aoa', {
        AdType.appOpen: const Duration(seconds: 1),
      });
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);

      resume.returnToApp();
      await tester.pump();
      await tester.pump();
      expect(find.text('Loading'), findsNothing);
      expect(find.text('Home'), findsOneWidget);
      expect(resume.ads.isFullscreenFlowActive, isFalse);
      expect(resume.repository.loadedKeys, isEmpty);

      await resume.dispose();
    });

    testWidgets('a network without internet loads in the background, '
        'the next return shows that ad', (tester) async {
      final resume = await startResume(tester, 'aoa', {
        AdType.appOpen: const Duration(seconds: 1),
      });
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);

      resume.returnToApp();
      await tester.pump();
      await tester.pump();
      // Không mở màn chờ, nhưng request vẫn đi (máy có thể vẫn ra internet).
      expect(find.text('Loading'), findsNothing);
      expect(resume.ads.isFullscreenFlowActive, isFalse);
      await tester.pump(const Duration(seconds: 1));
      expect(resume.repository.loadedKeys, isNotEmpty);
      expect(resume.repository.appOpenShows, 0);

      // Ad đã nằm sẵn: lần quay lại sau hiện ngay, kể cả khi mạng vẫn vậy.
      resume.returnToApp();
      await tester.pumpAndSettle();
      expect(find.text('Loading'), findsNothing);
      expect(resume.repository.appOpenShows, 1);

      await resume.dispose();
    });

    testWidgets('the default Welcome Back does not wait for ads when the '
        'network cannot reach the internet', (tester) async {
      final resume = await startResume(tester, 'inter', {
        AdType.interstitial: const Duration(seconds: 1),
      });
      // Ad của Continue đã tải sẵn từ trước.
      unawaited(resume.ads.preloadScenario('on_resume'));
      await tester.pump(const Duration(seconds: 1));
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);

      resume.returnToApp();
      await tester.pump();
      await tester.pump();
      expect(find.text('Welcome Back'), findsOneWidget);
      // Không chờ 3 giây: Continue bấm được ngay.
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(resume.repository.interstitialShows, 1);
      expect(find.text('Welcome Back'), findsNothing);

      // Lượt tải sẵn sau khi hiện (1 giây) chạy xong trước khi dọn.
      await tester.pump(const Duration(seconds: 1));
      await resume.dispose();
    });
  });

  for (final (adType, customUi, screen) in [
    ('inter', true, 'app'),
    ('inter', false, 'default'),
    ('aoa', true, null),
  ]) {
    testWidgets('resume $adType custom_ui=$customUi opens '
        '${screen ?? 'no'} Welcome Back screen', (tester) async {
      final source = adConfigJson(
        full: {
          'on_resume': {
            'type': 'resume',
            'ad_type': adType,
            'custom_ui': customUi,
          },
        },
      );
      final repository = _ScenarioRepository();
      final ads = repositoryController(source, repository);
      expect((await ads.initialize()).isSuccess, isTrue);
      final navigatorKey = GlobalKey<NavigatorState>();
      final events = StreamController<AppState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: Text('Home')),
        ),
      );
      ads.startResumeAds(
        navigatorKey: navigatorKey,
        appStateStream: events.stream,
        welcomeBack: (context, request) => Scaffold(
          body: Column(
            children: [
              const Text('Welcome back'),
              FilledButton(
                onPressed: request.onContinue,
                child: const Text('Continue'),
              ),
            ],
          ),
        ),
      );
      events
        ..add(AppState.background)
        ..add(AppState.foreground);
      await tester.pumpAndSettle();
      int shows() => repository.interstitialShows + repository.appOpenShows;

      // Màn của app có chữ 'Welcome back', màn mặc định 'Welcome Back'.
      final title = screen == 'app' ? 'Welcome back' : 'Welcome Back';
      expect(
        find.text('Welcome back'),
        screen == 'app' ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Welcome Back'),
        screen == 'default' ? findsOneWidget : findsNothing,
      );
      if (screen != null) {
        expect(find.text(title), findsOneWidget);
        expect(shows(), 0);
        // Bấm 2 lần liền: chỉ 1 lần hiện quảng cáo, màn đóng sau khi ad xong.
        await tester.tap(find.text('Continue'));
        await tester.tap(find.text('Continue'), warnIfMissed: false);
        await tester.pumpAndSettle();
      }
      expect(shows(), 1);
      expect(
        adType == 'aoa'
            ? repository.appOpenShows
            : repository.interstitialShows,
        1,
      );
      expect(find.text('Welcome back'), findsNothing);
      expect(find.text('Welcome Back'), findsNothing);
      expect(find.text('Home'), findsOneWidget);

      ads.dispose();
      // Subscription đã huỷ trong dispose nên không chờ done event.
      unawaited(events.close());
      await tester.pumpWidget(const SizedBox.shrink());
      await CoreAds.dispose();
    });
  }

  testWidgets('default Welcome Back: native_welcome_back at the bottom, '
      '3 s countdown, Back continues', (tester) async {
    tester.view
      ..physicalSize = const Size(400, 500)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final source = adConfigJson(
      full: {
        'on_resume': {'type': 'resume', 'ad_type': 'inter'},
        // Full1 không có chiều cao gợi ý (mặc định 360): bị giới hạn 60% màn.
        'native_welcome_back': {
          'type': 'native',
          'ad_type': 'native',
          'template': 'Full1',
        },
      },
    );
    final repository = _ScenarioRepository();
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);
    final navigatorKey = GlobalKey<NavigatorState>();
    final events = StreamController<AppState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        theme: ThemeData(brightness: Brightness.dark),
        home: const Scaffold(body: Text('Home')),
      ),
    );
    ads.startResumeAds(
      navigatorKey: navigatorKey,
      appStateStream: events.stream,
      welcomeBackStyle: AdWelcomeBackStyle(
        continueCountdownLabel: (context, seconds) => 'Wait $seconds',
      ),
    );
    events
      ..add(AppState.background)
      ..add(AppState.foreground);
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.text('Welcome Back'), findsOneWidget);
    final native = find.byType(AdsNative);
    expect(
      tester.widget<AdsNative>(native).placement.key,
      'native_welcome_back.native',
    );
    // Đúng template trong JSON, màn tối cũng không tô lại màu.
    final placement = tester.widget<AdsNative>(native).placement;
    expect(placement.nativeFactoryId, NativeAdType.full1.factoryId);
    expect(placement.nativeStyle, isNull);
    expect(tester.getSize(native).height, 300);
    // Màn mở không hiệu ứng: native chân màn hiện ngay nên không còn nút
    // quay vòng, đếm ngược 3 giây tính từ lúc mở màn.
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Wait 3'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Wait 2'), findsOneWidget);
    await tester.tap(find.text('Wait 2'));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(repository.interstitialShows, 0);
    expect(find.text('Welcome Back'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Continue'), findsOneWidget);
    // Back = Continue: hiện inter của on_resume rồi đóng màn.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(repository.interstitialShows, 1);
    expect(find.text('Welcome Back'), findsNothing);
    expect(find.text('Home'), findsOneWidget);

    ads.dispose();
    unawaited(events.close());
    await tester.pumpWidget(const SizedBox.shrink());
    await CoreAds.dispose();
  });

  for (final (name, size, padding, textScale, scrolls) in [
    // Máy thường: đủ chỗ cho phần đầu cao cố định, thừa chỗ để trống.
    ('tall phone', const Size(400, 900), 24.0, 1.0, false),
    // Máy thấp, xoay ngang, chữ 200%: phần trên native cuộn được.
    ('short phone', const Size(320, 360), 24.0, 1.0, true),
    ('landscape phone', const Size(667, 375), 0.0, 1.0, true),
    ('320×480 phone at 200% text', const Size(320, 480), 24.0, 2.0, true),
  ]) {
    testWidgets('default Welcome Back on a $name: a fixed-height picture with '
        'the title and Continue over its bottom${scrolls ? ', scrolls' : ''}', (
      tester,
    ) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1
        ..padding = FakeViewPadding(top: padding);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final source = adConfigJson(
        full: {
          'on_resume': {'type': 'resume', 'ad_type': 'inter'},
          'native_welcome_back': {
            'type': 'native',
            'ad_type': 'native',
            'template': 'Big1',
          },
        },
      );
      final ads = repositoryController(source, _ScenarioRepository());
      expect((await ads.initialize()).isSuccess, isTrue);
      final navigatorKey = GlobalKey<NavigatorState>();
      final events = StreamController<AppState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: Text('Home')),
        ),
      );
      ads.startResumeAds(
        navigatorKey: navigatorKey,
        appStateStream: events.stream,
      );
      events
        ..add(AppState.background)
        ..add(AppState.foreground);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);

      final screen = find.byType(AdWelcomeBackScreen);
      final image = find.descendant(of: screen, matching: find.byType(Image));
      final nativeTop = tester.getTopLeft(find.byType(AdsNative)).dy;
      final scrollable = tester.state<ScrollableState>(
        find.descendant(of: screen, matching: find.byType(Scrollable)),
      );
      expect(tester.getSize(image).height, AdWelcomeBackScreen.headerHeight);
      // Mở ra thấy ngay tiêu đề và nút Continue, đè lên đáy ảnh, trên native.
      final imageRect = tester.getRect(image);
      final title = tester.getRect(find.text('Welcome Back'));
      final button = tester.getRect(find.byType(TextButton));
      expect(title.top, greaterThanOrEqualTo(0));
      expect(title.top, greaterThan(imageRect.top));
      expect(button.top, greaterThan(title.bottom));
      expect(button.bottom, lessThanOrEqualTo(imageRect.bottom));
      expect(button.bottom, lessThanOrEqualTo(nativeTop));
      // Chữ nằm trọn trong nút, kể cả khi phóng to.
      final label = tester.getRect(find.text('Continue'));
      expect(button.top, lessThanOrEqualTo(label.top));
      expect(button.bottom, greaterThanOrEqualTo(label.bottom));
      expect(button.height, greaterThanOrEqualTo(48));
      // Một dòng chữ cao 24 × tỉ lệ chữ: không bị nút ép thấp đi.
      expect(label.height, greaterThanOrEqualTo(24 * textScale));
      if (!scrolls) {
        // Đủ chỗ: ảnh sát mép trên (dưới thanh trạng thái), không cuộn.
        expect(imageRect.top, 0);
        expect(scrollable.position.maxScrollExtent, 0);
      } else {
        // Thiếu chỗ: phần trên ảnh bị che; kéo xuống để xem hết ảnh, native
        // đứng yên.
        expect(
          scrollable.position.maxScrollExtent,
          closeTo(AdWelcomeBackScreen.headerHeight - nativeTop, 0.01),
        );
        expect(imageRect.top, closeTo(nativeTop - imageRect.height, 0.01));
        await tester.dragFrom(
          Offset(size.width / 2, nativeTop / 2),
          const Offset(0, 1000),
        );
        await tester.pumpAndSettle();
        expect(tester.getRect(image).top, closeTo(0, 0.01));
        expect(tester.getTopLeft(find.byType(AdsNative)).dy, nativeTop);
      }

      ads.dispose();
      unawaited(events.close());
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      await CoreAds.dispose();
    });
  }

  for (final template in ['Big1', 'wb_custom']) {
    testWidgets('default Welcome Back shows a $template native_welcome_back '
        'exactly as configured, light or dark, without reloading on a theme '
        'change', (tester) async {
      tester.view
        ..physicalSize = const Size(400, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final source = adConfigJson(
        full: {
          'on_resume': {'type': 'resume', 'ad_type': 'inter'},
          'native_welcome_back': {
            'type': 'native',
            'ad_type': 'native',
            'template': template,
          },
        },
        templates: {
          'wb_custom': {'base': 'Big1', 'cta_bg': '#FF0000'},
        },
      );
      final repository = _ScenarioRepository();
      final ads = repositoryController(source, repository);
      expect((await ads.initialize()).isSuccess, isTrue);
      final configured = ads.resolve('native_welcome_back').native!.placement;
      final navigatorKey = GlobalKey<NavigatorState>();
      final events = StreamController<AppState>();
      Widget app(ThemeMode mode) => MaterialApp(
        navigatorKey: navigatorKey,
        theme: ThemeData(),
        darkTheme: ThemeData(brightness: Brightness.dark),
        themeMode: mode,
        home: const Scaffold(body: Text('Home')),
      );
      void expectConfigured(AdPlacement placement) {
        expect(placement.key, configured.key);
        expect(placement.nativeFactoryId, configured.nativeFactoryId);
        expect(placement.nativeStyle?.values, configured.nativeStyle?.values);
      }

      Iterable<AdPlacement> nativeLoads() => repository.loadedPlacements.where(
        (placement) => placement.key == configured.key,
      );

      await tester.pumpWidget(app(ThemeMode.light));
      ads.startResumeAds(
        navigatorKey: navigatorKey,
        appStateStream: events.stream,
      );
      events
        ..add(AppState.background)
        ..add(AppState.foreground);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      if (template == 'Big1') {
        expect(configured.nativeStyle, isNull);
      } else {
        expect(
          configured.nativeStyle!.values[NativeAdStyleKeys.ctaBackground],
          '#FF0000',
        );
      }
      expectConfigured(
        tester.widget<AdsNative>(find.byType(AdsNative)).placement,
      );
      expect(nativeLoads(), hasLength(1));
      expectConfigured(nativeLoads().single);

      // App đổi sang tối khi màn đang mở: native giữ nguyên, không tải lại.
      await tester.pumpWidget(app(ThemeMode.dark));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
      expect(repository.clearedKeys, isEmpty);
      expect(nativeLoads(), hasLength(1));
      expectConfigured(
        tester.widget<AdsNative>(find.byType(AdsNative)).placement,
      );

      ads.dispose();
      unawaited(events.close());
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      await CoreAds.dispose();
    });
  }

  test('resume inter_then_native uses its own ad_ids.native for the native '
      'after the inter, never native_welcome_back', () {
    AdScenarioPlan resumePlan({required bool welcomeEnabled}) => controller(
      adConfigJson(
        full: {
          'on_resume': {
            'type': 'resume',
            'ad_type': 'inter_then_native',
            'template': 'Full1',
          },
          'native_welcome_back': {
            'type': 'native',
            'ad_type': 'native',
            'enable': welcomeEnabled,
            'template': 'Big1',
          },
        },
      ),
    ).resolve('on_resume');

    for (final welcomeEnabled in [true, false]) {
      final plan = resumePlan(welcomeEnabled: welcomeEnabled);
      expect(plan.native!.ids, ['on_resume.native']);
      // Bước riêng, template native toàn màn của on_resume.
      expect(plan.native!.placement.key, 'on_resume.native_inter');
      expect(plan.native!.placement.nativeFactoryId, 'Full1');
      expect(plan.interstitial!.ids, ['on_resume.inter']);
    }
  });

  testWidgets('an interstitial that never covers the app skips the native', (
    tester,
  ) async {
    final source = adConfigJson(
      full: {
        'inter_home': {'type': 'inter', 'ad_type': 'inter_then_native'},
      },
    );
    final repository = _NotCoveredRepository();
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);
    AdScenarioShowResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async =>
                  result = await ads.showFullscreenAds(context, 'inter_home'),
              child: const Text('Show'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();

    expect(find.byType(AdsFullScreenNative), findsNothing);
    // Màn nền mở lúc inter báo hiện đã được gỡ: thấy lại màn cũ.
    expect(find.byType(FullScreenNativeBackdrop), findsNothing);
    expect(find.text('Show'), findsOneWidget);
    expect(failureCode(result!), 'fullscreen_not_covered');
    expect(result!.adShown, isFalse);
    expect(ads.isFullscreenFlowActive, isFalse);

    ads.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await CoreAds.dispose();
  });

  testWidgets('full-screen native locks to the ad orientation, then restores '
      'appOrientations', (tester) async {
    final calls = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          calls.add(call.arguments);
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
      tester.view.reset();
    });
    final source = adConfigJson(
      full: {
        'inter_home': {'type': 'inter', 'ad_type': 'native_as_inter'},
      },
    );
    final ads = repositoryController(source, _ScenarioRepository());
    expect((await ads.initialize()).isSuccess, isTrue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => ads.showFullscreenAds(context, 'inter_home'),
              child: const Text('Show'),
            ),
          ),
        ),
      ),
    );
    Future<void> showAndClose() async {
      await tester.tap(find.text('Show'));
      await tester.pumpAndSettle();
      expect(find.byType(AdsFullScreenNative), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
    }

    // Dọc như app (mặc định chỉ dọc): không cần khoá.
    tester.view
      ..physicalSize = const Size(400, 900)
      ..devicePixelRatio = 1;
    await tester.pump();
    await showAndClose();
    expect(calls, isEmpty);

    // Đang nằm ngang (chỉ có native: theo chiều đang mở): khoá ngang, đóng
    // thì trả lại chiều của app.
    tester.view
      ..physicalSize = const Size(900, 400)
      ..devicePixelRatio = 1;
    await tester.pump();
    await showAndClose();
    expect(calls, [
      ['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight'],
      ['DeviceOrientation.portraitUp'],
    ]);

    ads.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await CoreAds.dispose();
  });

  testWidgets('splash fallback follows ad_type and ignores step and gaps', (
    tester,
  ) async {
    final source = adConfigJson(
      settings: {
        'splash_fallback': ['inter_onboarding', 'inter_language', 'inter_home'],
      },
      full: {
        'inter_onboarding': {'type': 'inter', 'ad_type': 'native_as_inter'},
        'inter_language': {'type': 'inter', 'ad_type': 'inter'},
        'inter_home': {'type': 'inter', 'ad_type': 'inter_then_native'},
      },
    );
    final repository = _ScenarioRepository();
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);
    final results = <AdScenarioShowResult>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                for (final key in [
                  'inter_onboarding',
                  'inter_language',
                  'inter_home',
                ])
                  FilledButton(
                    onPressed: () async =>
                        results.add(await ads.showFullscreenAds(context, key)),
                    child: Text(key),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    // native_as_inter: lần bù là native toàn màn, kể cả khi đang trong khoảng
    // nghỉ; vẫn ghi mốc như 1 lần Inter.
    repository.blockedGapKeys.add('inter_onboarding.inter');
    ads.markSplashAdMissed();
    await tester.tap(find.text('inter_onboarding'));
    await tester.pumpAndSettle();
    expect(ads.isSplashFallbackPending, isFalse);
    expect(repository.interstitialShows, 0);
    expect(find.byType(AdsFullScreenNative), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(repository.markedShown, ['interstitial:inter_onboarding.inter']);

    // inter: bỏ qua khoảng nghỉ, cả khoảng nghỉ trong lệnh show (bỏ qua step
    // có test riêng).
    repository.blockedGapKeys.add('inter_language.inter');
    ads.markSplashAdMissed();
    await tester.tap(find.text('inter_language'));
    await tester.pumpAndSettle();
    expect(repository.interstitialShows, 1);
    expect(repository.ignoreCooldownShows, ['inter_language.inter']);

    // Lần thường sau đó vẫn bị khoảng nghỉ chặn.
    await tester.tap(find.text('inter_language'));
    await tester.pumpAndSettle();
    expect(repository.interstitialShows, 1);
    expect(
      (results.last.fullscreenResult as AdFailed<void>).failure.code,
      'fullscreen_gap_active',
    );

    // inter_then_native: inter rồi native.
    ads.markSplashAdMissed();
    await tester.tap(find.text('inter_home'));
    await tester.pumpAndSettle();
    expect(repository.interstitialShows, 2);
    expect(find.byType(AdsFullScreenNative), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(results.last.adShown, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  test(
    'splash fallback preloads the first placement only on request',
    () async {
      final source = adConfigJson(
        settings: {
          'splash_fallback': ['inter_onboarding', 'inter_language'],
        },
        full: {
          'inter_onboarding': {'type': 'inter', 'ad_type': 'inter_then_native'},
          'inter_language': {'type': 'inter', 'ad_type': 'inter'},
        },
      );
      final repository = _ScenarioRepository();
      final ads = repositoryController(source, repository);
      expect((await ads.initialize()).isSuccess, isTrue);
      repository.loadedKeys.clear();

      ads.markSplashAdMissed();
      await Future<void>.delayed(Duration.zero);
      expect(repository.loadedKeys, isEmpty);

      ads.markSplashAdMissed(preload: true);
      await Future<void>.delayed(Duration.zero);
      expect(repository.loadedKeys, [
        'inter_onboarding.inter',
        'inter_onboarding.native_inter',
      ]);

      ads.dispose();
      await CoreAds.dispose();
    },
  );

  test('late attribution switches BASIC to FULL in the same session', () async {
    final source = adConfigJson(
      adsProfile: 2,
      full: {
        'banner_home': {'type': 'banner', 'ad_type': 'native_as_banner'},
      },
      basic: {
        'banner_home': {'type': 'banner', 'ad_type': 'banner'},
      },
    );
    final configs = <AdsConfig>[];
    final ads = AdScenarioController(
      initialScript: AdScript.parse(source, scenario: AdScriptScenario.basic),
      adjustEnabled: true,
      resolveAdUnitIds: (name, type) => [name],
      buildAdsConfig: (ids) =>
          AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
      initializeAds: (config) async {
        configs.add(config);
        return const AdResult.success(null);
      },
    );
    expect((await ads.initialize()).isSuccess, isTrue);
    expect(ads.script.scenario, AdScriptScenario.basic);
    expect(ads.resolve('banner_home').inlineMode, AdInlineMode.banner);

    // Attribution organic: vẫn BASIC, không khởi tạo lại.
    ads.onAdjustAttribution('Organic');
    await pumpEventQueue();
    expect(ads.script.scenario, AdScriptScenario.basic);
    expect(configs, hasLength(1));

    ads.onAdjustAttribution('Facebook Installs');
    await pumpEventQueue();
    expect(ads.audience.isMarketingUser, isTrue);
    expect(ads.script.scenario, AdScriptScenario.full);
    expect(ads.resolve('banner_home').inlineMode, AdInlineMode.native);
    expect(configs, hasLength(2));

    // Cùng bộ: không khởi tạo lại.
    ads.onAdjustAttribution('Google Ads ACI');
    await pumpEventQueue();
    expect(configs, hasLength(2));

    // Mua Premium: tắt quảng cáo ngay.
    expect((await ads.setPremium(true)).isSuccess, isTrue);
    expect(ads.script.scenario, AdScriptScenario.off);
    expect(ads.resolve('banner_home').isEnabled, isFalse);
    ads.dispose();
  });

  testWidgets('a scenario switch waits for the running fullscreen flow', (
    tester,
  ) async {
    final source = adConfigJson(
      adsProfile: 2,
      full: {
        'inter_home': {'type': 'inter', 'ad_type': 'inter'},
      },
      basic: {
        'inter_home': {'type': 'inter', 'ad_type': 'inter'},
      },
    );
    final repository = _DeferredScenarioRepository();
    final ads = AdScenarioController(
      initialScript: AdScript.parse(source, scenario: AdScriptScenario.basic),
      resolveAdUnitIds: (name, type) => [name],
      buildAdsConfig: (ids) =>
          AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
      initializeAds: (config) =>
          CoreAds.initialize(config, repository: repository),
    );
    expect((await ads.initialize()).isSuccess, isTrue);
    await pumpShowButton(tester, ads, 'inter_home');
    await tester.tap(find.text('Show'));
    await tester.pump();
    expect(ads.isFullscreenFlowActive, isTrue);

    ads.onAdjustAttribution('Facebook Installs');
    await tester.pump();
    expect(ads.script.scenario, AdScriptScenario.basic);

    repository
      ..completeLoad()
      ..markShown()
      ..completeShow();
    await tester.pumpAndSettle();
    expect(ads.isFullscreenFlowActive, isFalse);
    expect(ads.script.scenario, AdScriptScenario.full);

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  testWidgets('showSplashAds marks the fallback when no ad shows', (
    tester,
  ) async {
    final source = adConfigJson(
      settings: {
        'splash_fallback': ['inter_language'],
      },
      full: {
        'ads_splash': {'type': 'splash', 'ad_type': 'inter'},
        'inter_language': {
          'type': 'inter',
          'ad_type': 'inter',
          'enable': false,
        },
      },
    );
    final repository = _ScenarioRepository()
      ..failLoadTypes.add(AdType.interstitial);
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);
    late AdScenarioShowResult splash;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                FilledButton(
                  onPressed: () async =>
                      splash = await ads.showSplashAds(context, 'ads_splash'),
                  child: const Text('Splash'),
                ),
                FilledButton(
                  onPressed: () =>
                      ads.showFullscreenAds(context, 'inter_language'),
                  child: const Text('Language'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Splash'));
    await tester.pumpAndSettle();
    expect(splash.adShown, isFalse);
    expect(ads.isSplashFallbackPending, isTrue);

    repository.failLoadTypes.clear();
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    expect(repository.interstitialShows, 1);
    expect(ads.isSplashFallbackPending, isFalse);

    await tester.tap(find.text('Splash'));
    await tester.pumpAndSettle();
    expect(splash.adShown, isTrue);
    expect(ads.isSplashFallbackPending, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  testWidgets('slot picks the template configured for its screen', (
    tester,
  ) async {
    final source = adConfigJson(
      full: {
        'native_inapp': {
          'type': 'native',
          'ad_type': 'native',
          'template': 'Big1',
          'templates': [
            {'template': 'Big1', 'desc': 'Preview'},
            {'template': 'small_brand', 'desc': 'Setting'},
          ],
        },
      },
      templates: {
        'small_brand': {'base': 'Small2', 'cta_bg': '#112233'},
      },
    );
    final ads = controller(source);
    expect((await ads.initialize()).isSuccess, isTrue);
    Future<AdPlacement> slot(String? template) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CoreAdSlot(
              controller: ads,
              placementKey: 'native_inapp',
              template: template,
            ),
          ),
        ),
      );
      return tester.widget<AdsNative>(find.byType(AdsNative)).placement;
    }

    final setting = await slot('Setting');
    expect(setting.key, 'native_inapp.native@small_brand');
    expect(setting.nativeFactoryId, 'Small2');
    expect(
      setting.nativeStyle!.values[NativeAdStyleKeys.ctaBackground],
      '#112233',
    );
    expect((await slot('small_brand')).key, setting.key);
    expect((await slot('Preview')).key, 'native_inapp.native');
    expect((await slot(null)).nativeFactoryId, 'Big1');
    expect(
      ads.coordinator.buildAdUnitIds().typedValues.keys.map((p) => p.key),
      containsAll(['native_inapp.native', 'native_inapp.native@small_brand']),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
  });

  testWidgets('resume placement runs its own inter_then_native flow', (
    tester,
  ) async {
    final source = adConfigJson(
      full: {
        'on_resume': {
          'type': 'resume',
          'ad_type': 'inter_then_native',
          'custom_ui': true,
        },
      },
    );
    final repository = _ScenarioRepository();
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);
    expect(ads.script.resumeKey, 'on_resume');
    expect(ads.resolve('on_resume').customUi, isTrue);

    AdScenarioShowResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async =>
                  result = await ads.showFullscreenAds(context, 'on_resume'),
              child: const Text('Resume'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();
    expect(repository.interstitialShows, 1);
    expect(find.byType(AdsFullScreenNative), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(result?.fullscreenResult?.isSuccess, isTrue);
    expect(result?.nativeAdShown, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  testWidgets('splash fallback shows one inter at the first listed placement', (
    tester,
  ) async {
    final source = adConfigJson(
      settings: {
        'splash_fallback': ['inter_language', 'inter_after_onboarding'],
      },
      full: {
        // Bù cả khi placement đang tắt; step không áp cho lần bù.
        'inter_language': {
          'type': 'inter',
          'ad_type': 'inter',
          'enable': false,
        },
        'inter_after_onboarding': {
          'type': 'inter',
          'ad_type': 'inter',
          'step': 3,
        },
      },
    );
    final repository = _ScenarioRepository();
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);

    final shown = <String>[];
    Future<void> show(BuildContext context, String key) async {
      await ads.showFullscreenAds(
        context,
        key,
        onBeforeInterstitialShow: (placement) async => shown.add(placement.key),
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                FilledButton(
                  onPressed: () => show(context, 'inter_language'),
                  child: const Text('Language'),
                ),
                FilledButton(
                  onPressed: () => show(context, 'inter_after_onboarding'),
                  child: const Text('Onboarding'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Splash có quảng cáo: không bù, inter_language đang tắt nên không hiện.
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    expect(shown, isEmpty);

    ads.markSplashAdMissed();
    expect(ads.isSplashFallbackPending, isTrue);
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    expect(shown, ['inter_language.inter']);
    expect(ads.isSplashFallbackPending, isFalse);

    // Bù tối đa 1 lần.
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    expect(shown, ['inter_language.inter']);

    // Placement thứ hai trong danh sách được bù khi user đi qua nó trước.
    ads.markSplashAdMissed();
    await tester.tap(find.text('Onboarding'));
    await tester.pumpAndSettle();
    expect(shown, ['inter_language.inter', 'inter_after_onboarding.inter']);
    expect(repository.interstitialShows, 2);

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  testWidgets(
    'showFullscreenAds displays app loading until interstitial load ends',
    (tester) async {
      final source = adConfigJson(
        full: {
          'inter_home': {'type': 'inter', 'ad_type': 'inter'},
        },
      );
      final repository = _DeferredScenarioRepository();
      final ads = repositoryController(source, repository);
      expect((await ads.initialize()).isSuccess, isTrue);

      AdScenarioShowResult? result;
      var readyCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () async {
                  result = await ads.showFullscreenAds(
                    context,
                    'inter_home',
                    loading: const Center(child: Text('App ad loading')),
                    onAdReady: () async {
                      readyCalls++;
                    },
                  );
                },
                child: const Text('Show scenario'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show scenario'));
      await tester.pump();
      expect(find.text('App ad loading'), findsOneWidget);
      expect(repository.interstitialShows, 0);

      repository.completeLoad();
      await tester.pump();
      expect(find.text('App ad loading'), findsOneWidget);
      expect(repository.interstitialShows, 1);
      expect(readyCalls, 1);
      expect(result, isNull);

      repository.markShown();
      await tester.pumpAndSettle();
      expect(find.text('App ad loading'), findsNothing);
      expect(repository.interstitialShows, 1);
      expect(result, isNull);

      repository.completeShow();
      await tester.pump();
      expect(result?.fullscreenResult?.isSuccess, isTrue);
      expect(readyCalls, 1);

      await tester.pumpWidget(const SizedBox.shrink());
      ads.dispose();
      await CoreAds.dispose();
    },
  );

  testWidgets('showFullscreenAds removes app loading after load failure', (
    tester,
  ) async {
    final source = adConfigJson(
      full: {
        'inter_home': {'type': 'inter', 'ad_type': 'inter'},
      },
    );
    final repository = _DeferredScenarioRepository();
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);

    AdScenarioShowResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                result = await ads.showFullscreenAds(
                  context,
                  'inter_home',
                  loading: const Center(child: Text('App ad loading')),
                );
              },
              child: const Text('Show scenario'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Show scenario'));
    await tester.pump();
    expect(find.text('App ad loading'), findsOneWidget);
    // Màn chờ của inter không có nút đóng / Try again (chỉ reward có).
    expect(find.byIcon(Icons.close), findsNothing);

    repository.failLoad();
    await tester.pumpAndSettle();
    expect(find.text('App ad loading'), findsNothing);
    expect(find.text('Try again'), findsNothing);
    expect(repository.interstitialShows, 0);
    expect(
      (result?.fullscreenResult as AdFailed<void>).failure.code,
      'test_load_failed',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  group('màn chờ mặc định khi app không truyền loading', () {
    Future<
      ({
        AdScenarioController ads,
        _DeferredScenarioRepository repository,
        Future<AdScenarioShowResult> Function() show,
      })
    >
    pumpInter(WidgetTester tester, {required bool passNull}) async {
      final source = adConfigJson(
        full: {
          'inter_home': {'type': 'inter', 'ad_type': 'inter'},
        },
      );
      final repository = _DeferredScenarioRepository();
      final ads = repositoryController(source, repository);
      expect((await ads.initialize()).isSuccess, isTrue);
      late BuildContext screen;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                screen = context;
                return const Text('Home');
              },
            ),
          ),
        ),
      );
      return (
        ads: ads,
        repository: repository,
        show: () => passNull
            ? ads.showFullscreenAds(screen, 'inter_home', loading: null)
            : ads.showFullscreenAds(screen, 'inter_home'),
      );
    }

    testWidgets('inter: AdLoadingView phủ màn, không nút đóng / Try again, '
        'Back không đóng được, gỡ khi ad đã phủ app', (tester) async {
      final flow = await pumpInter(tester, passNull: false);
      AdScenarioShowResult? result;
      unawaited(flow.show().then((value) => result = value));
      await tester.pump();
      expect(find.byType(AdLoadingView), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.text('Try again'), findsNothing);

      // Back của hệ thống: màn chờ vẫn nằm đó, user không tự đóng được.
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(AdLoadingView), findsOneWidget);

      flow.repository.completeLoad();
      await tester.pump();
      expect(flow.repository.interstitialShows, 1);
      // Nằm dưới ad tới khi SDK báo ad đã phủ app.
      expect(find.byType(AdLoadingView), findsOneWidget);
      flow.repository.markShown();
      await tester.pumpAndSettle();
      expect(find.byType(AdLoadingView), findsNothing);

      flow.repository.completeShow();
      await tester.pump();
      expect(result?.fullscreenResult?.isSuccess, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      flow.ads.dispose();
      await CoreAds.dispose();
    });

    testWidgets('inter: truyền null thì không có màn chờ', (tester) async {
      final flow = await pumpInter(tester, passNull: true);
      AdScenarioShowResult? result;
      unawaited(flow.show().then((value) => result = value));
      await tester.pump();
      expect(find.byType(AdLoadingView), findsNothing);
      expect(find.text('Home'), findsOneWidget);

      flow.repository.failLoad();
      await tester.pumpAndSettle();
      expect(result?.adShown, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      flow.ads.dispose();
      await CoreAds.dispose();
    });

    Future<
      ({
        AdScenarioController ads,
        _DeferredScenarioRepository repository,
        Future<AdScenarioShowResult> Function() show,
      })
    >
    pumpOnboarding(WidgetTester tester, {required bool passNull}) async {
      final source = adConfigJson(
        full: {
          'native_full_onboarding': {
            'type': 'onboarding',
            'ad_type': 'native',
            'template': 'Full1',
            'pages': [1],
          },
        },
      );
      final repository = _DeferredScenarioRepository();
      final ads = repositoryController(source, repository);
      expect((await ads.initialize()).isSuccess, isTrue);
      late BuildContext page;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                page = context;
                return const Text('Onboarding 1');
              },
            ),
          ),
        ),
      );
      return (
        ads: ads,
        repository: repository,
        show: () => passNull
            ? ads.showOnboardingAds(
                page,
                'native_full_onboarding',
                page: 1,
                loading: null,
              )
            : ads.showOnboardingAds(page, 'native_full_onboarding', page: 1),
      );
    }

    testWidgets('onboarding: AdLoadingView phủ màn, không nút đóng / Try '
        'again, Back không đóng được, tải lỗi thì về trang Onboarding', (
      tester,
    ) async {
      final flow = await pumpOnboarding(tester, passNull: false);
      AdScenarioShowResult? result;
      unawaited(flow.show().then((value) => result = value));
      await tester.pump();
      await tester.pump();
      expect(find.byType(AdLoadingView), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.text('Try again'), findsNothing);

      // Back của hệ thống: màn chờ vẫn nằm đó, user không tự đóng được.
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(AdLoadingView), findsOneWidget);

      flow.repository.failLoad();
      await tester.pumpAndSettle();
      expect(find.byType(AdLoadingView), findsNothing);
      expect(find.text('Onboarding 1'), findsOneWidget);
      expect(result?.nativeAdShown, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      flow.ads.dispose();
      await CoreAds.dispose();
    });

    testWidgets('onboarding: truyền null thì không có màn chờ', (tester) async {
      final flow = await pumpOnboarding(tester, passNull: true);
      AdScenarioShowResult? result;
      unawaited(flow.show().then((value) => result = value));
      await tester.pump();
      await tester.pump();
      expect(find.byType(AdLoadingView), findsNothing);
      expect(find.text('Onboarding 1'), findsOneWidget);

      flow.repository.failLoad();
      await tester.pumpAndSettle();
      expect(result?.nativeAdShown, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      flow.ads.dispose();
      await CoreAds.dispose();
    });

    testWidgets('không mở màn chờ khi placement tắt, trang không nằm trong '
        'pages hoặc chưa tới step', (tester) async {
      final source = adConfigJson(
        full: {
          'native_full_onboarding': {
            'type': 'onboarding',
            'ad_type': 'native',
            'template': 'Full1',
            'pages': [1],
          },
          'native_full_off': {
            'type': 'onboarding',
            'ad_type': 'native',
            'template': 'Full1',
            'pages': [1],
            'enable': false,
          },
          'inter_off': {'type': 'inter', 'ad_type': 'inter', 'enable': false},
          'inter_step': {'type': 'inter', 'ad_type': 'inter', 'step': 2},
        },
      );
      final repository = _DeferredScenarioRepository();
      final ads = repositoryController(source, repository);
      expect((await ads.initialize()).isSuccess, isTrue);
      late BuildContext screen;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                screen = context;
                return const Text('Home');
              },
            ),
          ),
        ),
      );

      final calls = <Future<AdScenarioShowResult> Function()>[
        () => ads.showOnboardingAds(screen, 'native_full_off', page: 1),
        () => ads.showOnboardingAds(screen, 'native_full_onboarding', page: 2),
        () => ads.showFullscreenAds(screen, 'inter_off'),
        // step 2: lần gọi đầu chưa tới nhịp.
        () => ads.showFullscreenAds(screen, 'inter_step'),
      ];
      for (final call in calls) {
        final result = await call();
        await tester.pump();
        expect(find.byType(AdLoadingView), findsNothing);
        expect(result.adShown, isFalse);
      }
      // Không lần gọi nào bắt đầu tải ad.
      expect(repository.status, AdLoadStatus.idle);

      await tester.pumpWidget(const SizedBox.shrink());
      ads.dispose();
      await CoreAds.dispose();
    });

    testWidgets('resume aoa: AdLoadingView phủ màn, Back không đóng được, '
        'hết 5 giây thì gỡ', (tester) async {
      final source = adConfigJson(
        full: {
          'on_resume': {'type': 'resume', 'ad_type': 'aoa'},
        },
      );
      final repository = _SlowLoadRepository({
        AdType.appOpen: const Duration(seconds: 8),
      })..reportLoadedAsReady = true;
      final ads = repositoryController(source, repository);
      expect((await ads.initialize()).isSuccess, isTrue);
      final navigatorKey = GlobalKey<NavigatorState>();
      final events = StreamController<AppState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: Text('Home')),
        ),
      );
      ads.startResumeAds(
        navigatorKey: navigatorKey,
        appStateStream: events.stream,
      );

      events
        ..add(AppState.background)
        ..add(AppState.foreground);
      await tester.pump();
      await tester.pump();
      expect(find.byType(AdLoadingView), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.text('Try again'), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(AdLoadingView), findsOneWidget);

      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      expect(find.byType(AdLoadingView), findsNothing);
      expect(find.text('Home'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      ads.dispose();
      unawaited(events.close());
      await tester.pumpWidget(const SizedBox.shrink());
      await CoreAds.dispose();
    });
  });

  testWidgets('showFullscreenAds stops waiting after its ready timeout', (
    tester,
  ) async {
    final source = adConfigJson(
      full: {
        'inter_home': {'type': 'inter', 'ad_type': 'inter'},
      },
    );
    final repository = _DeferredScenarioRepository();
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);

    AdScenarioShowResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                result = await ads.showFullscreenAds(
                  context,
                  'inter_home',
                  loading: const Center(child: Text('App ad loading')),
                  readyTimeout: const Duration(milliseconds: 100),
                );
              },
              child: const Text('Show scenario'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Show scenario'));
    await tester.pump();
    expect(find.text('App ad loading'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('App ad loading'), findsNothing);
    expect(repository.interstitialShows, 0);
    expect(
      (result?.fullscreenResult as AdFailed<void>).failure.code,
      'not_ready',
    );

    repository.failLoad();
    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  group('waiting while the network cannot reach the internet', () {
    Future<
      ({
        AdScenarioController ads,
        _DeferredScenarioRepository repository,
        AdScenarioShowResult? Function() result,
      })
    >
    pumpShowButton(WidgetTester tester) async {
      final source = adConfigJson(
        full: {
          'inter_home': {'type': 'inter', 'ad_type': 'inter'},
        },
      );
      final repository = _DeferredScenarioRepository();
      final ads = repositoryController(source, repository);
      expect((await ads.initialize()).isSuccess, isTrue);
      AdScenarioShowResult? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                // Không giới hạn thời gian chờ: chỉ mạng làm lượt chờ dừng.
                onPressed: () async => result = await ads.showFullscreenAds(
                  context,
                  'inter_home',
                  loading: const Center(child: Text('App ad loading')),
                ),
                child: const Text('Show scenario'),
              ),
            ),
          ),
        ),
      );
      return (ads: ads, repository: repository, result: () => result);
    }

    testWidgets('does not open the loading screen; the load still goes out', (
      tester,
    ) async {
      final show = await pumpShowButton(tester);
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);

      await tester.tap(find.text('Show scenario'));
      await tester.pump();
      expect(find.text('App ad loading'), findsNothing);
      await tester.pumpAndSettle();
      expect(show.ads.isFullscreenFlowActive, isFalse);
      expect(show.repository.status, AdLoadStatus.loading);
      expect(
        (show.result()?.fullscreenResult as AdFailed<void>).failure.code,
        'offline',
      );

      show.repository.failLoad();
      await tester.pumpWidget(const SizedBox.shrink());
      show.ads.dispose();
      await CoreAds.dispose();
    });

    testWidgets('closes the loading screen as soon as the network drops', (
      tester,
    ) async {
      final show = await pumpShowButton(tester);

      await tester.tap(find.text('Show scenario'));
      await tester.pump();
      expect(find.text('App ad loading'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('App ad loading'), findsOneWidget);

      AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);
      await tester.pumpAndSettle();
      expect(find.text('App ad loading'), findsNothing);
      expect(show.repository.interstitialShows, 0);
      expect(
        (show.result()?.fullscreenResult as AdFailed<void>).failure.code,
        'offline',
      );

      show.repository.failLoad();
      await tester.pumpWidget(const SizedBox.shrink());
      show.ads.dispose();
      await CoreAds.dispose();
    });
  });

  group('default wait of 5 seconds', () {
    Future<
      ({
        AdScenarioController ads,
        _DeferredScenarioRepository repository,
        AdScenarioShowResult? Function() result,
      })
    >
    pumpButton(
      WidgetTester tester,
      Map<String, Map<String, Object?>> placements,
      Future<AdScenarioShowResult> Function(
        AdScenarioController ads,
        BuildContext context,
      )
      show,
    ) async {
      final repository = _DeferredScenarioRepository();
      final ads = repositoryController(
        adConfigJson(full: placements),
        repository,
      );
      expect((await ads.initialize()).isSuccess, isTrue);
      AdScenarioShowResult? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () async => result = await show(ads, context),
                child: const Text('Show scenario'),
              ),
            ),
          ),
        ),
      );
      return (ads: ads, repository: repository, result: () => result);
    }

    Future<void> waitFiveSeconds(
      WidgetTester tester,
      AdScenarioShowResult? Function() result,
    ) async {
      await tester.tap(find.text('Show scenario'));
      await tester.pump();
      expect(find.text('App ad loading'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 4900));
      expect(find.text('App ad loading'), findsOneWidget);
      expect(result(), isNull);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(find.text('App ad loading'), findsNothing);
    }

    testWidgets('showFullscreenAds stops waiting for the inter after 5 s', (
      tester,
    ) async {
      final flow = await pumpButton(
        tester,
        {
          'inter_home': {'type': 'inter', 'ad_type': 'inter'},
        },
        (ads, context) => ads.showFullscreenAds(
          context,
          'inter_home',
          loading: const Center(child: Text('App ad loading')),
        ),
      );

      await waitFiveSeconds(tester, flow.result);
      expect(
        (flow.result()?.fullscreenResult as AdFailed<void>).failure.code,
        'not_ready',
      );
      expect(flow.repository.interstitialShows, 0);
      // Hết giờ chỉ thôi chờ: lượt tải vẫn chạy cho lần gọi sau.
      expect(flow.repository.status, AdLoadStatus.loading);

      flow.repository.failLoad();
      await tester.pumpWidget(const SizedBox.shrink());
      flow.ads.dispose();
      await CoreAds.dispose();
    });

    testWidgets('showOnboardingAds stops waiting for the native after 5 s', (
      tester,
    ) async {
      final flow = await pumpButton(
        tester,
        {
          'native_full_onboarding': {
            'type': 'onboarding',
            'ad_type': 'native',
            'template': 'Full1',
            'pages': [1],
          },
        },
        (ads, context) => ads.showOnboardingAds(
          context,
          'native_full_onboarding',
          page: 1,
          loading: const Center(child: Text('App ad loading')),
        ),
      );

      await waitFiveSeconds(tester, flow.result);
      expect(flow.result()?.nativeAdShown, isFalse);
      expect(flow.result()?.nativeLoadFailure?.code, 'not_ready');
      expect(flow.repository.status, AdLoadStatus.loading);

      flow.repository.failLoad();
      await tester.pumpWidget(const SizedBox.shrink());
      flow.ads.dispose();
      await CoreAds.dispose();
    });
  });

  test(
    'preloadNative and preloadScenario respect enabled config branches',
    () async {
      final source = adConfigJson(
        full: {
          'inter_home': {
            'type': 'inter',
            'ad_type': 'inter_then_native',
            'step': 2,
          },
          'native_off': {
            'type': 'native',
            'ad_type': 'native',
            'enable': false,
            'template': 'Big1',
          },
          'native_full_onboarding': {
            'type': 'onboarding',
            'ad_type': 'native',
            'template': 'Full1',
            'pages': [2],
          },
        },
      );
      final repository = _RecordingPreloadRepository();
      final ads = repositoryController(source, repository);
      expect((await ads.initialize()).isSuccess, isTrue);

      final native = await ads.preloadNative('inter_home');
      expect(native.keys.map((placement) => placement.key), [
        'inter_home.native_inter',
      ]);
      expect(repository.loadedKeys, ['inter_home.native_inter']);

      final scenario = await ads.preloadScenario('inter_home');
      expect(scenario.keys.map((placement) => placement.key), [
        'inter_home.inter',
        'inter_home.native_inter',
      ]);
      expect(scenario.values.every((result) => result.isSuccess), isTrue);
      expect(
        (await ads.coordinator.showInterstitial('inter_home') as AdFailed<void>)
            .failure
            .code,
        'step_count_skipped',
      );

      final fullOnboarding = await ads.preloadNative('native_full_onboarding');
      expect(fullOnboarding.keys.map((placement) => placement.key), [
        'native_full_onboarding.native',
      ]);
      final loadedCount = repository.loadedKeys.length;
      expect(await ads.preloadNative('native_off'), isEmpty);
      expect(await ads.preloadScenario('native_off'), isEmpty);
      expect(repository.loadedKeys.length, loadedCount);

      ads.dispose();
      await CoreAds.dispose();
    },
  );

  test(
    'preload skips profile off and full onboarding without selected pages',
    () async {
      final offSource = adConfigJson(
        adsProfile: 0,
        full: {
          'inter_home': {'type': 'inter', 'ad_type': 'inter_then_native'},
        },
      );
      final off = controller(offSource, scenario: AdScriptScenario.off);
      expect(await off.preloadScenario('inter_home'), isEmpty);
      expect(await off.preloadNative('inter_home'), isEmpty);
      off.dispose();

      final emptyPagesSource = adConfigJson(
        full: {
          'native_full_onboarding': {
            'type': 'onboarding',
            'ad_type': 'native',
            'template': 'Full1',
          },
        },
      );
      final noPages = controller(emptyPagesSource);
      expect(await noPages.preloadScenario('native_full_onboarding'), isEmpty);
      expect(await noPages.preloadNative('native_full_onboarding'), isEmpty);
      noPages.dispose();

      final basicOffSource = adConfigJson(
        adsProfile: 2,
        full: {
          'native_splash': {
            'type': 'native',
            'ad_type': 'native',
            'template': 'Big1',
          },
        },
        basic: {
          'native_splash': {
            'type': 'native',
            'ad_type': 'native',
            'enable': false,
            'template': 'Big1',
          },
        },
      );
      final basicOff = controller(
        basicOffSource,
        scenario: AdScriptScenario.basic,
      );
      expect(await basicOff.preloadNative('native_splash'), isEmpty);
      basicOff.dispose();
    },
  );

  for (final preload in [true, false]) {
    testWidgets(
      'native starts loading during inter show when preloadNextAd is $preload',
      (tester) async {
        final source = adConfigJson(
          full: {
            'inter_home': {'type': 'inter', 'ad_type': 'inter_then_native'},
          },
        );
        final repository = _NextNativePreloadRepository();
        final ads = repositoryController(source, repository);
        expect((await ads.initialize()).isSuccess, isTrue);

        AdScenarioShowResult? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => FilledButton(
                  onPressed: () async {
                    result = preload
                        ? await ads.showFullscreenAds(context, 'inter_home')
                        : await ads.showFullscreenAds(
                            context,
                            'inter_home',
                            preloadNextAd: false,
                          );
                  },
                  child: const Text('Show scenario'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Show scenario'));
        await tester.pump();
        expect(repository.interstitialShows, 1);
        expect(repository.nativeNetworkLoads, preload ? 1 : 0);
        expect(find.byType(AdsFullScreenNative), findsNothing);

        repository.finishInterstitial();
        await tester.pumpAndSettle();
        expect(find.byType(AdsFullScreenNative), findsOneWidget);
        expect(repository.nativeNetworkLoads, 1);

        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();
        expect(result?.nativeAdShown, isTrue);

        await tester.pumpWidget(const SizedBox.shrink());
        ads.dispose();
        await CoreAds.dispose();
      },
    );
  }

  testWidgets('native backdrop opens under the inter, the native takes it '
      'over and closes without transitions', (tester) async {
    final source = adConfigJson(
      full: {
        'inter_home': {'type': 'inter', 'ad_type': 'inter_then_native'},
      },
    );
    final repository = _NextNativePreloadRepository();
    final ads = repositoryController(source, repository);
    expect((await ads.initialize()).isSuccess, isTrue);

    AdScenarioShowResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async =>
                  result = await ads.showFullscreenAds(context, 'inter_home'),
              child: const Text('Show scenario'),
            ),
          ),
        ),
      ),
    );

    // Inter báo hiện: màn nền đã phủ màn cũ (không hiệu ứng), chưa có native.
    await tester.tap(find.text('Show scenario'));
    await tester.pump();
    expect(find.byType(FullScreenNativeBackdrop), findsOneWidget);
    expect(find.byType(AdsFullScreenNative), findsNothing);
    expect(find.text('Show scenario'), findsNothing);

    // Inter đóng: native hiện ngay trên màn nền, màn cũ không lộ ra.
    repository.finishInterstitial();
    await tester.pump();
    await tester.pump();
    expect(find.byType(AdsFullScreenNative), findsOneWidget);
    expect(find.text('Show scenario'), findsNothing);

    // Đóng native: về màn cũ ngay, không có hiệu ứng trượt ra.
    await tester.pump(const Duration(seconds: 6));
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(find.byType(AdsFullScreenNative), findsNothing);
    expect(find.byType(FullScreenNativeBackdrop), findsNothing);
    expect(find.text('Show scenario'), findsOneWidget);
    expect(result?.nativeAdShown, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  for (final withLoading in [true, false]) {
    testWidgets('native still loading when the inter closes waits on '
        '${withLoading ? 'the backdrop with loading' : 'the old screen'}', (
      tester,
    ) async {
      final source = adConfigJson(
        full: {
          'inter_home': {'type': 'inter', 'ad_type': 'inter_then_native'},
        },
      );
      final repository = _SlowLoadRepository({
        AdType.native: const Duration(seconds: 2),
      })..reportLoadedAsReady = true;
      final ads = repositoryController(source, repository);
      expect((await ads.initialize()).isSuccess, isTrue);

      AdScenarioShowResult? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () async => result = await ads.showFullscreenAds(
                  context,
                  'inter_home',
                  loading: withLoading ? const Text('Loading') : null,
                ),
                child: const Text('Show'),
              ),
            ),
          ),
        ),
      );

      // Inter hiện rồi đóng ngay, native còn 2 giây nữa mới về.
      await tester.tap(find.text('Show'));
      await tester.pump();
      expect(repository.interstitialShows, 1);
      expect(find.byType(AdsFullScreenNative), findsNothing);
      if (withLoading) {
        expect(find.text('Loading'), findsOneWidget);
        expect(find.text('Show'), findsNothing);
      } else {
        // Không có màn loading: không để màn nền trống, chờ trên màn cũ.
        expect(find.byType(FullScreenNativeBackdrop), findsNothing);
        expect(find.text('Show'), findsOneWidget);
      }

      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.byType(AdsFullScreenNative), findsOneWidget);

      // Fake chờ 2 giây ở cả lần AdsNative tải lại, rồi mới tới đếm ngược.
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 6));
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(find.text('Show'), findsOneWidget);
      expect(result?.nativeAdShown, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      ads.dispose();
      await CoreAds.dispose();
    });
  }

  testWidgets('onboarding native appears after the pages the app passes', (
    tester,
  ) async {
    // Nhận diện theo `type: onboarding`, không phụ thuộc tên placement.
    const key = 'ob_full_page';
    final source = adConfigJson(
      full: {
        key: {
          'type': 'onboarding',
          'ad_type': 'native',
          'template': 'Full1',
          'pages': [2],
        },
        'inter_home': {'type': 'inter', 'ad_type': 'inter'},
      },
    );
    final ads = repositoryController(source, _ScenarioRepository());
    expect((await ads.initialize()).isSuccess, isTrue);

    final results = <AdScenarioShowResult>[];
    var page = 1;
    late BuildContext pageContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async => results.add(
                await ads.showOnboardingAds(
                  pageContext = context,
                  key,
                  page: page,
                ),
              ),
              child: const Text('Next onboarding'),
            ),
          ),
        ),
      ),
    );
    Future<void> finishPage(int finished) async {
      page = finished;
      await tester.tap(find.text('Next onboarding'));
      await tester.pumpAndSettle();
    }

    await finishPage(1);
    expect(find.byType(AdsFullScreenNative), findsNothing);
    expect(results.single.nativeAdShown, isFalse);

    await finishPage(2);
    expect(find.byType(AdsFullScreenNative), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(results.last.nativeAdShown, isTrue);

    await finishPage(3);
    expect(find.byType(AdsFullScreenNative), findsNothing);
    expect(results.last.nativeAdShown, isFalse);

    // Vuốt lùi về trang 2 rồi đi tiếp: base không tự đếm, so đúng số trang.
    await finishPage(2);
    expect(find.byType(AdsFullScreenNative), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Nhầm hàm: placement onboarding không đi qua showFullscreenAds, và
    // showOnboardingAds không nhận placement loại khác.
    expect(() => ads.showFullscreenAds(pageContext, key), throwsArgumentError);
    expect(
      () => ads.showOnboardingAds(pageContext, 'inter_home', page: 1),
      throwsArgumentError,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  test('remote update changes a custom native template', () async {
    String config(String template, String color) => adConfigJson(
      full: {
        'native_splash': {
          'type': 'native',
          'ad_type': 'native',
          'template': template,
        },
      },
      templates: {
        template: {'base': 'Big2', 'cta_bg': color},
      },
    );
    final ads = controller(config('setting_blue', '#112233'));
    expect((await ads.initialize()).isSuccess, isTrue);
    AdPlacement placement() => ads.resolve('native_splash').native!.placement;
    expect(placement().nativeFactoryId, 'Big2');
    expect(
      placement().nativeStyle!.values[NativeAdStyleKeys.ctaBackground],
      '#112233',
    );

    expect(
      (await ads.applyRemoteJson(config('setting_amber', '#FFC107'))).isSuccess,
      isTrue,
    );
    expect(placement().nativeFactoryId, 'Big2');
    expect(
      placement().nativeStyle!.values[NativeAdStyleKeys.ctaBackground],
      '#FFC107',
    );
    ads.dispose();
  });
}

class _ScenarioRepository implements AdsRepository {
  int interstitialShows = 0;

  /// Loại ad tải thất bại (no fill).
  final Set<AdType> failLoadTypes = {};

  @override
  Future<AdResult<void>> initialize() async => const AdResult.success(null);

  /// Key của các lần gọi load, theo thứ tự.
  final List<String> loadedKeys = [];

  /// Placement của các lần gọi load (kèm style native), theo thứ tự.
  final List<AdPlacement> loadedPlacements = [];

  /// Key của các lần xoá ad.
  final List<String> clearedKeys = [];

  /// Bật thì placement đã tải xong báo `ready` (cho luồng chỉ hiện ad có sẵn,
  /// như nút Continue của màn Welcome Back mặc định).
  bool reportLoadedAsReady = false;
  final Set<AdPlacement> _loaded = {};

  @override
  AdLoadStatus getStatus(AdPlacement placement) =>
      reportLoadedAsReady && _loaded.contains(placement)
      ? AdLoadStatus.ready
      : AdLoadStatus.idle;

  /// Key của các lần hiện inter bỏ qua khoảng nghỉ.
  final List<String> ignoreCooldownShows = [];

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async {
    loadedKeys.add(placement.key);
    loadedPlacements.add(placement);
    if (failLoadTypes.contains(placement.type)) {
      return const AdResult.failure(
        AdFailure(code: 'no_fill', message: 'No fill'),
      );
    }
    _loaded.add(placement);
    return const AdResult.success(null);
  }

  @override
  Widget nativeAd(AdPlacement placement) => const SizedBox.expand();

  @override
  Future<AdResult<void>> showInterstitial(
    AdPlacement placement, {
    void Function()? onShown,
    bool ignoreCooldown = false,
  }) async {
    interstitialShows++;
    _loaded.remove(placement);
    if (ignoreCooldown) ignoreCooldownShows.add(placement.key);
    onShown?.call();
    return const AdResult.success(null);
  }

  int appOpenShows = 0;

  @override
  Future<AdResult<void>> showAppOpen(
    AdPlacement placement, {
    void Function()? onShown,
  }) async {
    appOpenShows++;
    onShown?.call();
    return const AdResult.success(null);
  }

  @override
  bool canShow(AdPlacement placement) =>
      !failLoadTypes.contains(placement.type);

  /// Ghi nhận cooldown của luồng: placement bị chặn và lần hiện native full.
  final Set<String> blockedGapKeys = {};
  final List<String> markedShown = [];

  @override
  bool canAttemptShow(AdPlacement placement) =>
      !blockedGapKeys.contains(placement.key);

  @override
  void markFullscreenShown(AdPlacement placement) =>
      markedShown.add('${placement.type.name}:${placement.key}');

  @override
  Future<void> clear(AdPlacement placement) async {
    clearedKeys.add(placement.key);
  }

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Inter báo đã gọi show nhưng không phủ màn (adapter lỗi).
class _NotCoveredRepository extends _ScenarioRepository {
  @override
  Future<AdResult<void>> showInterstitial(
    AdPlacement placement, {
    void Function()? onShown,
    bool ignoreCooldown = false,
  }) async {
    interstitialShows++;
    // SDK báo đã hiện nhưng không phủ màn.
    onShown?.call();
    return const AdResult.failure(AdFailure.notCovered());
  }
}

/// Loại ad trong [loadDelays] chưa sẵn sàng cho tới khi tải xong (mất từng
/// ấy thời gian); show xong thì phải tải lại.
class _SlowLoadRepository extends _ScenarioRepository {
  _SlowLoadRepository(this.loadDelays);

  final Map<AdType, Duration> loadDelays;
  final Set<AdPlacement> _ready = {};

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async {
    final delay = loadDelays[placement.type];
    if (delay != null) await Future<void>.delayed(delay);
    final result = await super.load(placement, bannerConfig: bannerConfig);
    if (result.isSuccess) _ready.add(placement);
    return result;
  }

  @override
  bool canShow(AdPlacement placement) =>
      (!loadDelays.containsKey(placement.type) || _ready.contains(placement)) &&
      super.canShow(placement);

  @override
  Future<AdResult<void>> showInterstitial(
    AdPlacement placement, {
    void Function()? onShown,
    bool ignoreCooldown = false,
  }) {
    _ready.remove(placement);
    return super.showInterstitial(placement, onShown: onShown);
  }
}

class _DeferredScenarioRepository extends _ScenarioRepository {
  final Completer<AdResult<void>> _loadCompleter = Completer<AdResult<void>>();
  final Completer<AdResult<void>> _showCompleter = Completer<AdResult<void>>();
  AdLoadStatus status = AdLoadStatus.idle;
  void Function()? onShown;

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) {
    status = AdLoadStatus.loading;
    return _loadCompleter.future;
  }

  void completeLoad() {
    status = AdLoadStatus.ready;
    _loadCompleter.complete(const AdResult.success(null));
  }

  void failLoad() {
    status = AdLoadStatus.failed;
    _loadCompleter.complete(
      const AdResult.failure(
        AdFailure(code: 'test_load_failed', message: 'Test load failure'),
      ),
    );
  }

  @override
  Future<AdResult<void>> showInterstitial(
    AdPlacement placement, {
    void Function()? onShown,
    bool ignoreCooldown = false,
  }) {
    interstitialShows++;
    this.onShown = onShown;
    return _showCompleter.future;
  }

  void markShown() {
    onShown?.call();
  }

  void completeShow() {
    _showCompleter.complete(const AdResult.success(null));
  }

  @override
  AdLoadStatus getStatus(AdPlacement placement) => status;

  @override
  bool canShow(AdPlacement placement) => status == AdLoadStatus.ready;
}

class _NextNativePreloadRepository extends _ScenarioRepository {
  final Completer<AdResult<void>> _interstitialComplete =
      Completer<AdResult<void>>();
  bool _nativeReady = false;
  int nativeNetworkLoads = 0;

  @override
  AdLoadStatus getStatus(AdPlacement placement) =>
      placement.type == AdType.native && !_nativeReady
      ? AdLoadStatus.idle
      : AdLoadStatus.ready;

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async {
    if (placement.type == AdType.native && !_nativeReady) {
      nativeNetworkLoads++;
      _nativeReady = true;
    }
    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> showInterstitial(
    AdPlacement placement, {
    void Function()? onShown,
    bool ignoreCooldown = false,
  }) {
    interstitialShows++;
    onShown?.call();
    return _interstitialComplete.future;
  }

  void finishInterstitial() {
    _interstitialComplete.complete(const AdResult.success(null));
  }
}

/// Ghi key của các lần load (`loadedKeys` của lớp cha).
class _RecordingPreloadRepository extends _ScenarioRepository {}
