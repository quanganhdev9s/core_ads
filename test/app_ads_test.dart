import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/services/memory_ads_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await CoreAds.dispose();
  });

  tearDown(() async {
    await CoreAds.dispose();
  });

  test('initialize failure does not publish failed repository', () async {
    final failingRepository = _FakeAdsRepository(
      initializeResult: const AdResult.failure(
        AdFailure(code: 'init_failed', message: 'Init failed'),
      ),
    );

    final initializeResult = await CoreAds.initialize(
      _config(),
      repository: failingRepository,
    );
    final loadResult = await CoreAds.load(_placement);

    expect(initializeResult.isFailure, isTrue);
    expect(failingRepository.disposeCount, 1);
    expect(failingRepository.loadCount, 0);
    expect(loadResult, isA<AdFailed<void>>());
    expect((loadResult as AdFailed<void>).failure.code, 'not_ready');
  });

  test(
    'successful reinitialize swaps repository and disposes old one',
    () async {
      final firstRepository = _FakeAdsRepository();
      final failingRepository = _FakeAdsRepository(
        initializeResult: const AdResult.failure(
          AdFailure(code: 'init_failed', message: 'Init failed'),
        ),
      );
      final secondRepository = _FakeAdsRepository();

      await CoreAds.initialize(_config(), repository: firstRepository);
      await CoreAds.initialize(_config(), repository: failingRepository);
      final loadResult = await CoreAds.load(_placement);

      expect(loadResult.isSuccess, isTrue);
      expect(firstRepository.loadCount, 1);
      expect(firstRepository.disposeCount, 0);
      expect(failingRepository.disposeCount, 1);

      await CoreAds.initialize(_config(), repository: secondRepository);

      expect(firstRepository.disposeCount, 1);
      expect(secondRepository.disposeCount, 0);
    },
  );

  test('canShow returns false before initialize', () {
    expect(CoreAds.canShow(_placement), isFalse);
    expect(CoreAds.canAttemptShow(_placement), isFalse);
  });

  test('canShow delegates to active repository', () async {
    final repository = _FakeAdsRepository(canShowResult: true);

    await CoreAds.initialize(_config(), repository: repository);

    expect(CoreAds.canShow(_placement), isTrue);
  });

  test('canAttemptShow delegates without requiring readiness', () async {
    final repository = _FakeAdsRepository(canAttemptShowResult: true);
    await CoreAds.initialize(_config(), repository: repository);
    expect(CoreAds.canAttemptShow(_placement), isTrue);
    expect(CoreAds.canShow(_placement), isFalse);
    expect(repository.loadCount, 0);
  });

  test('markFullscreenShown delegates to active repository', () async {
    final repository = _FakeAdsRepository();
    CoreAds.markFullscreenShown(_placement);
    await CoreAds.initialize(_config(), repository: repository);
    CoreAds.markFullscreenShown(_placement);
    expect(repository.markedShown, [_placement]);
  });

  test('updateFullscreenCooldown delegates to active repository', () async {
    final repository = _FakeAdsRepository();
    const cooldown = FullscreenAdCooldownConfig(
      interstitialInterval: Duration(seconds: 1),
    );

    await CoreAds.initialize(_config(), repository: repository);
    CoreAds.updateFullscreenCooldown(cooldown);

    expect(repository.fullscreenCooldown, same(cooldown));
  });

  test('onShown reaches the callback of this interstitial show', () async {
    expect(
      (await CoreAds.initialize(
        _config(),
        service: MemoryAdsService(),
      )).isSuccess,
      isTrue,
    );
    expect((await CoreAds.load(_placement)).isSuccess, isTrue);

    var shownCount = 0;
    final result = await CoreAds.showInterstitial(
      _placement,
      onShown: () => shownCount++,
    );

    expect(result.isSuccess, isTrue);
    expect(shownCount, 1);
  });
}

const _placement = AdPlacement(
  key: 'test_interstitial',
  type: AdType.interstitial,
);

AdsConfig _config() {
  return AdsConfig(
    environment: AdsEnvironment.test,
    adUnitIds: AdUnitIds({_placement: 'test-ad-unit-id'}),
  );
}

class _FakeAdsRepository implements AdsRepository {
  _FakeAdsRepository({
    this.initializeResult = const AdResult.success(null),
    this.canShowResult = false,
    this.canAttemptShowResult = false,
  });

  final AdResult<void> initializeResult;
  final bool canShowResult;
  final bool canAttemptShowResult;

  int initializeCount = 0;
  int loadCount = 0;
  int disposeCount = 0;
  FullscreenAdCooldownConfig? fullscreenCooldown;

  @override
  Future<AdResult<void>> initialize() async {
    initializeCount += 1;
    return initializeResult;
  }

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async {
    loadCount += 1;
    return const AdResult.success(null);
  }

  @override
  AdLoadStatus getStatus(AdPlacement placement) => AdLoadStatus.idle;

  @override
  bool canAttemptShow(AdPlacement placement) => canAttemptShowResult;

  @override
  bool canShow(AdPlacement placement) => canShowResult;

  @override
  void updateFullscreenCooldown(FullscreenAdCooldownConfig cooldown) {
    fullscreenCooldown = cooldown;
  }

  final List<AdPlacement> markedShown = [];

  @override
  void markFullscreenShown(AdPlacement placement) => markedShown.add(placement);

  @override
  Widget banner(AdPlacement placement) => const SizedBox.shrink();

  @override
  Widget nativeAd(AdPlacement placement) => const SizedBox.shrink();

  @override
  Future<AdResult<void>> showInterstitial(
    AdPlacement placement, {
    void Function()? onShown,
    bool ignoreCooldown = false,
  }) async {
    return const AdResult.failure(AdFailure.notReady());
  }

  @override
  Future<AdResult<void>> showRewarded({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) async {
    return const AdResult.failure(AdFailure.notReady());
  }

  @override
  Future<AdResult<void>> showRewardedInterstitial({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) async {
    return const AdResult.failure(AdFailure.notReady());
  }

  @override
  Future<AdResult<void>> showAppOpen(
    AdPlacement placement, {
    void Function()? onShown,
  }) async {
    return const AdResult.failure(AdFailure.notReady());
  }

  @override
  Future<AdResult<void>> handleAppResume(AdPlacement placement) async {
    return const AdResult.failure(AdFailure.notReady());
  }

  @override
  Future<void> clear(AdPlacement placement) async {}

  @override
  Future<void> clearType(AdType type) async {}

  @override
  Future<void> dispose() async {
    disposeCount += 1;
  }
}
