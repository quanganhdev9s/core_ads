import 'dart:async';

import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/ads/app_open/app_open_manager.dart';
import 'package:core_ads/src/ads/banner/banner_manager.dart';
import 'package:core_ads/src/ads/interstitial/interstitial_manager.dart';
import 'package:core_ads/src/ads/native/native_manager.dart';
import 'package:core_ads/src/ads/rewarded/reward_manager.dart';
import 'package:core_ads/src/consent/consent_manager.dart';
import 'package:core_ads/src/core/fullscreen/fullscreen_ad_controller.dart';
import 'package:core_ads/src/data/repositories/ads_repository_impl.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/ad_config_json.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('banner and native placements cannot be shown directly', () async {
    final service = _FakeAdsService();
    final bannerManager = BannerManager(
      service: service,
      consentManager: ConsentManager(),
      placement: _banner,
    );
    final nativeManager = NativeManager(
      service: service,
      consentManager: ConsentManager(),
      placement: _native,
    );

    await bannerManager.load();
    await nativeManager.load();

    expect(bannerManager.canShow, isFalse);
    expect(nativeManager.canShow, isFalse);
  });

  test(
    'interstitial canShow depends on ready status, lock, and cooldown',
    () async {
      final fullscreenAdController = FullscreenAdController(
        cooldown: const FullscreenAdCooldownConfig(
          interstitialInterval: Duration(seconds: 7),
        ),
        now: () => _now,
      );
      final manager = InterstitialManager(
        service: _FakeAdsService(),
        consentManager: ConsentManager(),
        placement: _interstitial,
        fullscreenAdController: fullscreenAdController,
        preloadAfterShow: true,
      );

      expect(manager.canShow, isFalse);

      await manager.load();

      expect(manager.canShow, isTrue);

      fullscreenAdController.tryAcquire(_rewarded);
      expect(manager.canShow, isFalse);
      fullscreenAdController.release(_rewarded);

      fullscreenAdController.markShown(_interstitial);
      expect(manager.canShow, isFalse);
    },
  );

  test(
    'interstitial ignoreCooldown shows inside the gap and still marks it',
    () async {
      var now = _now;
      final fullscreenAdController = FullscreenAdController(
        cooldown: const FullscreenAdCooldownConfig(
          interstitialInterval: Duration(seconds: 7),
        ),
        now: () => now,
      );
      final manager = InterstitialManager(
        service: _FakeAdsService(),
        consentManager: ConsentManager(),
        placement: _interstitial,
        fullscreenAdController: fullscreenAdController,
        preloadAfterShow: false,
      );
      await manager.load();
      fullscreenAdController.markShown(_interstitial);

      expect((await manager.show()).isFailure, isTrue);
      now = _now.add(const Duration(seconds: 1));
      expect((await manager.show(ignoreCooldown: true)).isSuccess, isTrue);

      // Lần bỏ qua khoảng nghỉ vẫn làm mốc mới cho lần sau.
      await manager.load();
      now = _now.add(const Duration(seconds: 7));
      expect(manager.canShow, isFalse);
      now = _now.add(const Duration(seconds: 8));
      expect(manager.canShow, isTrue);
    },
  );

  test(
    'interstitial remembers the screen orientation it was loaded in',
    () async {
      var landscape = true;
      final manager = InterstitialManager(
        service: _FakeAdsService(),
        consentManager: ConsentManager(),
        placement: _interstitial,
        fullscreenAdController: FullscreenAdController(),
        preloadAfterShow: false,
        screenIsLandscape: () => landscape,
      );
      expect(manager.loadedInLandscape, isNull);

      await manager.load();
      landscape = false;
      expect(manager.loadedInLandscape, isTrue);

      await manager.show();
      expect(manager.loadedInLandscape, isNull);
      await manager.load();
      expect(manager.loadedInLandscape, isFalse);
    },
  );

  test(
    'rewarded canShow depends on ready status and fullscreen lock',
    () async {
      final fullscreenAdController = FullscreenAdController();
      final manager = RewardManager(
        service: _FakeAdsService(),
        consentManager: ConsentManager(),
        placement: _rewarded,
        fullscreenAdController: fullscreenAdController,
        preloadAfterShow: true,
      );

      expect(manager.canShow, isFalse);

      await manager.load();

      expect(manager.canShow, isTrue);

      fullscreenAdController.tryAcquire(_interstitial);
      expect(manager.canShow, isFalse);
    },
  );

  test(
    'app open canShow depends on ready status, expiration, lock, and cooldown',
    () async {
      var now = _now;
      final fullscreenAdController = FullscreenAdController(
        cooldown: const FullscreenAdCooldownConfig(
          appOpenInterval: Duration(seconds: 7),
        ),
        now: () => now,
      );
      final manager = AppOpenManager(
        service: _FakeAdsService(),
        consentManager: ConsentManager(),
        placement: _appOpen,
        fullscreenAdController: fullscreenAdController,
        preloadAfterShow: true,
        expiration: const Duration(minutes: 1),
        now: () => now,
      );

      expect(manager.canShow, isFalse);

      await manager.load();

      expect(manager.canShow, isTrue);

      fullscreenAdController.tryAcquire(_rewarded);
      expect(manager.canShow, isFalse);
      fullscreenAdController.release(_rewarded);

      fullscreenAdController.markShown(_appOpen);
      expect(manager.canShow, isFalse);

      now = _now.add(const Duration(seconds: 8));
      expect(manager.canShow, isTrue);

      now = _now.add(const Duration(minutes: 2));
      expect(manager.canShow, isFalse);
    },
  );

  test(
    'repository updates cooldown for existing fullscreen managers',
    () async {
      final fullscreenAdController = FullscreenAdController(now: () => _now);
      final repository = AdsRepositoryImpl(
        config: _config(
          fullscreenCooldown: const FullscreenAdCooldownConfig(
            interstitialInterval: Duration(seconds: 7),
          ),
        ),
        service: _FakeAdsService(),
        consentManager: ConsentManager(),
        fullscreenAdController: fullscreenAdController,
      );

      await repository.load(_interstitial);
      expect(repository.canShow(_interstitial), isTrue);

      fullscreenAdController.markShown(_interstitial);
      expect(repository.canShow(_interstitial), isFalse);

      repository.updateFullscreenCooldown(
        const FullscreenAdCooldownConfig(interstitialInterval: Duration.zero),
      );

      expect(repository.canShow(_interstitial), isTrue);
    },
  );

  test('inter_gap_ignore placements neither wait for nor start any gap', () {
    var now = _now;
    const counted = AdPlacement(
      key: 'inter_home.inter',
      type: AdType.interstitial,
    );
    const ignored = AdPlacement(
      key: 'inter_language.inter',
      type: AdType.interstitial,
    );
    final controller = FullscreenAdController(
      cooldown: const FullscreenAdCooldownConfig(
        interstitialInterval: Duration(seconds: 10),
        interstitialAppOpenInterval: Duration(seconds: 5),
        ignoredInterstitialPlacementKeys: {'inter_language.inter'},
      ),
      now: () => now,
    );

    // Không bị chặn bởi inter vừa hiện hay App Open vừa hiện.
    controller
      ..markShown(counted)
      ..markShown(_appOpen);
    expect(controller.canShow(counted).isFailure, isTrue);
    expect(controller.canShow(ignored).isSuccess, isTrue);

    // Hiện xong cũng không làm mốc cho inter hay App Open sau đó.
    now = now.add(const Duration(seconds: 10));
    expect(controller.canShow(counted).isSuccess, isTrue);
    controller.markShown(ignored);
    expect(controller.canShow(counted).isSuccess, isTrue);
    expect(controller.canShow(_appOpen).isSuccess, isTrue);
  });

  test('an ignored App Open placement stays outside every gap too', () {
    var now = _now;
    // BASIC: ads_splash là aoa và có trong inter_gap_ignore.
    const splash = AdPlacement(
      key: 'ads_splash.app_open',
      type: AdType.appOpen,
    );
    const resume = AdPlacement(key: 'on_resume.app_open', type: AdType.appOpen);
    final controller = FullscreenAdController(
      cooldown: const FullscreenAdCooldownConfig(
        appOpenInterval: Duration(seconds: 10),
        interstitialAppOpenInterval: Duration(seconds: 5),
        ignoredAppOpenPlacementKeys: {'ads_splash.app_open'},
      ),
      now: () => now,
    );

    // Không bị chặn bởi App Open hay Inter vừa hiện.
    controller
      ..markShown(resume)
      ..markShown(_interstitial);
    expect(controller.canShow(resume).isFailure, isTrue);
    expect(controller.canShow(splash).isSuccess, isTrue);

    // Hiện xong không làm mốc: resume và inter chỉ chờ theo mốc cũ.
    now = now.add(const Duration(seconds: 10));
    controller.markShown(splash);
    expect(controller.canShow(resume).isSuccess, isTrue);
    expect(controller.canShow(_interstitial).isSuccess, isTrue);
  });

  test(
    'resume of an inter type uses inter gaps; resume aoa uses App Open',
    () async {
      // FULL: khoảng cách dài để chỉ kiểm bị chặn hay không ngay lúc đó.
      final source = adConfigJson(
        fullSettings: {
          'inter_gap_ms': 600000,
          'open_gap_ms': 600000,
          'open_inter_gap_ms': 0,
        },
        full: {
          'on_resume': {'type': 'resume', 'ad_type': 'inter_then_native'},
          'inter_main': {'type': 'inter', 'ad_type': 'inter'},
          'ads_splash': {'type': 'splash', 'ad_type': 'aoa'},
        },
      );
      final ads = AdScenarioController(
        initialScript: AdScript.parse(source),
        resolveAdUnitIds: (name, type) => [name],
        buildAdsConfig: (ids) =>
            AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
        initializeAds: (config) =>
            CoreAds.initialize(config, service: _FakeAdsService()),
      );
      expect((await ads.initialize()).isSuccess, isTrue);
      final resume = ads.resolve('on_resume').gapPlacement!;
      final interMain = ads.resolve('inter_main').gapPlacement!;
      final splash = ads.resolve('ads_splash').gapPlacement!;
      expect(resume.type, AdType.interstitial);

      // App Open vừa hiện: resume dạng Inter không bị open_gap_ms chặn.
      CoreAds.markFullscreenShown(splash);
      expect(CoreAds.canAttemptShow(resume), isTrue);

      // Resume dạng Inter đóng: tính như 1 lần Inter, inter_main bị chặn.
      CoreAds.markFullscreenShown(resume);
      expect(CoreAds.canAttemptShow(interMain), isFalse);
      expect(CoreAds.canAttemptShow(resume), isFalse);

      ads.dispose();
      await CoreAds.dispose();
    },
  );

  test(
    'show eligibility checks consent, lock and cooldown without loading',
    () {
      var now = _now;
      final controller = FullscreenAdController(now: () => now);
      final consent = ConsentManager();
      final service = _FakeAdsService();
      final repository = AdsRepositoryImpl(
        config: _config(
          fullscreenCooldown: const FullscreenAdCooldownConfig(
            interstitialInterval: Duration(seconds: 7),
            interstitialAppOpenInterval: Duration(seconds: 3),
          ),
        ),
        service: service,
        consentManager: consent,
        fullscreenAdController: controller,
      );
      expect(repository.getStatus(_interstitial), AdLoadStatus.idle);
      expect(repository.canShow(_interstitial), isFalse);
      expect(repository.canAttemptShow(_interstitial), isTrue);
      controller.markShown(_interstitial);
      expect(repository.canAttemptShow(_interstitial), isFalse);
      now = now.add(const Duration(seconds: 7));
      expect(repository.canAttemptShow(_interstitial), isTrue);
      controller.markShown(_appOpen);
      expect(repository.canAttemptShow(_interstitial), isFalse);
      now = now.add(const Duration(seconds: 3));
      expect(repository.canAttemptShow(_interstitial), isTrue);
      controller.tryAcquire(_rewarded);
      expect(repository.canAttemptShow(_interstitial), isFalse);
      controller.release(_rewarded);
      consent.updateCanRequestAds(false);
      expect(repository.canAttemptShow(_interstitial), isFalse);
      consent.updateCanRequestAds(true);
      expect(repository.canAttemptShow(_interstitial), isTrue);
      expect(service.loadCount, 0);
    },
  );

  test('a native shown as an interstitial counts toward fullscreen gaps', () {
    var now = _now;
    final controller = FullscreenAdController(now: () => now);
    final repository = AdsRepositoryImpl(
      config: _config(
        fullscreenCooldown: const FullscreenAdCooldownConfig(
          interstitialInterval: Duration(seconds: 7),
          interstitialAppOpenInterval: Duration(seconds: 3),
        ),
      ),
      service: _FakeAdsService(),
      consentManager: ConsentManager(),
      fullscreenAdController: controller,
    );
    // native_as_inter không có bước inter; luồng ghi dưới `<key>.inter`.
    repository.markFullscreenShown(
      const AdPlacement(key: 'inter_main.inter', type: AdType.interstitial),
    );
    expect(repository.canAttemptShow(_interstitial), isFalse);
    expect(repository.canAttemptShow(_appOpen), isFalse);
    now = now.add(const Duration(seconds: 3));
    expect(repository.canAttemptShow(_appOpen), isTrue);
    expect(repository.canAttemptShow(_interstitial), isFalse);
    now = now.add(const Duration(seconds: 4));
    expect(repository.canAttemptShow(_interstitial), isTrue);
  });

  test('gaps keep counting when CoreAds is initialized again', () async {
    final config = _config(
      fullscreenCooldown: const FullscreenAdCooldownConfig(
        interstitialInterval: Duration(minutes: 1),
      ),
    );
    expect(
      (await CoreAds.initialize(config, service: _FakeAdsService())).isSuccess,
      isTrue,
    );
    expect(CoreAds.canAttemptShow(_interstitial), isTrue);
    CoreAds.markFullscreenShown(_interstitial);
    expect(CoreAds.canAttemptShow(_interstitial), isFalse);

    // JSON mới / đổi FULL-BASIC giữa phiên: khởi tạo lại, khoảng cách giữ.
    expect(
      (await CoreAds.initialize(config, service: _FakeAdsService())).isSuccess,
      isTrue,
    );
    expect(CoreAds.canAttemptShow(_interstitial), isFalse);
    await CoreAds.dispose();
  });

  test('interstitial show does not wait for preload after show', () async {
    final preloadCompleter = Completer<AdResult<void>>();
    final service = _FakeAdsService(
      loadResults: [
        Future.value(const AdResult.success(null)),
        preloadCompleter.future,
      ],
    );
    final manager = InterstitialManager(
      service: service,
      consentManager: ConsentManager(),
      placement: _interstitial,
      fullscreenAdController: FullscreenAdController(),
      preloadAfterShow: true,
    );

    await manager.load();
    final showFuture = manager.show();
    await Future<void>.delayed(Duration.zero);

    expect(await showFuture, isA<AdSuccess<void>>());
    expect(service.loadCount, 2);
    expect(preloadCompleter.isCompleted, isFalse);

    preloadCompleter.complete(const AdResult.success(null));
  });
}

final _now = DateTime(2026, 1, 1);

const _banner = AdPlacement(key: 'banner', type: AdType.banner);
const _native = AdPlacement(
  key: 'native',
  type: AdType.native,
  nativeFactoryId: 'native_factory',
);
const _interstitial = AdPlacement(
  key: 'interstitial',
  type: AdType.interstitial,
);
const _rewarded = AdPlacement(key: 'rewarded', type: AdType.rewarded);
const _appOpen = AdPlacement(key: 'app_open', type: AdType.appOpen);

AdsConfig _config({FullscreenAdCooldownConfig? fullscreenCooldown}) {
  return AdsConfig(
    environment: AdsEnvironment.test,
    adUnitIds: AdUnitIds({
      _interstitial: 'interstitial-ad-unit-id',
      _appOpen: 'app-open-ad-unit-id',
    }),
    fullscreenCooldown:
        fullscreenCooldown ?? const FullscreenAdCooldownConfig(),
  );
}

class _FakeAdsService implements AdsService {
  _FakeAdsService({this.loadResults = const []});

  final List<Future<AdResult<void>>> loadResults;
  int loadCount = 0;

  @override
  Future<AdResult<void>> initialize(AdsConfig config) async {
    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async {
    final index = loadCount++;
    if (index < loadResults.length) {
      return loadResults[index];
    }

    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> show(
    AdPlacement placement, {
    void Function()? onShown,
  }) async {
    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> showRewarded({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) async {
    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> showRewardedInterstitial({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) async {
    return const AdResult.success(null);
  }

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
