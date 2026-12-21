import 'dart:async';

import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/consent/consent_manager.dart';
import 'package:core_ads/src/core/network/ads_network.dart';
import 'package:core_ads/src/data/repositories/ads_repository_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/ad_config_json.dart';

/// Native toàn màn giữa các trang Onboarding, chạy với repository thật
/// (`NativeManager`, cache, dọn cache khi widget bị huỷ).
void main() {
  const key = 'native_full_onboarding';

  AdScenarioController controller(_CountingService service) =>
      AdScenarioController(
        initialScript: AdScript.parse(
          adConfigJson(
            full: {
              key: {
                'type': 'onboarding',
                'ad_type': 'native',
                'template': 'Full1',
                'pages': [1, 2],
              },
            },
          ),
        ),
        resolveAdUnitIds: (name, type) => [name],
        buildAdsConfig: (ids) =>
            AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
        initializeAds: (config) => CoreAds.initialize(
          config,
          repository: AdsRepositoryImpl(
            config: config,
            service: service,
            consentManager: ConsentManager(),
          ),
        ),
      );

  Future<void> closeNative(WidgetTester tester) async {
    for (var i = 0; i < 10 && find.text('Next').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.tap(find.text('Next'));
  }

  for (final appAlsoPreloads in [false, true]) {
    testWidgets('the app preloads the first native, then the package preloads '
        'the next page in pages once the native is gone '
        '(app also preloads: $appAlsoPreloads)', (tester) async {
      final service = _CountingService();
      final ads = controller(service);
      expect((await ads.initialize()).isSuccess, isTrue);
      final placement = ads.resolve(key).native!.placement;

      var page = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () async {
                  await ads.showOnboardingAds(
                    context,
                    key,
                    page: page,
                    loading: const Text('Ad is loading'),
                  );
                  // App cũ tự tải sẵn ngay khi native đóng: không tải đôi.
                  if (appAlsoPreloads) await ads.preloadScenario(key);
                },
                child: const Text('Go'),
              ),
            ),
          ),
        ),
      );
      // Lần đầu do app gọi.
      unawaited(ads.preloadNative(key));
      await tester.pump(const Duration(seconds: 1));
      expect(service.loads, 1);

      await tester.tap(find.text('Go'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(AdsFullScreenNative), findsOneWidget);
      await closeNative(tester);
      await tester.pump();
      await tester.pump();
      // Ad cũ đã dọn; package tải ad mới cho trang 2.
      expect(service.loads, 2);
      await tester.pump(const Duration(seconds: 1));
      expect(CoreAds.getStatus(placement), AdLoadStatus.ready);

      // Trang 2: native có sẵn, hiện ngay, không tải lại, không màn loading.
      page = 2;
      await tester.tap(find.text('Go'));
      await tester.pump();
      expect(find.byType(AdsFullScreenNative), findsOneWidget);
      expect(find.text('Go'), findsNothing);
      expect(service.loads, 2);

      await closeNative(tester);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      if (!appAlsoPreloads) {
        // Trang 2 là trang cuối trong pages: package không tải thêm.
        expect(service.loads, 2);
        // Trang ngoài pages: không hiện, không tải.
        page = 3;
        await tester.tap(find.text('Go'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(AdsFullScreenNative), findsNothing);
        expect(service.loads, 2);
      }

      await tester.pumpWidget(const SizedBox.shrink());
      ads.dispose();
      await CoreAds.dispose();
    });
  }

  testWidgets(
    'native chưa có impression thì giữ cho trang sau, không tải lại',
    (tester) async {
      final service = _CountingService(impressOnRender: false);
      final ads = controller(service);
      expect((await ads.initialize()).isSuccess, isTrue);
      final placement = ads.resolve(key).native!.placement;
      var page = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () =>
                    ads.showOnboardingAds(context, key, page: page),
                child: const Text('Go'),
              ),
            ),
          ),
        ),
      );
      unawaited(ads.preloadNative(key));
      await tester.pump(const Duration(seconds: 1));
      expect(service.loads, 1);

      await tester.tap(find.text('Go'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(AdsFullScreenNative), findsOneWidget);
      await closeNative(tester);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      // Ad chưa được tính impression: vẫn nằm cache, package không tải thêm.
      expect(service.loads, 1);
      expect(CoreAds.getStatus(placement), AdLoadStatus.ready);

      page = 2;
      await tester.tap(find.text('Go'));
      await tester.pump();
      expect(find.byType(AdsFullScreenNative), findsOneWidget);
      expect(service.loads, 1);

      await closeNative(tester);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(const SizedBox.shrink());
      ads.dispose();
      await CoreAds.dispose();
    },
  );

  testWidgets('a turned off onboarding placement is never preloaded', (
    tester,
  ) async {
    final service = _CountingService();
    final ads = AdScenarioController(
      initialScript: AdScript.parse(
        adConfigJson(
          full: {
            key: {
              'type': 'onboarding',
              'ad_type': 'native',
              'enable': false,
              'pages': [1, 2],
            },
          },
        ),
      ),
      resolveAdUnitIds: (name, type) => [name],
      buildAdsConfig: (ids) =>
          AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
      initializeAds: (config) => CoreAds.initialize(
        config,
        repository: AdsRepositoryImpl(
          config: config,
          service: service,
          consentManager: ConsentManager(),
        ),
      ),
    );
    expect((await ads.initialize()).isSuccess, isTrue);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => FilledButton(
            onPressed: () => ads.showOnboardingAds(context, key, page: 1),
            child: const Text('Go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Go'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(AdsFullScreenNative), findsNothing);
    expect(service.loads, 0);

    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  testWidgets('a native still loading waits on the backdrop: loading goes '
      'straight to the native, the page never shows in between', (
    tester,
  ) async {
    final service = _CountingService();
    final ads = controller(service);
    expect((await ads.initialize()).isSuccess, isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => ads.showOnboardingAds(
                context,
                key,
                page: 1,
                loading: const Text('Ad is loading'),
                // App làm việc bất đồng bộ ngay trước khi ad hiện.
                onAdReady: () =>
                    Future<void>.delayed(const Duration(milliseconds: 50)),
              ),
              child: const Text('Go'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Go'));
    final screens = <String>[];
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final screen = find.text('Go').evaluate().isNotEmpty
          ? 'page'
          : find.byType(AdsFullScreenNative).evaluate().isNotEmpty
          ? 'native'
          : find.text('Ad is loading').evaluate().isNotEmpty
          ? 'loading'
          : 'other';
      if (screens.isEmpty || screens.last != screen) screens.add(screen);
    }
    expect(screens, ['loading', 'native']);

    await closeNative(tester);
    // Khung gỡ native, rồi lệnh tải trước (nếu có) của app chạy xong.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  });

  group('ads not usable yet (still initializing)', () {
    tearDown(AdsNetwork.instance.debugReset);

    /// Controller mà lần khởi tạo chờ [gate], như lúc SDK còn đang khởi tạo
    /// (hoặc khởi tạo lỗi, đang chờ thử lại) khi user tới trang native.
    AdScenarioController slowController(
      _CountingService service,
      Completer<void> gate,
    ) => AdScenarioController(
      initialScript: AdScript.parse(
        adConfigJson(
          full: {
            key: {
              'type': 'onboarding',
              'ad_type': 'native',
              'template': 'Full1',
              'pages': [1, 2],
            },
          },
        ),
      ),
      resolveAdUnitIds: (name, type) => [name],
      buildAdsConfig: (ids) =>
          AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
      initializeAds: (config) async {
        await gate.future;
        return CoreAds.initialize(
          config,
          repository: AdsRepositoryImpl(
            config: config,
            service: service,
            consentManager: ConsentManager(),
          ),
        );
      },
    );

    Future<AdScenarioShowResult? Function()> tapGo(
      WidgetTester tester,
      AdScenarioController ads,
    ) async {
      AdScenarioShowResult? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () async => result = await ads.showOnboardingAds(
                  context,
                  key,
                  page: 1,
                  loading: const Text('Ad is loading'),
                ),
                child: const Text('Go'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Go'));
      await tester.pump();
      return () => result;
    }

    testWidgets('the native page waits for init on the loading screen, then '
        'loads and shows the native', (tester) async {
      final service = _CountingService();
      final gate = Completer<void>();
      final ads = slowController(service, gate);
      unawaited(ads.initialize());
      final result = await tapGo(tester, ads);

      // Chưa khởi tạo xong: chưa tính là không có ad, chờ trên màn loading.
      await tester.pump(const Duration(seconds: 2));
      expect(result(), isNull);
      expect(find.text('Ad is loading'), findsOneWidget);
      expect(service.loads, 0);

      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(service.loads, 1);
      expect(find.byType(AdsFullScreenNative), findsOneWidget);

      await closeNative(tester);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(result()?.nativeAdShown, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      ads.dispose();
      await CoreAds.dispose();
    });

    testWidgets('still not usable after 3 s: the page is skipped', (
      tester,
    ) async {
      final service = _CountingService();
      final ads = slowController(service, Completer<void>());
      unawaited(ads.initialize());
      final result = await tapGo(tester, ads);

      await tester.pump(const Duration(milliseconds: 2900));
      expect(result(), isNull);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(result()?.nativeAdShown, isFalse);
      expect(result()?.nativeLoadFailure?.code, 'not_ready');
      expect(find.text('Ad is loading'), findsNothing);
      expect(find.text('Go'), findsOneWidget);
      expect(service.loads, 0);

      await tester.pumpWidget(const SizedBox.shrink());
      ads.dispose();
    });

    testWidgets('offline: no wait for init, the page is skipped right away', (
      tester,
    ) async {
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);
      final service = _CountingService();
      final ads = slowController(service, Completer<void>());
      unawaited(ads.initialize());
      final result = await tapGo(tester, ads);

      await tester.pump();
      expect(result()?.nativeAdShown, isFalse);
      expect(result()?.nativeLoadFailure?.code, 'offline');
      expect(find.text('Ad is loading'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      ads.dispose();
      // Lượt chờ khởi tạo của lượt tải (không ai chờ kết quả) hết giờ.
      await tester.pump(const Duration(seconds: 3));
    });
  });
}

/// Mỗi lần tải mất 400 ms; đếm số lần tải.
class _CountingService implements AdsService {
  _CountingService({this.impressOnRender = true});

  /// Native được dựng lên màn thì báo impression, như SDK khi ad hiện.
  final bool impressOnRender;

  int loads = 0;
  AdsConfig? _config;

  @override
  Future<AdResult<void>> initialize(AdsConfig config) async {
    _config = config;
    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async {
    loads++;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> show(
    AdPlacement placement, {
    void Function()? onShown,
  }) async => const AdResult.success(null);

  @override
  Future<AdResult<void>> showRewarded({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) async => const AdResult.success(null);

  @override
  Future<AdResult<void>> showRewardedInterstitial({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) async => const AdResult.success(null);

  @override
  Widget banner(AdPlacement placement) => const SizedBox.shrink();

  @override
  Widget nativeAd(AdPlacement placement) {
    if (impressOnRender) {
      scheduleMicrotask(
        () => _config?.callbacks.onImpression?.call(
          AdsEvent(placement: placement, network: AdNetwork.google),
        ),
      );
    }
    return const SizedBox.expand();
  }

  @override
  Future<void> clear(AdPlacement placement) async {}

  @override
  Future<void> clearType(AdType type) async {}

  @override
  Future<void> dispose() async {}
}
