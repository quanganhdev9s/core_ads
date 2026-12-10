import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/core/init/ads_init_retry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/ad_config_json.dart';

void main() {
  group('AdsInitRetry', () {
    late StreamController<List<ConnectivityResult>> network;
    late int attempts;
    late bool succeed;
    late AdsInitRetry retry;

    setUp(() {
      network = StreamController<List<ConnectivityResult>>();
      attempts = 0;
      succeed = false;
      retry = AdsInitRetry(
        attempt: () async {
          attempts++;
          return succeed;
        },
        connectivityChanges: () => network.stream,
      );
    });

    tearDown(() => retry.stop());

    testWidgets('thử lại sau 2, 4, 8 giây rồi chờ có mạng mới', (tester) async {
      retry.start();
      // Trạng thái mạng hiện tại tới ngay khi bắt đầu: chỉ ghi lại.
      network.add([ConnectivityResult.wifi]);
      await tester.pump(const Duration(milliseconds: 1999));
      expect(attempts, 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(attempts, 1);
      await tester.pump(const Duration(seconds: 4));
      expect(attempts, 2);
      await tester.pump(const Duration(seconds: 8));
      expect(attempts, 3);

      await tester.pump(const Duration(minutes: 5));
      expect(attempts, 3);
      expect(retry.isWaitingForNetwork, isTrue);

      // Mạng cũ báo lại, hay mất mạng: không thử.
      network.add([ConnectivityResult.wifi]);
      network.add([ConnectivityResult.none]);
      await tester.pump();
      expect(attempts, 3);

      // Có mạng lại: thử ngay, lỗi thì chạy lại lịch 2/4/8 giây.
      network.add([ConnectivityResult.wifi]);
      await tester.pump();
      expect(attempts, 4);
      await tester.pump(const Duration(seconds: 2));
      expect(attempts, 5);

      succeed = true;
      await tester.pump(const Duration(seconds: 4));
      expect(attempts, 6);
      expect(retry.isActive, isFalse);
      expect(network.hasListener, isFalse);
      await tester.pump(const Duration(seconds: 8));
      expect(attempts, 6);
    });

    testWidgets('đổi mạng trong lúc đang đếm giờ không thử thêm', (
      tester,
    ) async {
      retry.start();
      await tester.pump(const Duration(seconds: 1));
      network.add([ConnectivityResult.none]);
      network.add([ConnectivityResult.mobile]);
      await tester.pump(const Duration(milliseconds: 999));
      expect(attempts, 0);
      await tester.pump(const Duration(milliseconds: 1));
      expect(attempts, 1);
      retry.stop();
    });

    testWidgets('tới lượt khi app ở nền thì để dành tới lúc quay lại', (
      tester,
    ) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      retry.start();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 30));
      expect(attempts, 0);

      succeed = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(attempts, 1);
      expect(retry.isActive, isFalse);
    });
  });

  group('AdScenarioController thử lại khởi tạo', () {
    final script = adConfigJson(
      full: {
        'banner_home': {'type': 'banner', 'ad_type': 'banner'},
        'banner_detail': {'type': 'banner', 'ad_type': 'banner'},
      },
    );

    late StreamController<List<ConnectivityResult>> network;
    late _LoadRecordingRepository repository;
    late List<AdFailure> failures;
    late int initCalls;

    setUp(() {
      network = StreamController<List<ConnectivityResult>>();
      repository = _LoadRecordingRepository();
      failures = [];
      initCalls = 0;
    });

    tearDown(CoreAds.dispose);

    AdScenarioController controller({bool retry = true}) =>
        AdScenarioController(
          initialScript: AdScript.parse(script),
          resolveAdUnitIds: (name, type) => [name],
          buildAdsConfig: (ids) => AdsConfig(
            environment: AdsEnvironment.test,
            adUnitIds: ids,
            retryInitOnNetworkRestore: retry,
          ),
          initializeAds: (config) {
            initCalls++;
            if (failures.isNotEmpty) {
              return Future.value(AdResult.failure(failures.removeAt(0)));
            }
            return CoreAds.initialize(config, repository: repository);
          },
          connectivityChanges: () => network.stream,
        );

    const umpFailure = AdFailure(
      code: 'ump_request_failed',
      message: 'No network',
    );

    Widget slot(AdScenarioController ads, String key) => SizedBox(
      height: 60,
      child: CoreAdSlot(controller: ads, placementKey: key),
    );

    testWidgets('thử lại được thì chỉ màn đang hiện tải; màn dưới tải khi '
        'quay về', (tester) async {
      final ads = controller();
      addTearDown(ads.dispose);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: Scaffold(body: slot(ads, 'banner_home')),
        ),
      );
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(body: slot(ads, 'banner_detail')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      failures.addAll([umpFailure, umpFailure]);
      final result = await ads.initialize();
      expect((result as AdFailed<void>).failure.code, 'ump_request_failed');
      expect(ads.isInitialized, isFalse);
      expect(ads.isRetryingInitialize, isTrue);

      await tester.pump(const Duration(seconds: 2));
      expect(initCalls, 2);
      expect(ads.isInitialized, isFalse);

      await tester.pump(const Duration(seconds: 4));
      expect(initCalls, 3);
      expect(ads.isInitialized, isTrue);
      expect(ads.isRetryingInitialize, isFalse);
      expect(network.hasListener, isFalse);

      await tester.pump();
      expect(repository.loads, ['banner_detail.banner']);
      expect(find.byType(AdsBanner, skipOffstage: false), findsOneWidget);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(repository.loads, ['banner_detail.banner', 'banner_home.banner']);
    });

    testWidgets('ô ở tab bị ẩn chờ tới khi tab hiện', (tester) async {
      final ads = controller();
      addTearDown(ads.dispose);
      var tab = 0;
      late StateSetter setTab;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setTab = setState;
                return IndexedStack(
                  index: tab,
                  children: [
                    slot(ads, 'banner_home'),
                    slot(ads, 'banner_detail'),
                  ],
                );
              },
            ),
          ),
        ),
      );

      failures.add(umpFailure);
      await ads.initialize();
      await tester.pump(const Duration(seconds: 2));
      expect(ads.isInitialized, isTrue);
      await tester.pump();
      expect(repository.loads, ['banner_home.banner']);

      setTab(() => tab = 1);
      await tester.pump();
      expect(repository.loads, ['banner_home.banner', 'banner_detail.banner']);
    });

    testWidgets('khởi tạo bình thường: ô của màn đang hiện tải ngay', (
      tester,
    ) async {
      final ads = controller();
      addTearDown(ads.dispose);
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: slot(ads, 'banner_home'))),
      );
      expect((await ads.initialize()).isSuccess, isTrue);
      await tester.pump();
      expect(repository.loads, ['banner_home.banner']);
      expect(ads.isRetryingInitialize, isFalse);
    });

    testWidgets('tắt retryInitOnNetworkRestore thì lỗi là thôi', (
      tester,
    ) async {
      final ads = controller(retry: false);
      addTearDown(ads.dispose);
      failures.add(umpFailure);
      expect((await ads.initialize()).isFailure, isTrue);
      expect(ads.isRetryingInitialize, isFalse);
      expect(network.hasListener, isFalse);
      await tester.pump(const Duration(minutes: 1));
      expect(initCalls, 1);
      expect(ads.isInitialized, isFalse);
    });

    testWidgets('ID test trên bản production thì không thử lại', (
      tester,
    ) async {
      final ads = controller();
      addTearDown(ads.dispose);
      failures.add(const AdFailure.testAdUnitInProduction());
      expect((await ads.initialize()).isFailure, isTrue);
      expect(ads.isRetryingInitialize, isFalse);
      await tester.pump(const Duration(minutes: 1));
      expect(initCalls, 1);
    });

    testWidgets('lần thử lại dùng ID của script mới nhất', (tester) async {
      final configs = <AdsConfig>[];
      final ads = AdScenarioController(
        initialScript: AdScript.parse(script),
        resolveAdUnitIds: (name, type) => [name],
        buildAdsConfig: (ids) =>
            AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
        initializeAds: (config) async {
          configs.add(config);
          return configs.length == 1
              ? const AdResult.failure(umpFailure)
              : const AdResult.success(null);
        },
        connectivityChanges: () => network.stream,
      );
      addTearDown(ads.dispose);

      await ads.initialize();
      final next = adConfigJson(
        full: {
          'banner_home': {
            'type': 'banner',
            'ad_type': 'banner',
            'ad_ids': {
              'banner': ['new_banner_id'],
            },
          },
        },
      );
      expect((await ads.applyRemoteJson(next)).isSuccess, isTrue);
      expect(ads.isInitialized, isFalse);

      await tester.pump(const Duration(seconds: 2));
      expect(ads.isInitialized, isTrue);
      expect(configs, hasLength(2));
      expect(
        configs.first.adUnitIds.values.values,
        isNot(contains('new_banner_id')),
      );
      expect(configs.last.adUnitIds.values.values, contains('new_banner_id'));
    });
  });
}

/// Ghi lại key của từng placement được tải.
class _LoadRecordingRepository implements AdsRepository {
  final List<String> loads = [];

  @override
  Future<AdResult<void>> initialize() async => const AdResult.success(null);

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async {
    loads.add(placement.key);
    return const AdResult.success(null);
  }

  @override
  AdLoadStatus getStatus(AdPlacement placement) => AdLoadStatus.idle;

  @override
  Widget banner(AdPlacement placement) => const SizedBox.expand();

  @override
  Future<void> clear(AdPlacement placement) async {}

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
