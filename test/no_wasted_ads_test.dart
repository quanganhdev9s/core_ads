import 'dart:async';

import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/ads/native/native_manager.dart';
import 'package:core_ads/src/consent/consent_manager.dart';
import 'package:core_ads/src/data/repositories/ads_repository_impl.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:google_mobile_ads/src/ad_instance_manager.dart' as plugin;

import 'support/ad_config_json.dart';

/// Mục 3 của bản 1.0.1: không bỏ phí ad đã tải (theo base Android 1.0.2).
void main() {
  const native = AdPlacement(
    key: 'native_setting.native',
    type: AdType.native,
    nativeFactoryId: 'nativeFactory',
  );
  const inter = AdPlacement(key: 'inter_home.inter', type: AdType.interstitial);
  const otherInter = AdPlacement(
    key: 'inter_other.inter',
    type: AdType.interstitial,
  );

  AdsConfig config(Map<AdPlacement, String> ids) => AdsConfig(
    environment: AdsEnvironment.test,
    adUnitIds: AdUnitIds.typed({
      for (final MapEntry(:key, :value) in ids.entries)
        key: AdUnitId.single(value),
    }),
  );

  tearDown(CoreAds.dispose);

  group('3b native trong màn: theo impression khi màn đóng', () {
    late _RecordingService service;

    setUp(() async {
      service = _RecordingService();
      await CoreAds.initialize(config({native: 'n1'}), service: service);
    });

    Future<void> openScreen(WidgetTester tester, {bool show = true}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    body: _Toggle(
                      show: show,
                      child: const AdsNative(placement: native, height: 200),
                    ),
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    Future<void> closeScreen(WidgetTester tester) async {
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
    }

    testWidgets('ad đã có impression: đóng màn thì bỏ, mở lại tải ad mới', (
      tester,
    ) async {
      await openScreen(tester);
      expect(service.loads, [native.key]);
      service.impress(native);

      await closeScreen(tester);
      expect(service.clears, [native.key]);
      expect(CoreAds.getStatus(native), AdLoadStatus.idle);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(service.loads, [native.key, native.key]);
    });

    testWidgets('ad chưa có impression: đóng màn thì giữ, mở lại không tải', (
      tester,
    ) async {
      await openScreen(tester);
      await closeScreen(tester);
      expect(service.clears, isEmpty);
      expect(CoreAds.getStatus(native), AdLoadStatus.ready);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(service.loads, [native.key]);
    });

    testWidgets('ô bị gỡ khi màn còn mở: giữ ad tới lúc màn đóng', (
      tester,
    ) async {
      await openScreen(tester);
      service.impress(native);
      // Gỡ ô (như cuộn khỏi danh sách), màn vẫn mở.
      tester.state<_ToggleState>(find.byType(_Toggle)).set(false);
      await tester.pumpAndSettle();
      expect(service.clears, isEmpty);
      expect(CoreAds.getStatus(native), AdLoadStatus.ready);

      // Quay lại ô: vẫn ad đó, không tải.
      tester.state<_ToggleState>(find.byType(_Toggle)).set(true);
      await tester.pumpAndSettle();
      expect(service.loads, [native.key]);

      tester.state<_ToggleState>(find.byType(_Toggle)).set(false);
      await tester.pumpAndSettle();
      await closeScreen(tester);
      expect(service.clears, [native.key]);
      expect(CoreAds.getStatus(native), AdLoadStatus.idle);
    });

    testWidgets('impression về sau khi màn đóng: lần tải sau lấy ad mới', (
      tester,
    ) async {
      await openScreen(tester);
      await closeScreen(tester);
      service.impress(native);
      expect(CoreAds.getStatus(native), AdLoadStatus.idle);

      expect((await CoreAds.load(native)).isSuccess, isTrue);
      expect(service.clears, [native.key]);
      expect(service.loads, [native.key, native.key]);
    });

    testWidgets('clearOnDispose: true vẫn bỏ ad dù chưa có impression', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: _Toggle(
              show: true,
              child: AdsNative(placement: native, clearOnDispose: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      tester.state<_ToggleState>(find.byType(_Toggle)).set(false);
      await tester.pumpAndSettle();
      expect(service.clears, [native.key]);
    });
  });

  test('3b ad chưa có impression trả về cache thì hạn dùng tính từ giờ tải '
      'gốc', () async {
    var now = DateTime(2026, 12, 21, 10);
    final manager = NativeManager(
      service: _RecordingService(),
      consentManager: ConsentManager(),
      placement: native,
      now: () => now,
    );
    expect((await manager.load()).isSuccess, isTrue);
    manager.markRendered();
    now = now.add(const Duration(minutes: 50));
    // Đang gắn vào widget: không tính hạn.
    now = now.add(const Duration(minutes: 20));
    expect(manager.status, AdLoadStatus.ready);
    // Màn đóng, chưa có impression: ad ở lại nhưng đã quá 1 giờ kể từ lúc tải.
    expect(manager.release(), isFalse);
    expect(manager.status, AdLoadStatus.idle);
    expect(manager.release(), isFalse);
  });

  group('3d khởi tạo lại giữ ad đã tải', () {
    test('placement còn cùng ID giữ ad; đổi ID thì bỏ', () async {
      final service = _RecordingService();
      await CoreAds.initialize(
        config({inter: 'i1', otherInter: 'o1', native: 'n1'}),
        service: service,
      );
      await CoreAds.load(inter);
      await CoreAds.load(otherInter);
      await CoreAds.load(native);

      final result = await CoreAds.initialize(
        config({inter: 'i1', otherInter: 'o2', native: 'n1'}),
        service: service,
      );
      expect(result.isSuccess, isTrue);
      expect(service.disposed, isFalse);
      expect(CoreAds.getStatus(inter), AdLoadStatus.ready);
      expect(CoreAds.getStatus(native), AdLoadStatus.ready);
      expect(CoreAds.getStatus(otherInter), AdLoadStatus.idle);
      expect(service.clears, [otherInter.key]);

      await CoreAds.load(inter);
      await CoreAds.load(native);
      expect(service.loads, [inter.key, otherInter.key, native.key]);
      expect((await CoreAds.showInterstitial(inter)).isSuccess, isTrue);
      expect(service.shows, [inter.key]);
    });

    test('native đổi template thì bỏ ad cũ', () async {
      final service = _RecordingService();
      await CoreAds.initialize(config({native: 'n1'}), service: service);
      await CoreAds.load(native);
      const otherTemplate = AdPlacement(
        key: 'native_setting.native',
        type: AdType.native,
        nativeFactoryId: 'otherFactory',
      );
      await CoreAds.initialize(config({otherTemplate: 'n1'}), service: service);
      expect(CoreAds.getStatus(otherTemplate), AdLoadStatus.idle);
      expect(service.clears, [native.key]);
    });

    test('lượt tải đang chạy chuyển sang lần khởi tạo mới', () async {
      final service = _RecordingService()..holdLoads = true;
      await CoreAds.initialize(config({inter: 'i1'}), service: service);
      final loading = CoreAds.load(inter);
      await Future<void>.delayed(Duration.zero);

      await CoreAds.initialize(config({inter: 'i1'}), service: service);
      expect(CoreAds.getStatus(inter), AdLoadStatus.loading);
      final waiting = CoreAds.load(inter);
      service.completeLoad(inter);
      expect((await loading).isSuccess, isTrue);
      expect((await waiting).isSuccess, isTrue);
      expect(CoreAds.getStatus(inter), AdLoadStatus.ready);
      expect(service.loads, [inter.key]);
    });

    test('khởi tạo lại lỗi: giữ repository cũ, không huỷ service', () async {
      final service = _RecordingService();
      await CoreAds.initialize(config({inter: 'i1'}), service: service);
      await CoreAds.load(inter);
      service.failInit = true;
      final result = await CoreAds.initialize(
        config({inter: 'i2'}),
        service: service,
      );
      expect(result.isFailure, isTrue);
      expect(service.disposed, isFalse);
      expect(CoreAds.getStatus(inter), AdLoadStatus.ready);
    });
  });

  group('3e ad về muộn (GoogleAdsService)', () {
    late GoogleAdsService service;
    late AdsRepositoryImpl repository;
    late List<MethodCall> calls;
    late List<String> events;

    setUp(() async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      plugin.instanceManager = plugin.AdInstanceManager(
        'plugins.flutter.io/google_mobile_ads',
      );
      calls = [];
      events = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(plugin.instanceManager.channel, (
            call,
          ) async {
            calls.add(call);
            if (call.method == 'MobileAds#initialize') {
              return InitializationStatus(<String, AdapterStatus>{});
            }
            return null;
          });
      service = GoogleAdsService();
      repository = AdsRepositoryImpl(
        config: AdsConfig(
          environment: AdsEnvironment.test,
          adUnitIds: AdUnitIds.typed({
            inter: const AdUnitId.waterfall(['high', 'fallback']),
            otherInter: const AdUnitId.waterfall(['high', 'fallback']),
          }),
          callbacks: AdsCallbacks(
            onLoaded: (event) => events.add('loaded ${event.placement.key}'),
            onPaid: (event) => events.add('paid ${event.placement.key}'),
          ),
        ),
        service: service,
      );
      expect((await repository.initialize()).isSuccess, isTrue);
    });

    tearDown(() async {
      await repository.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(plugin.instanceManager.channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    test('inter về sau clear bị huỷ, không cất vào cache', () async {
      final loading = repository.load(inter);
      await Future<void>.delayed(Duration.zero);
      final ad = plugin.instanceManager.adFor(0)! as InterstitialAd;
      await repository.clear(inter);
      ad.adLoadCallback.onAdLoaded(ad);
      final result = await loading;
      expect((result as AdFailed<void>).failure.code, 'load_cancelled');
      expect(plugin.instanceManager.adFor(0), isNull);
      expect(repository.getStatus(inter), AdLoadStatus.idle);
      // Không thử ID sau của chuỗi.
      expect(
        calls.where((c) => c.method == 'loadInterstitialAd'),
        hasLength(1),
      );
      // Lượt tải sau: không có ad nào bị cất nhầm để huỷ.
      unawaited(repository.load(inter));
      await Future<void>.delayed(Duration.zero);
      expect(plugin.instanceManager.adFor(1), isA<InterstitialAd>());
    });

    test('inter về sau khi service bị huỷ cũng bị huỷ', () async {
      final loading = repository.load(inter);
      await Future<void>.delayed(Duration.zero);
      final ad = plugin.instanceManager.adFor(0)! as InterstitialAd;
      await service.dispose();
      ad.adLoadCallback.onAdLoaded(ad);
      expect(
        ((await loading) as AdFailed<void>).failure.code,
        'load_cancelled',
      );
      expect(plugin.instanceManager.adFor(0), isNull);
    });

    test('inter chuyển sang placement khác: doanh thu tính cho placement '
        'nhận', () async {
      final loading = repository.load(inter);
      await Future<void>.delayed(Duration.zero);
      final ad = plugin.instanceManager.adFor(0)! as InterstitialAd;
      ad.adLoadCallback.onAdLoaded(ad);
      expect((await loading).isSuccess, isTrue);

      expect((await repository.load(otherInter)).isSuccess, isTrue);
      expect(
        calls.where((c) => c.method == 'loadInterstitialAd'),
        hasLength(1),
      );
      expect(repository.canShow(otherInter), isTrue);
      expect(repository.getStatus(inter), AdLoadStatus.idle);
      ad.onPaidEvent!(ad, 1200, PrecisionType.estimated, 'USD');
      expect(events, [
        'loaded ${inter.key}',
        'loaded ${otherInter.key}',
        'paid ${otherInter.key}',
      ]);
    });

    test('lỗi về muộn của lượt cũ không xoá ad của lượt mới', () async {
      final first = repository.load(inter);
      await Future<void>.delayed(Duration.zero);
      final oldAd = plugin.instanceManager.adFor(0)! as InterstitialAd;
      await repository.clear(inter);
      final second = repository.load(inter);
      await Future<void>.delayed(Duration.zero);
      final newAd = plugin.instanceManager.adFor(1)! as InterstitialAd;
      newAd.adLoadCallback.onAdLoaded(newAd);
      expect((await second).isSuccess, isTrue);
      oldAd.adLoadCallback.onAdFailedToLoad(
        LoadAdError(3, 'domain', 'no fill', null),
      );
      expect(((await first) as AdFailed<void>).failure.code, 'load_cancelled');
      expect(repository.canShow(inter), isTrue);
      expect(
        calls.where((c) => c.method == 'loadInterstitialAd'),
        hasLength(2),
      );
    });
  });

  group('Lấy ad chưa dùng của placement cùng loại, cùng chuỗi ID', () {
    const nativeB = AdPlacement(
      key: 'native_home.native',
      type: AdType.native,
      nativeFactoryId: 'otherFactory',
    );
    const nativeOtherIds = AdPlacement(
      key: 'native_other.native',
      type: AdType.native,
      nativeFactoryId: 'nativeFactory',
    );
    const rewardA = AdPlacement(key: 'reward_a.reward', type: AdType.rewarded);
    const rewardB = AdPlacement(key: 'reward_b.reward', type: AdType.rewarded);
    const aoaA = AdPlacement(key: 'aoa_a.aoa', type: AdType.appOpen);
    const aoaB = AdPlacement(key: 'aoa_b.aoa', type: AdType.appOpen);

    late _RecordingService service;

    setUp(() async {
      service = _RecordingService();
      await CoreAds.initialize(
        config({
          inter: 'i1',
          otherInter: 'i1',
          native: 'n1',
          nativeB: 'n1',
          nativeOtherIds: 'n2',
          rewardA: 'r1',
          rewardB: 'r1',
          aoaA: 'r1',
          aoaB: 'r1',
        }),
        service: service,
      );
    });

    test('inter chưa có ad: lấy ad chưa hiện, không gửi request', () async {
      await CoreAds.load(inter);
      expect((await CoreAds.load(otherInter)).isSuccess, isTrue);
      expect(service.loads, [inter.key]);
      expect(service.moves, ['${inter.key} -> ${otherInter.key}']);
      expect(CoreAds.getStatus(otherInter), AdLoadStatus.ready);
      expect(CoreAds.getStatus(inter), AdLoadStatus.idle);

      // Hiện và sự kiện tính cho placement nhận.
      expect((await CoreAds.showInterstitial(otherInter)).isSuccess, isTrue);
      expect(service.shows, [otherInter.key]);
    });

    test('hiện khi chưa tải: lấy ad chưa hiện của placement khác', () async {
      await CoreAds.load(inter);
      expect((await CoreAds.showInterstitial(otherInter)).isSuccess, isTrue);
      expect(service.shows, [otherInter.key]);
      expect(service.loads, [inter.key]);
      expect(CoreAds.canShow(inter), isFalse);
    });

    test('đã có ad thì không lấy; khác loại dù cùng ID không lấy', () async {
      // Hai lượt tải chạy cùng lúc: cả hai placement có ad riêng.
      service.holdLoads = true;
      final loading = [CoreAds.load(inter), CoreAds.load(otherInter)];
      await Future<void>.delayed(Duration.zero);
      service
        ..completeLoad(inter)
        ..completeLoad(otherInter)
        ..holdLoads = false;
      await Future.wait(loading);
      expect(CoreAds.takeLoadedAd(inter), isFalse);
      expect(CoreAds.takeLoadedAd(otherInter), isFalse);
      await CoreAds.load(rewardA);
      // App Open cùng ID với reward: không lấy ad reward.
      expect(CoreAds.takeLoadedAd(aoaA), isFalse);
      expect(service.moves, isEmpty);
    });

    test(
      'preferAdOf: lấy ad đó trước, ad đang có sang placement kia',
      () async {
        final service = _RecordingService();
        await CoreAds.initialize(
          config({inter: 'i1', otherInter: 'splash'}),
          service: service,
        );
        await CoreAds.load(inter);
        await CoreAds.load(otherInter);
        expect(CoreAds.takeLoadedAd(inter, preferAdOf: otherInter), isTrue);
        expect(CoreAds.getStatus(inter), AdLoadStatus.ready);
        expect(CoreAds.getStatus(otherInter), AdLoadStatus.ready);
        expect(service.moves, ['${otherInter.key} -> ${inter.key}']);
        // Khác loại: bỏ qua preferAdOf.
        expect(CoreAds.takeLoadedAd(inter, preferAdOf: native), isFalse);
      },
    );

    test('reward và App Open lấy trong cùng loại', () async {
      await CoreAds.load(rewardA);
      final reward = await CoreAds.showRewarded(
        placement: rewardB,
        onRewardEarned: () {},
      );
      expect(reward.isSuccess, isTrue);
      expect(service.shows, [rewardB.key]);

      await CoreAds.load(aoaA);
      await CoreAds.load(aoaB);
      expect(service.loads, [rewardA.key, aoaA.key]);
      expect(CoreAds.getStatus(aoaB), AdLoadStatus.ready);
    });

    Future<void> openAndClose(
      WidgetTester tester,
      AdPlacement placement, {
      bool impress = false,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    body: AdsNative(placement: placement, height: 200),
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      if (impress) service.impress(placement);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
    }

    testWidgets('native bị trả về (màn đóng, chưa impression): placement cùng '
        'chuỗi ID lấy, không tải', (tester) async {
      await openAndClose(tester, native);
      expect((await CoreAds.load(nativeB)).isSuccess, isTrue);
      expect(service.loads, [native.key]);
      expect(service.moves, ['${native.key} -> ${nativeB.key}']);
      expect(CoreAds.getStatus(native), AdLoadStatus.idle);
      expect(CoreAds.getStatus(nativeB), AdLoadStatus.ready);
    });

    testWidgets('native khác chuỗi ID không lấy', (tester) async {
      await openAndClose(tester, native);
      await CoreAds.load(nativeOtherIds);
      expect(service.loads, [native.key, nativeOtherIds.key]);
      expect(CoreAds.getStatus(native), AdLoadStatus.ready);
    });

    test('native tải sẵn chưa vào màn nào: giữ cho màn của nó', () async {
      await CoreAds.load(native);
      await CoreAds.load(nativeB);
      expect(service.loads, [native.key, nativeB.key]);
      expect(service.moves, isEmpty);
    });

    testWidgets('native đã có impression: bỏ, không cho lấy', (tester) async {
      await openAndClose(tester, native, impress: true);
      await CoreAds.load(nativeB);
      expect(service.loads, [native.key, nativeB.key]);
      expect(service.moves, isEmpty);
    });

    testWidgets('placement của ad bị trả về được gọi tải lại: giữ ad', (
      tester,
    ) async {
      await openAndClose(tester, native);
      // Màn của nó sắp mở lại (tải trước).
      await CoreAds.load(native);
      await CoreAds.load(nativeB);
      expect(service.loads, [native.key, nativeB.key]);
      expect(CoreAds.getStatus(native), AdLoadStatus.ready);
    });

    testWidgets('chuyển native lỗi: ad ở lại, placement nhận tự tải', (
      tester,
    ) async {
      service.transferFails = true;
      await openAndClose(tester, native);
      await CoreAds.load(nativeB);
      expect(service.loads, [native.key, nativeB.key]);
      expect(CoreAds.getStatus(native), AdLoadStatus.ready);
    });

    test(
      'đang chuyển native: lượt tải của placement cho đợi kết quả',
      () async {
        final manager = NativeManager(
          service: service,
          consentManager: ConsentManager(),
          placement: native,
        );
        expect((await manager.load()).isSuccess, isTrue);
        manager
          ..markRendered()
          ..release();
        expect(manager.canLend, isTrue);
        final moving = Completer<bool>();
        final lending = manager.lend(() => moving.future);
        expect(manager.canLend, isFalse);
        expect(manager.status, AdLoadStatus.loading);
        final reload = manager.load();
        moving.complete(true);
        expect(await lending, isNotNull);
        // Ad đã sang chỗ khác: lượt tải của placement gửi request mới.
        expect((await reload).isSuccess, isTrue);
        expect(service.loads, [native.key, native.key]);
      },
    );
  });

  group('3a inter Splash về muộn', () {
    late _RecordingService service;
    late AdScenarioController ads;

    setUp(() async {
      service = _RecordingService();
      ads = AdScenarioController(
        initialScript: AdScript.parse(
          adConfigJson(
            settings: {
              'splash_fallback': ['inter_language'],
            },
            fullSettings: {'inter_gap_ms': 60000},
            full: {
              'ads_splash': {'type': 'splash', 'ad_type': 'inter'},
              'inter_home': {'type': 'inter', 'ad_type': 'inter'},
              'inter_other': {'type': 'inter', 'ad_type': 'inter'},
              'inter_language': {'type': 'inter', 'ad_type': 'inter'},
            },
          ),
        ),
        resolveAdUnitIds: (name, type) => [name],
        buildAdsConfig: (ids) =>
            AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
        initializeAds: (config) => CoreAds.initialize(config, service: service),
      );
      expect((await ads.initialize()).isSuccess, isTrue);
    });

    tearDown(() => ads.dispose());

    AdPlacement interOf(String key) => ads.resolve(key).interstitial!.placement;

    Future<AdScenarioShowResult> show(WidgetTester tester, String key) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      );
      final showing = ads.showFullscreenAds(context, key);
      await tester.pumpAndSettle();
      return showing;
    }

    testWidgets('inter lặp lại hiện ad Splash trước, không tải ad của nó', (
      tester,
    ) async {
      // Splash đã thôi chờ; ad của nó mới về.
      await CoreAds.load(interOf('ads_splash'));
      final preloaded = await ads.preloadScenario('inter_home');
      expect(preloaded[interOf('inter_home')]!.isSuccess, isTrue);
      expect(service.loads, [interOf('ads_splash').key]);

      final result = await show(tester, 'inter_home');
      expect(result.adShown, isTrue);
      // Ad Splash chuyển sang inter_home: hiện và sự kiện tính cho inter_home.
      expect(service.moves, [
        '${interOf('ads_splash').key} -> ${interOf('inter_home').key}',
      ]);
      expect(service.shows, [interOf('inter_home').key]);
      expect(service.loads, [interOf('ads_splash').key]);
      expect(CoreAds.getStatus(interOf('ads_splash')), AdLoadStatus.idle);
      // Khoảng nghỉ ghi cho lượt hiện này.
      expect(CoreAds.canAttemptShow(interOf('inter_other')), isFalse);
    });

    testWidgets('placement đã có ad: hiện ad Splash, ad của nó sang Splash', (
      tester,
    ) async {
      await CoreAds.load(interOf('inter_home'));
      await CoreAds.load(interOf('ads_splash'));
      final result = await show(tester, 'inter_home');
      expect(result.adShown, isTrue);
      expect(service.shows, [interOf('inter_home').key]);
      // Ad của inter_home nằm ở Splash, inter lặp lại sau lấy được.
      expect(CoreAds.getStatus(interOf('ads_splash')), AdLoadStatus.ready);
      expect(CoreAds.getStatus(interOf('inter_home')), AdLoadStatus.idle);
    });

    testWidgets('khoảng nghỉ chưa hết: không lấy ad Splash, để cho lần sau', (
      tester,
    ) async {
      expect((await show(tester, 'inter_other')).adShown, isTrue);
      await CoreAds.load(interOf('ads_splash'));
      // showInterstitial(key) không tự kiểm khoảng nghỉ trước khi hiện.
      final result = await ads.coordinator.showInterstitial('inter_home');
      expect(result.isSuccess, isFalse);
      expect(service.moves, isEmpty);
      expect(CoreAds.getStatus(interOf('ads_splash')), AdLoadStatus.ready);
    });

    testWidgets('hết ad Splash thì về ad của chính placement', (tester) async {
      final result = await show(tester, 'inter_home');
      expect(result.adShown, isTrue);
      expect(service.shows, [interOf('inter_home').key]);
    });

    testWidgets('placement trong splash_fallback không dùng ad Splash', (
      tester,
    ) async {
      await CoreAds.load(interOf('ads_splash'));
      final result = await show(tester, 'inter_language');
      expect(result.adShown, isTrue);
      expect(service.shows, [interOf('inter_language').key]);
      expect(CoreAds.getStatus(interOf('ads_splash')), AdLoadStatus.ready);
    });
  });
}

class _Toggle extends StatefulWidget {
  const _Toggle({required this.show, required this.child});

  final bool show;
  final Widget child;

  @override
  State<_Toggle> createState() => _ToggleState();
}

class _ToggleState extends State<_Toggle> {
  late bool _show = widget.show;

  void set(bool show) => setState(() => _show = show);

  @override
  Widget build(BuildContext context) =>
      _show ? widget.child : const SizedBox.shrink();
}

/// Service giả ghi lại lần tải / hiện / xoá / chuyển ad; [impress] báo
/// impression như SDK.
class _RecordingService
    implements AdsService, NativeAdTransfer, FullScreenAdTransfer {
  final List<String> loads = [];
  final List<String> shows = [];
  final List<String> clears = [];
  final List<String> moves = [];

  /// Placement đang giữ ad đã tải.
  final Set<AdPlacement> held = {};

  /// Tầng native không chuyển được ad (vd factory của app).
  bool transferFails = false;
  final Map<AdPlacement, Completer<AdResult<void>>> _pending = {};
  bool holdLoads = false;
  bool failInit = false;
  bool disposed = false;
  AdsConfig? _config;

  void impress(AdPlacement placement) => _config?.callbacks.onImpression?.call(
    AdsEvent(placement: placement, network: AdNetwork.google),
  );

  void completeLoad(AdPlacement placement) {
    held.add(placement);
    _pending.remove(placement)!.complete(const AdResult.success(null));
  }

  @override
  Future<AdResult<void>> initialize(AdsConfig config) async {
    if (failInit) {
      return const AdResult.failure(
        AdFailure(code: 'init_failed', message: 'Test failure'),
      );
    }
    _config = config;
    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) {
    loads.add(placement.key);
    if (!holdLoads) {
      held.add(placement);
      return Future.value(const AdResult.success(null));
    }
    return (_pending[placement] = Completer<AdResult<void>>()).future;
  }

  @override
  Future<AdResult<void>> show(
    AdPlacement placement, {
    void Function()? onShown,
  }) async {
    shows.add(placement.key);
    held.remove(placement);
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
  }) async => const AdResult.success(null);

  @override
  Widget banner(AdPlacement placement) => const SizedBox.shrink();

  @override
  Widget nativeAd(AdPlacement placement) => const SizedBox.expand();

  @override
  Future<String?> nativeHeadline(AdPlacement placement) async => null;

  @override
  Future<bool> transferNative({
    required AdPlacement from,
    required AdPlacement to,
  }) async {
    if (transferFails || !held.contains(from)) return false;
    return swapFullScreenAd(from: from, to: to);
  }

  @override
  bool swapFullScreenAd({required AdPlacement from, required AdPlacement to}) {
    if (!held.contains(from)) return false;
    if (!held.contains(to)) held.remove(from);
    held.add(to);
    moves.add('${from.key} -> ${to.key}');
    return true;
  }

  @override
  Future<void> clear(AdPlacement placement) async {
    clears.add(placement.key);
    held.remove(placement);
  }

  @override
  Future<void> clearType(AdType type) async {}

  @override
  Future<void> dispose() async => disposed = true;
}
