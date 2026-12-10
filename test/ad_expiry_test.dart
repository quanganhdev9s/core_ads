import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/ads/interstitial/interstitial_manager.dart';
import 'package:core_ads/src/ads/native/native_manager.dart';
import 'package:core_ads/src/ads/rewarded/reward_manager.dart';
import 'package:core_ads/src/ads/rewarded_interstitial/rewarded_interstitial_manager.dart';
import 'package:core_ads/src/consent/consent_manager.dart';
import 'package:core_ads/src/core/fullscreen/fullscreen_ad_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Hạn dùng của ad đã tải mà chưa dùng: quá 1 giờ thì bỏ và tải lại.
void main() {
  late DateTime now;
  late _CountingAdsService service;

  setUp(() {
    now = DateTime(2026, 12, 10, 9);
    service = _CountingAdsService();
  });

  DateTime clock() => now;

  // Các manager toàn màn hình (inter, reward, reward inter) cùng một luật.
  final fullscreenManagers =
      <
        String,
        ({
          AdLoadStatus Function() status,
          bool Function() canShow,
          Future<AdResult<void>> Function() load,
          Future<AdResult<void>> Function() show,
        })
        Function(_CountingAdsService service, DateTime Function() now)
      >{
        'interstitial': (service, now) {
          final manager = InterstitialManager(
            service: service,
            consentManager: ConsentManager(),
            placement: const AdPlacement(
              key: 'inter_home.inter',
              type: AdType.interstitial,
            ),
            fullscreenAdController: FullscreenAdController(),
            preloadAfterShow: false,
            now: now,
          );
          return (
            status: () => manager.status,
            canShow: () => manager.canShow,
            load: manager.load,
            show: manager.show,
          );
        },
        'rewarded': (service, now) {
          final manager = RewardManager(
            service: service,
            consentManager: ConsentManager(),
            placement: const AdPlacement(
              key: 'reward_unlock.reward',
              type: AdType.rewarded,
            ),
            fullscreenAdController: FullscreenAdController(),
            preloadAfterShow: false,
            now: now,
          );
          return (
            status: () => manager.status,
            canShow: () => manager.canShow,
            load: manager.load,
            show: () => manager.show(onRewardEarned: () {}),
          );
        },
        'rewarded interstitial': (service, now) {
          final manager = RewardedInterstitialManager(
            service: service,
            consentManager: ConsentManager(),
            placement: const AdPlacement(
              key: 'reward_bonus.reward_inter',
              type: AdType.rewardedInterstitial,
            ),
            fullscreenAdController: FullscreenAdController(),
            preloadAfterShow: false,
            now: now,
          );
          return (
            status: () => manager.status,
            canShow: () => manager.canShow,
            load: manager.load,
            show: () => manager.show(onRewardEarned: () {}),
          );
        },
      };

  for (final MapEntry(key: name, value: create) in fullscreenManagers.entries) {
    group(name, () {
      test('keeps a loaded ad for 1 hour, then loads a fresh one', () async {
        final manager = create(service, clock);
        expect((await manager.load()).isSuccess, isTrue);
        expect(service.loads, 1);

        now = now.add(const Duration(minutes: 59));
        expect(manager.status(), AdLoadStatus.ready);
        expect(manager.canShow(), isTrue);
        expect((await manager.load()).isSuccess, isTrue);
        expect(service.loads, 1, reason: 'ad còn hạn thì không tải lại');

        now = now.add(const Duration(minutes: 1));
        expect(manager.status(), AdLoadStatus.idle);
        expect(manager.canShow(), isFalse);

        expect((await manager.load()).isSuccess, isTrue);
        expect(service.clears, 1, reason: 'ad quá hạn được giải phóng');
        expect(service.loads, 2);
        expect(manager.status(), AdLoadStatus.ready);
        expect(manager.canShow(), isTrue);
      });

      test('does not show an expired ad', () async {
        final manager = create(service, clock);
        await manager.load();
        now = now.add(const Duration(hours: 1));

        final result = await manager.show();
        expect((result as AdFailed<void>).failure.code, 'expired');
        expect(service.shows, 0);
        expect(service.clears, 1);
        expect(manager.status(), AdLoadStatus.idle);
      });

      test('a shown ad no longer counts toward the expiry', () async {
        final manager = create(service, clock);
        await manager.load();
        expect((await manager.show()).isSuccess, isTrue);

        now = now.add(const Duration(hours: 2));
        expect(manager.status(), AdLoadStatus.idle);
        expect((await manager.load()).isSuccess, isTrue);
        expect(service.clears, 0, reason: 'không còn ad cũ để bỏ');
        expect(service.loads, 2);
      });
    });
  }

  group('native', () {
    const placement = AdPlacement(
      key: 'native_home.native',
      type: AdType.native,
      nativeFactoryId: 'Big1',
    );

    NativeManager nativeManager() => NativeManager(
      service: service,
      consentManager: ConsentManager(),
      placement: placement,
      now: clock,
    );

    test('an ad not yet given to a widget expires after 1 hour', () async {
      final manager = nativeManager();
      await manager.load();

      now = now.add(const Duration(minutes: 59));
      expect(manager.status, AdLoadStatus.ready);
      now = now.add(const Duration(minutes: 1));
      expect(manager.status, AdLoadStatus.idle);
      expect(manager.hasCachedNativeAd, isFalse);

      expect((await manager.load()).isSuccess, isTrue);
      expect(service.clears, 1);
      expect(service.loads, 2);
      expect(manager.status, AdLoadStatus.ready);
    });

    test('an ad given to a widget is never dropped by the expiry', () async {
      final manager = nativeManager();
      await manager.load();
      manager.markRendered();

      now = now.add(const Duration(hours: 3));
      expect(manager.status, AdLoadStatus.ready);
      expect((await manager.load()).isSuccess, isTrue);
      expect(service.clears, 0);
      expect(service.loads, 1);
    });

    test('a fresh load counts the expiry again', () async {
      final manager = nativeManager();
      await manager.load();
      manager.markRendered();
      // Widget làm mới ad (refresh_ms): ad mới chưa gắn vào widget.
      await manager.dispose();
      final fresh = nativeManager();
      await fresh.load();

      now = now.add(const Duration(hours: 1));
      expect(fresh.status, AdLoadStatus.idle);
    });
  });
}

class _CountingAdsService implements AdsService {
  int loads = 0;
  int shows = 0;
  int clears = 0;

  @override
  Future<AdResult<void>> initialize(AdsConfig config) async =>
      const AdResult.success(null);

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async {
    loads++;
    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> show(
    AdPlacement placement, {
    void Function()? onShown,
  }) async {
    shows++;
    onShown?.call();
    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> showRewarded({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) async {
    shows++;
    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> showRewardedInterstitial({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) async {
    shows++;
    return const AdResult.success(null);
  }

  @override
  Widget banner(AdPlacement placement) => const SizedBox.shrink();

  @override
  Widget nativeAd(AdPlacement placement) => const SizedBox.shrink();

  @override
  Future<void> clear(AdPlacement placement) async => clears++;

  @override
  Future<void> clearType(AdType type) async {}

  @override
  Future<void> dispose() async {}
}
