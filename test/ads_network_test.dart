import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/core/network/ads_network.dart';
import 'package:core_ads/src/data/repositories/ads_repository_impl.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(AdsNetwork.instance.debugReset);

  Future<(AdsRepositoryImpl, _RecordingService)> newRepository() async {
    final service = _RecordingService();
    final repository = AdsRepositoryImpl(config: _config(), service: service);
    expect((await repository.initialize()).isSuccess, isTrue);
    return (repository, service);
  }

  group('AdsNetworkStatus', () {
    test('isOnline is never true without a network', () {
      const status = AdsNetworkStatus(hasInternet: false, isOnline: true);
      expect(status.isOnline, isFalse);
      expect(status, AdsNetworkStatus.offline);
    });

    test('defaults to online before any platform reading', () {
      expect(AdsNetwork.instance.hasInternet, isTrue);
      expect(AdsNetwork.instance.isOnline, isTrue);
    });

    test('notifies listeners only when the status changes', () {
      var calls = 0;
      void listener() => calls++;
      AdsNetwork.instance.addListener(listener);
      addTearDown(() => AdsNetwork.instance.removeListener(listener));

      AdsNetwork.instance.debugOverride(AdsNetworkStatus.online);
      expect(calls, 0);
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);
      expect(calls, 1);
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);
      expect(calls, 2);
    });
  });

  group('offline: no request', () {
    for (final placement in _placements) {
      test(
        '${placement.type.name} fails with offline, service not called',
        () async {
          final (repository, service) = await newRepository();
          AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);

          final result = await repository.load(placement);

          expect(_code(result), 'offline');
          expect(service.loads, isEmpty);
          expect(repository.getStatus(placement), AdLoadStatus.failed);
        },
      );
    }

    test('network without internet still sends the request', () async {
      // Máy có internet mà hệ thống chưa xác nhận: vẫn phải tải được.
      final (repository, service) = await newRepository();
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);

      final result = await repository.load(_inter);

      expect(result.isSuccess, isTrue);
      expect(service.loads, [_inter]);
    });

    test(
      'back online loads at once (offline does not count as no fill)',
      () async {
        final (repository, service) = await newRepository();
        AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);
        expect(_code(await repository.load(_native)), 'offline');

        AdsNetwork.instance.debugOverride(AdsNetworkStatus.online);
        final result = await repository.load(_native);

        expect(result.isSuccess, isTrue);
        expect(service.loads, [_native]);
      },
    );

    test('an ad loaded before going offline still shows', () async {
      // Chỉ chặn request, không chặn hiện ad đã nằm sẵn.
      final (repository, service) = await newRepository();
      expect((await repository.load(_inter)).isSuccess, isTrue);
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);

      final shown = await repository.showInterstitial(_inter);

      expect(shown.isSuccess, isTrue);
      expect(service.shows, [_inter]);
    });

    test('preload after show is not sent while offline', () async {
      const placement = AdPlacement(
        key: 'inter_preload',
        type: AdType.interstitial,
        preloadAfterShow: true,
      );
      final (repository, service) = await newRepository();
      expect((await repository.load(placement)).isSuccess, isTrue);
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);

      expect((await repository.showInterstitial(placement)).isSuccess, isTrue);
      await Future<void>.delayed(Duration.zero);

      expect(service.loads, [placement]);
    });
  });

  group('debug simulation', () {
    test('offline blocks requests like airplane mode', () async {
      final (repository, service) = await newRepository();
      CoreAds.debugNetworkSimulation = AdsNetworkSimulation.offline;

      expect(AdsNetwork.instance.hasInternet, isFalse);
      expect(_code(await repository.load(_banner)), 'offline');
      expect(service.loads, isEmpty);

      CoreAds.debugNetworkSimulation = AdsNetworkSimulation.off;
      expect((await repository.load(_banner)).isSuccess, isTrue);
      expect(service.loads, [_banner]);
    });

    testWidgets('no internet hangs the load 20 s, then fails', (tester) async {
      final (repository, service) = await newRepository();
      CoreAds.debugNetworkSimulation = AdsNetworkSimulation.noInternet;
      expect(AdsNetwork.instance.hasInternet, isTrue);
      expect(AdsNetwork.instance.isOnline, isFalse);

      AdResult<void>? result;
      repository.load(_native).then((value) => result = value);
      await tester.pump(const Duration(seconds: 19));
      expect(result, isNull);
      await tester.pump(const Duration(seconds: 1));

      expect(_code(result), 'network_error');
      expect(service.loads, isEmpty);
    });
  });
}

String? _code(AdResult<void>? result) => switch (result) {
  AdFailed<void>(:final failure) => failure.code,
  _ => null,
};

const _banner = AdPlacement(key: 'banner', type: AdType.banner);
const _inter = AdPlacement(key: 'inter', type: AdType.interstitial);
const _native = AdPlacement(key: 'native', type: AdType.native);
const _placements = [
  _banner,
  _inter,
  _native,
  AdPlacement(key: 'app_open', type: AdType.appOpen),
  AdPlacement(key: 'reward', type: AdType.rewarded),
  AdPlacement(key: 'reward_inter', type: AdType.rewardedInterstitial),
];

AdsConfig _config() => AdsConfig(
  environment: AdsEnvironment.test,
  adUnitIds: AdUnitIds({
    for (final placement in _placements) placement: placement.key,
    const AdPlacement(
      key: 'inter_preload',
      type: AdType.interstitial,
      preloadAfterShow: true,
    ): 'inter_preload',
  }),
);

/// Service ghi lại các lần gọi SDK.
class _RecordingService implements AdsService {
  final List<AdPlacement> loads = [];
  final List<AdPlacement> shows = [];

  @override
  Future<AdResult<void>> initialize(AdsConfig config) async =>
      const AdResult.success(null);

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async {
    loads.add(placement);
    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> show(
    AdPlacement placement, {
    void Function()? onShown,
  }) async {
    shows.add(placement);
    onShown?.call();
    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> showRewarded({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) => show(placement);

  @override
  Future<AdResult<void>> showRewardedInterstitial({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) => show(placement);

  @override
  Widget banner(AdPlacement placement) => const SizedBox.shrink();

  @override
  Widget nativeAd(AdPlacement placement) => const SizedBox.shrink();

  @override
  Future<void> clear(AdPlacement placement) async {}

  @override
  Future<void> clearType(AdType type) async {}

  @override
  Future<void> dispose() async {}
}
