import 'dart:async';

import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/consent/consent_manager.dart';
import 'package:core_ads/src/core/network/ads_network.dart';
import 'package:core_ads/src/data/repositories/ads_repository_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/ad_config_json.dart';

/// `CoreAdSlot.onStatusChanged`: app nghe trạng thái native của một ô (vd nút
/// Next của trang Onboarding chờ native có kết quả).
void main() {
  tearDown(AdsNetwork.instance.debugReset);

  const key = 'native_onboarding_1';

  AdScenarioController controller(
    _GatedService service, {
    bool enabled = true,
  }) => AdScenarioController(
    initialScript: AdScript.parse(
      adConfigJson(
        full: {
          key: {
            'type': 'native',
            'ad_type': 'native',
            'template': 'Big1',
            'enable': enabled,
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

  /// Ô nằm trong một màn có `setState` theo trạng thái, như nút Next của app:
  /// callback gọi `setState` không được lỗi "setState during build".
  Future<List<AdSlotStatus>> pumpSlot(
    WidgetTester tester,
    AdScenarioController ads,
  ) async {
    final statuses = <AdSlotStatus>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                Text('status: ${statuses.lastOrNull?.name}'),
                Expanded(
                  child: CoreAdSlot(
                    controller: ads,
                    placementKey: key,
                    onStatusChanged: (status) =>
                        setState(() => statuses.add(status)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return statuses;
  }

  Future<void> cleanUp(WidgetTester tester, AdScenarioController ads) async {
    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  }

  testWidgets('pending until the ads are usable, then loading → loaded → '
      'shown', (tester) async {
    final service = _GatedService();
    final ads = controller(service);
    final statuses = await pumpSlot(tester, ads);
    await tester.pump();
    expect(statuses, [AdSlotStatus.pending]);
    expect(find.text('status: pending'), findsOneWidget);

    expect((await ads.initialize()).isSuccess, isTrue);
    await tester.pump();
    await tester.pump();
    expect(statuses, [AdSlotStatus.pending, AdSlotStatus.loading]);
    expect(service.loads, 1);

    service.finish(const AdResult.success(null));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(statuses, [
      AdSlotStatus.pending,
      AdSlotStatus.loading,
      AdSlotStatus.loaded,
      AdSlotStatus.shown,
    ]);
    expect(find.text('status: shown'), findsOneWidget);

    await cleanUp(tester, ads);
  });

  testWidgets('a failed load reports unavailable', (tester) async {
    final service = _GatedService();
    final ads = controller(service);
    expect((await ads.initialize()).isSuccess, isTrue);
    final statuses = await pumpSlot(tester, ads);
    await tester.pump();
    expect(statuses, [AdSlotStatus.loading]);

    service.finish(
      const AdResult.failure(AdFailure(code: 'no_fill', message: 'No fill')),
    );
    await tester.pump();
    await tester.pump();
    expect(statuses, [AdSlotStatus.loading, AdSlotStatus.unavailable]);

    await cleanUp(tester, ads);
  });

  testWidgets('a turned off placement reports unavailable and loads nothing', (
    tester,
  ) async {
    final service = _GatedService();
    final ads = controller(service, enabled: false);
    expect((await ads.initialize()).isSuccess, isTrue);
    final statuses = await pumpSlot(tester, ads);
    await tester.pump();
    expect(statuses, [AdSlotStatus.unavailable]);
    expect(service.loads, 0);

    await cleanUp(tester, ads);
  });

  testWidgets('Wi-Fi without internet still sends the request: loading, '
      'so the app keeps waiting for the native', (tester) async {
    AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);
    final service = _GatedService();
    final ads = controller(service);
    expect((await ads.initialize()).isSuccess, isTrue);
    final statuses = await pumpSlot(tester, ads);
    await tester.pump();
    await tester.pump();
    expect(statuses, [AdSlotStatus.loading]);
    expect(service.loads, 1);

    service.finish(const AdResult.success(null));
    await tester.pump();
    await tester.pump();
    expect(statuses.last, isNot(AdSlotStatus.unavailable));

    await cleanUp(tester, ads);
  });

  testWidgets('shown waits until the platform view has drawn the native', (
    tester,
  ) async {
    final service = _DrawGatedService();
    final ads = controller(service);
    expect((await ads.initialize()).isSuccess, isTrue);
    final statuses = await pumpSlot(tester, ads);
    await tester.pump();
    service.finish(const AdResult.success(null));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    // Flutter đã thấy ô, view nền tảng chưa vẽ: chưa phải shown, shimmer
    // vẫn phủ lên ad để ô không trống.
    expect(statuses, [AdSlotStatus.loading, AdSlotStatus.loaded]);
    expect(service.drawWaits, 1);
    expect(find.byKey(_adKey), findsOneWidget);
    expect(find.byType(NativeAdShimmer), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 500));
    expect(statuses.last, AdSlotStatus.loaded);
    expect(service.drawWaits, 1);
    expect(find.byType(NativeAdShimmer), findsOneWidget);

    service.drawn.complete(true);
    await tester.pump();
    expect(statuses, [
      AdSlotStatus.loading,
      AdSlotStatus.loaded,
      AdSlotStatus.shown,
    ]);
    expect(find.byType(NativeAdShimmer), findsNothing);
    expect(find.byKey(_adKey), findsOneWidget);

    await cleanUp(tester, ads);
  });

  testWidgets('shown still comes after 2 s when the draw is never reported', (
    tester,
  ) async {
    final service = _DrawGatedService();
    final ads = controller(service);
    expect((await ads.initialize()).isSuccess, isTrue);
    final statuses = await pumpSlot(tester, ads);
    await tester.pump();
    service.finish(const AdResult.success(null));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1900));
    expect(statuses.last, AdSlotStatus.loaded);
    expect(find.byType(NativeAdShimmer), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 200));
    expect(statuses.last, AdSlotStatus.shown);
    expect(find.byType(NativeAdShimmer), findsNothing);

    await cleanUp(tester, ads);
  });

  testWidgets('no network at all reports unavailable', (tester) async {
    AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);
    final service = _GatedService();
    final ads = controller(service);
    expect((await ads.initialize()).isSuccess, isTrue);
    final statuses = await pumpSlot(tester, ads);
    await tester.pump();
    await tester.pump();
    expect(statuses, [AdSlotStatus.loading, AdSlotStatus.unavailable]);
    expect(service.loads, 0);

    await cleanUp(tester, ads);
  });
}

/// Widget service trả cho ad đã tải.
const _adKey = Key('native ad');

/// Như [_GatedService], thêm báo vẽ của nền tảng: chờ tới khi test hoàn tất
/// [drawn]; đếm số lần ô hỏi.
class _DrawGatedService extends _GatedService implements NativeAdDrawn {
  final drawn = Completer<bool?>();
  int drawWaits = 0;

  @override
  Future<bool?> nativeDrawn(AdPlacement placement) {
    drawWaits++;
    return drawn.future;
  }
}

/// Lượt tải chờ tới khi test gọi [finish]; đếm số lượt tải.
class _GatedService implements AdsService {
  int loads = 0;
  Completer<AdResult<void>>? _load;

  void finish(AdResult<void> result) => _load!.complete(result);

  @override
  Future<AdResult<void>> initialize(AdsConfig config) async =>
      const AdResult.success(null);

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) {
    loads++;
    return (_load = Completer<AdResult<void>>()).future;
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
  Widget nativeAd(AdPlacement placement) => const SizedBox.expand(key: _adKey);

  @override
  Future<void> clear(AdPlacement placement) async {}

  @override
  Future<void> clearType(AdType type) async {}

  @override
  Future<void> dispose() async {}
}
