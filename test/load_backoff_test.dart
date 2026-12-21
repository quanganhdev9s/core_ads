import 'dart:async';

import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/core/load/load_backoff.dart';
import 'package:core_ads/src/core/network/ads_network.dart';
import 'package:core_ads/src/data/repositories/ads_repository_impl.dart';
import 'package:core_ads/src/services/ad_error_codes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/ad_config_json.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Đồng hồ giả của khoảng nghỉ: test tự tua.
  var now = Duration.zero;
  setUp(() {
    now = Duration.zero;
    AdsLoadBackoff.instance
      ..reset()
      ..debugNow = () => now;
  });
  tearDown(() async {
    await CoreAds.dispose();
    AdsLoadBackoff.instance.reset();
    AdsNetwork.instance.debugReset();
  });

  group('LoadBackoff', () {
    test('nghỉ 30 → 60 → 120 → 300 → 300 giây, tải được thì về 0', () {
      final backoff = LoadBackoff(now: () => now);
      expect(backoff.isBlocked, isFalse);
      expect(backoff.remaining, Duration.zero);

      final waits = <int>[];
      for (var i = 0; i < 5; i++) {
        backoff.onFailure();
        waits.add(backoff.remaining.inSeconds);
      }
      expect(waits, [30, 60, 120, 300, 300]);
      expect(backoff.failures, 5);

      backoff.onSuccess();
      expect(backoff.isBlocked, isFalse);
      expect(backoff.failures, 0);
      backoff.onFailure();
      expect(backoff.remaining, const Duration(seconds: 30));
    });

    test('còn nghỉ giảm theo đồng hồ, hết nghỉ thì tải được', () {
      final backoff = LoadBackoff(now: () => now)..onFailure();
      now = const Duration(seconds: 10);
      expect(backoff.isBlocked, isTrue);
      expect(backoff.remaining, const Duration(seconds: 20));
      now = const Duration(seconds: 30);
      expect(backoff.isBlocked, isFalse);
      expect(backoff.remaining, Duration.zero);
    });
  });

  group('adLoadErrorCode', () {
    test('Android: mã của LoadAdError', () {
      const platform = TargetPlatform.android;
      expect(adLoadErrorCode(0, platform), 'internal_error');
      expect(adLoadErrorCode(1, platform), 'invalid_request');
      expect(adLoadErrorCode(2, platform), 'network_error');
      expect(adLoadErrorCode(3, platform), 'no_fill');
      expect(adLoadErrorCode(4, platform), '4');
    });

    test('iOS: mã của GADErrorCode (no-fill là 1, không phải 3)', () {
      const platform = TargetPlatform.iOS;
      expect(adLoadErrorCode(0, platform), 'invalid_request');
      expect(adLoadErrorCode(1, platform), 'no_fill');
      expect(adLoadErrorCode(2, platform), 'network_error');
      expect(adLoadErrorCode(3, platform), 'internal_error');
      expect(adLoadErrorCode(5, platform), '5');
      expect(adLoadErrorCode(9, platform), 'no_fill');
      expect(adLoadErrorCode(11, platform), 'internal_error');
    });
  });

  group('chặn request trong lúc nghỉ', () {
    Future<(AdsRepositoryImpl, _ScriptedService)> newRepository({
      Map<AdPlacement, String>? ids,
    }) async {
      final service = _ScriptedService();
      final repository = AdsRepositoryImpl(
        config: _config(ids),
        service: service,
      );
      expect((await repository.initialize()).isSuccess, isTrue);
      return (repository, service);
    }

    for (final placement in [_banner, _inter, _native, _appOpen]) {
      test('${placement.type.name}: no_fill thì lượt sau trả backing_off, '
          'không gửi request', () async {
        final (repository, service) = await newRepository();
        service.fail(placement, const AdFailure.noFill());

        expect(_code(await repository.load(placement)), 'no_fill');
        expect(_code(await repository.load(placement)), 'backing_off');
        expect(service.loads, [placement]);
        expect(repository.getStatus(placement), AdLoadStatus.failed);
      });
    }

    test('hết nghỉ thì gửi lại; lỗi tiếp thì nghỉ lâu hơn', () async {
      final (repository, service) = await newRepository();
      service.fail(_native, const AdFailure.noFill());
      await repository.load(_native);

      now = const Duration(seconds: 29);
      expect(_code(await repository.load(_native)), 'backing_off');
      expect(service.loads, hasLength(1));

      now = const Duration(seconds: 30);
      expect(_code(await repository.load(_native)), 'no_fill');
      expect(service.loads, hasLength(2));
      // Lần lỗi thứ 2: nghỉ 60 giây.
      now = const Duration(seconds: 89);
      expect(_code(await repository.load(_native)), 'backing_off');
      now = const Duration(seconds: 90);
      service.succeed(_native);
      expect((await repository.load(_native)).isSuccess, isTrue);
      expect(service.loads, hasLength(3));

      // Tải được thì về 0: lần lỗi kế lại nghỉ 30 giây.
      await repository.clear(_native);
      service.fail(_native, const AdFailure.noFill());
      await repository.load(_native);
      now = const Duration(seconds: 120);
      expect(_code(await repository.load(_native)), 'no_fill');
      expect(service.loads, hasLength(5));
    });

    test('reward và rewarded interstitial không nghỉ', () async {
      final (repository, service) = await newRepository();
      for (final placement in [_reward, _rewardInter]) {
        service.fail(placement, const AdFailure.noFill());
        expect(_code(await repository.load(placement)), 'no_fill');
        expect(_code(await repository.load(placement)), 'no_fill');
      }
      expect(service.loads, [_reward, _reward, _rewardInter, _rewardInter]);
    });

    test('lỗi mạng, mất mạng, lượt bị huỷ không tính', () async {
      final (repository, service) = await newRepository();
      for (final failure in const [
        AdFailure.network(),
        AdFailure(code: 'load_cancelled', message: 'cancelled'),
        AdFailure(code: '4', message: 'timeout'),
      ]) {
        service.fail(_native, failure);
        expect(_code(await repository.load(_native)), failure.code);
      }
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);
      expect(_code(await repository.load(_native)), 'offline');
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.online);
      service.succeed(_native);
      expect((await repository.load(_native)).isSuccess, isTrue);
      // Ba lượt lỗi trên và lượt cuối đều gửi request; lượt mất mạng thì không.
      expect(service.loads, hasLength(4));
    });

    test('invalid_request, internal_error cũng tính', () async {
      final (repository, service) = await newRepository();
      service.fail(
        _inter,
        const AdFailure(code: 'invalid_request', message: ''),
      );
      await repository.load(_inter);
      expect(_code(await repository.load(_inter)), 'backing_off');
      service.fail(
        _native,
        const AdFailure(code: 'internal_error', message: ''),
      );
      await repository.load(_native);
      expect(_code(await repository.load(_native)), 'backing_off');
    });

    test('placement cùng chuỗi ID dùng chung khoảng nghỉ', () async {
      const other = AdPlacement(key: 'native_other', type: AdType.native);
      const banner = AdPlacement(key: 'banner_same_id', type: AdType.banner);
      final (repository, service) = await newRepository(
        ids: {_native: 'shared', other: 'shared', banner: 'shared'},
      );
      service.fail(_native, const AdFailure.noFill());
      await repository.load(_native);

      expect(_code(await repository.load(other)), 'backing_off');
      // Khác loại ad thì không chung, dù cùng chuỗi ký tự.
      expect((await repository.load(banner)).isSuccess, isTrue);
      expect(service.loads, [_native, banner]);
    });
  });

  group('CoreAds', () {
    test('loadBackoffRemaining; khởi tạo lại giữ chuỗi còn dùng, bỏ chuỗi '
        'không dùng nữa; dispose bỏ hết', () async {
      final service = _ScriptedService()
        ..fail(_native, const AdFailure.noFill())
        ..fail(_inter, const AdFailure.noFill());
      expect(
        (await CoreAds.initialize(_config(), service: service)).isSuccess,
        isTrue,
      );
      await CoreAds.load(_native);
      await CoreAds.load(_inter);
      now = const Duration(seconds: 10);
      expect(
        CoreAds.loadBackoffRemaining(_native),
        const Duration(seconds: 20),
      );
      expect(CoreAds.loadBackoffRemaining(_banner), Duration.zero);

      // JSON mới: native giữ ID, inter đổi ID.
      expect(
        (await CoreAds.initialize(
          _config({..._ids, _inter: 'inter-v2'}),
          service: service,
        )).isSuccess,
        isTrue,
      );
      expect(
        CoreAds.loadBackoffRemaining(_native),
        const Duration(seconds: 20),
      );
      expect(CoreAds.loadBackoffRemaining(_inter), Duration.zero);
      // Quay lại ID cũ: khoảng nghỉ cũ đã bỏ.
      expect(
        (await CoreAds.initialize(_config(), service: service)).isSuccess,
        isTrue,
      );
      expect(CoreAds.loadBackoffRemaining(_inter), Duration.zero);

      await CoreAds.dispose();
      expect(CoreAds.loadBackoffRemaining(_native), Duration.zero);
      expect(
        (await CoreAds.initialize(_config(), service: service)).isSuccess,
        isTrue,
      );
      expect(CoreAds.loadBackoffRemaining(_native), Duration.zero);
    });
  });

  group('kịch bản', () {
    Future<({AdScenarioController ads, _ScriptedService service})> start(
      Map<String, Map<String, Object?>> placements,
    ) async {
      final service = _ScriptedService();
      final ads = AdScenarioController(
        initialScript: AdScript.parse(adConfigJson(full: placements)),
        resolveAdUnitIds: (name, type) => [name],
        buildAdsConfig: (ids) =>
            AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
        initializeAds: (config) => CoreAds.initialize(config, service: service),
      );
      expect((await ads.initialize()).isSuccess, isTrue);
      return (ads: ads, service: service);
    }

    testWidgets('inter đang nghỉ: không mở màn loading, không gửi request, '
        'trả backing_off', (tester) async {
      final run = await start({
        'inter_home': {'type': 'inter', 'ad_type': 'inter'},
      });
      final inter = run.ads.resolve('inter_home').interstitial!.placement;
      run.service.fail(inter, const AdFailure.noFill());
      await run.ads.preloadScenario('inter_home');
      expect(run.service.loads, [inter]);

      AdScenarioShowResult? result;
      final routes = _RouteCounter();
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [routes],
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () async => result = await run.ads.showFullscreenAds(
                  context,
                  'inter_home',
                  loading: const Text('App ad loading'),
                ),
                child: const Text('Show'),
              ),
            ),
          ),
        ),
      );
      routes.pushes = 0;
      await tester.tap(find.text('Show'));
      await tester.pump();
      expect(find.text('App ad loading'), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('App ad loading'), findsNothing);
      expect(
        (result?.fullscreenResult as AdFailed<void>).failure.code,
        'backing_off',
      );
      expect(run.service.loads, [inter]);
      expect(run.service.shows, 0);
      // Không mở rồi đóng màn loading (app đếm màn qua observer sẽ thấy).
      expect(routes.pushes, 0);

      run.ads.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('inter_then_native: native đang nghỉ thì inter vẫn hiện, '
        'không mở màn nền / loading', (tester) async {
      final run = await start({
        'inter_home': {'type': 'inter', 'ad_type': 'inter_then_native'},
      });
      final native = run.ads.resolve('inter_home').native!.placement;
      run.service.fail(native, const AdFailure.noFill());
      await run.ads.preloadScenario('inter_home');

      AdScenarioShowResult? result;
      final routes = _RouteCounter();
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [routes],
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () async => result = await run.ads.showFullscreenAds(
                  context,
                  'inter_home',
                  loading: const Text('App ad loading'),
                ),
                child: const Text('Show'),
              ),
            ),
          ),
        ),
      );
      routes.pushes = 0;
      final shownBefore = run.service.shows;
      await tester.tap(find.text('Show'));
      await tester.pump();
      expect(find.text('App ad loading'), findsNothing);
      await tester.pumpAndSettle();
      expect(run.service.shows, shownBefore + 1);
      expect(find.text('App ad loading'), findsNothing);
      expect(find.byType(AdsFullScreenNative), findsNothing);
      expect(result?.fullscreenResult?.isSuccess, isTrue);
      expect(result?.nativeAdShown, isFalse);
      expect(result?.nativeLoadFailure?.code, 'backing_off');
      expect(run.service.loads.where((p) => p == native), hasLength(1));
      // Không mở màn nền native (khoá chiều xoay) hay màn loading.
      expect(routes.pushes, 0);

      run.ads.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('App Open, inter_then_native fallback skip đang nghỉ: không '
        'mở màn loading, không gửi request', (tester) async {
      for (final (key, config) in [
        ('on_resume', {'type': 'resume', 'ad_type': 'aoa'}),
        (
          'inter_home',
          {'type': 'inter', 'ad_type': 'inter_then_native', 'fallback': 'skip'},
        ),
      ]) {
        final run = await start({key: config});
        final plan = run.ads.resolve(key);
        // App Open, hoặc native của fallback skip, vừa không ra ad.
        final failing = (plan.appOpen ?? plan.native)!.placement;
        run.service.fail(failing, const AdFailure.noFill());
        await CoreAds.load(failing);
        final loadsBefore = run.service.loads.length;

        AdScenarioShowResult? result;
        final routes = _RouteCounter();
        await tester.pumpWidget(
          MaterialApp(
            navigatorObservers: [routes],
            home: Scaffold(
              body: Builder(
                builder: (context) => FilledButton(
                  onPressed: () async =>
                      result = await run.ads.showFullscreenAds(
                        context,
                        key,
                        loading: const Text('App ad loading'),
                      ),
                  child: const Text('Show'),
                ),
              ),
            ),
          ),
        );
        routes.pushes = 0;
        await tester.tap(find.text('Show'));
        await tester.pumpAndSettle();
        expect(routes.pushes, 0, reason: key);
        expect(run.service.shows, 0, reason: key);
        expect(result?.adShown, isFalse, reason: key);
        // Inter của fallback skip có thể tải; App Open / native thì không.
        expect(
          run.service.loads.skip(loadsBefore).where((p) => p == failing),
          isEmpty,
          reason: key,
        );

        run.ads.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
        await CoreAds.dispose();
      }
    });

    testWidgets('resume: mọi ad đang nghỉ thì không mở Welcome Back / màn '
        'chờ', (tester) async {
      for (final adType in ['aoa', 'inter']) {
        final run = await start({
          'on_resume': {'type': 'resume', 'ad_type': adType},
        });
        final plan = run.ads.resolve('on_resume');
        final ad = (plan.appOpen ?? plan.interstitial)!.placement;
        run.service.fail(ad, const AdFailure.noFill());
        await run.ads.preloadScenario('on_resume');
        expect(run.service.loads, [ad], reason: adType);

        final navigatorKey = GlobalKey<NavigatorState>();
        final events = StreamController<AppState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navigatorKey,
            home: const Scaffold(body: Text('Home')),
          ),
        );
        run.ads.startResumeAds(
          navigatorKey: navigatorKey,
          appStateStream: events.stream,
          loading: const Text('Resume loading'),
        );
        events
          ..add(AppState.background)
          ..add(AppState.foreground);
        await tester.pump();
        await tester.pump();
        expect(find.text('Welcome Back'), findsNothing, reason: adType);
        expect(find.text('Resume loading'), findsNothing, reason: adType);
        expect(run.ads.isFullscreenFlowActive, isFalse, reason: adType);
        expect(run.service.loads, [ad], reason: adType);

        run.ads.dispose();
        unawaited(events.close());
        await tester.pumpWidget(const SizedBox.shrink());
        await CoreAds.dispose();
      }
    });
  });
}

const _banner = AdPlacement(key: 'banner', type: AdType.banner);
const _inter = AdPlacement(key: 'inter', type: AdType.interstitial);
const _native = AdPlacement(key: 'native', type: AdType.native);
const _appOpen = AdPlacement(key: 'app_open', type: AdType.appOpen);
const _reward = AdPlacement(key: 'reward', type: AdType.rewarded);
const _rewardInter = AdPlacement(
  key: 'reward_inter',
  type: AdType.rewardedInterstitial,
);

final _ids = {
  for (final placement in [
    _banner,
    _inter,
    _native,
    _appOpen,
    _reward,
    _rewardInter,
  ])
    placement: '${placement.key}-id',
};

AdsConfig _config([Map<AdPlacement, String>? ids]) => AdsConfig(
  environment: AdsEnvironment.test,
  adUnitIds: AdUnitIds(ids ?? _ids),
);

String? _code(AdResult<void> result) => switch (result) {
  AdFailed<void>(:final failure) => failure.code,
  AdSuccess<void>() => null,
};

/// Đếm route được mở.
class _RouteCounter extends NavigatorObserver {
  int pushes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => pushes++;
}

/// Service giả: mỗi placement trả kết quả đã đặt (mặc định tải được), ghi
/// lại từng request.
class _ScriptedService implements AdsService {
  final List<AdPlacement> loads = [];
  final Map<String, AdFailure> _failures = {};
  int shows = 0;

  void fail(AdPlacement placement, AdFailure failure) =>
      _failures[placement.key] = failure;

  void succeed(AdPlacement placement) => _failures.remove(placement.key);

  @override
  Future<AdResult<void>> initialize(AdsConfig config) async =>
      const AdResult.success(null);

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async {
    loads.add(placement);
    final failure = _failures[placement.key];
    return failure == null
        ? const AdResult.success(null)
        : AdResult.failure(failure);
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
