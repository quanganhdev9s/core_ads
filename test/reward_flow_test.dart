import 'dart:async';

import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/core/network/ads_network.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/ad_config_json.dart';

/// `AdScenarioController.showRewardAds`: màn chờ phủ toàn màn khi reward chưa
/// tải xong (như luồng inter), chờ tối đa 15 giây.
void main() {
  tearDown(AdsNetwork.instance.debugReset);

  final source = adConfigJson(
    full: {
      'reward_unlock': {'type': 'reward', 'ad_type': 'reward'},
      'reward_inter_unlock': {
        'type': 'reward_inter',
        'ad_type': 'reward_inter',
      },
      'reward_off': {'type': 'reward', 'ad_type': 'reward', 'enable': false},
      'inter_home': {'type': 'inter', 'ad_type': 'inter'},
    },
  );

  Future<
    ({
      AdScenarioController ads,
      _RewardRepository repository,
      List<AdRewardResult> results,
      int Function() earned,
    })
  >
  pumpRewardButton(WidgetTester tester, {String key = 'reward_unlock'}) async {
    final repository = _RewardRepository();
    final ads = AdScenarioController(
      initialScript: AdScript.parse(source, scenario: AdScriptScenario.full),
      resolveAdUnitIds: (name, type) => [name],
      buildAdsConfig: (ids) =>
          AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
      initializeAds: (config) =>
          CoreAds.initialize(config, repository: repository),
    );
    expect((await ads.initialize()).isSuccess, isTrue);
    final results = <AdRewardResult>[];
    var earned = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async => results.add(
                await ads.showRewardAds(
                  context,
                  key,
                  onRewardEarned: () => earned++,
                ),
              ),
              child: const Text('Watch ad'),
            ),
          ),
        ),
      ),
    );
    return (
      ads: ads,
      repository: repository,
      results: results,
      earned: () => earned,
    );
  }

  Future<void> tearDownFlow(
    WidgetTester tester,
    AdScenarioController ads,
  ) async {
    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  }

  testWidgets('ad already loaded: shows at once without the loading screen', (
    tester,
  ) async {
    final flow = await pumpRewardButton(tester);
    flow.repository.ready.add('reward_unlock.reward');

    await tester.tap(find.text('Watch ad'));
    await tester.pump();
    expect(find.byType(AdLoadingView), findsNothing);
    expect(flow.repository.loadedKeys, isEmpty);
    expect(flow.repository.shows, ['reward:reward_unlock.reward']);

    flow.repository.earn();
    flow.repository.completeShow();
    await tester.pumpAndSettle();
    expect(flow.earned(), 1);
    expect(flow.results.single.status, AdRewardStatus.rewarded);
    expect(flow.results.single.rewarded, isTrue);
    // Reward không ghi mốc khoảng nghỉ inter (mục 10 chưa chốt).
    expect(flow.repository.markedShown, isEmpty);
    expect(flow.ads.isFullscreenFlowActive, isFalse);

    await tearDownFlow(tester, flow.ads);
  });

  testWidgets(
    'not loaded: covers the screen while loading; the loading screen stays '
    'under the ad until the ad covers the app',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final flow = await pumpRewardButton(tester);

      await tester.tap(find.text('Watch ad'));
      await tester.pump();
      expect(find.byType(AdLoadingView), findsOneWidget);
      expect(find.text('Loading ad'), findsOneWidget);
      expect(flow.repository.loadedKeys, ['reward_unlock.reward']);
      expect(flow.ads.isFullscreenFlowActive, isTrue);

      // Back không đóng màn chờ.
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(AdLoadingView), findsOneWidget);

      flow.repository.completeLoad();
      await tester.pump();
      expect(flow.repository.shows, ['reward:reward_unlock.reward']);
      // Quảng cáo chưa phủ app: màn chờ còn đó, không lộ màn cũ.
      expect(find.byType(AdLoadingView), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.byType(AdLoadingView), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      flow.repository.completeShow();
      await tester.pumpAndSettle();
      expect(flow.earned(), 0);
      expect(flow.results.single.status, AdRewardStatus.skipped);
      expect(flow.ads.isFullscreenFlowActive, isFalse);

      await tearDownFlow(tester, flow.ads);
    },
  );

  testWidgets('the loading screen also closes when the show ends', (
    tester,
  ) async {
    final flow = await pumpRewardButton(tester);

    await tester.tap(find.text('Watch ad'));
    await tester.pump();
    flow.repository.completeLoad();
    await tester.pump();
    expect(find.byType(AdLoadingView), findsOneWidget);

    flow.repository.earn();
    flow.repository.completeShow();
    await tester.pumpAndSettle();
    expect(find.byType(AdLoadingView), findsNothing);
    expect(flow.results.single.status, AdRewardStatus.rewarded);
    expect(flow.earned(), 1);

    await tearDownFlow(tester, flow.ads);
  });

  testWidgets('load fails: the loading screen offers Try again or close', (
    tester,
  ) async {
    final flow = await pumpRewardButton(tester);

    await tester.tap(find.text('Watch ad'));
    await tester.pump();
    flow.repository.failLoad();
    await tester.pump();
    // Màn chờ không tự đóng: báo lỗi + Try again, luồng vẫn đang chờ user.
    expect(find.text("Couldn't load ad"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(flow.results, isEmpty);
    expect(flow.ads.isFullscreenFlowActive, isTrue);

    // Đóng: như Huỷ của base Android, kết quả skipped.
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(AdLoadingView), findsNothing);
    expect(flow.repository.shows, isEmpty);
    expect(flow.results.single.status, AdRewardStatus.skipped);
    expect(flow.ads.isFullscreenFlowActive, isFalse);

    await tearDownFlow(tester, flow.ads);
  });

  testWidgets('Try again loads the ad again and shows it', (tester) async {
    final flow = await pumpRewardButton(tester);

    await tester.tap(find.text('Watch ad'));
    await tester.pump();
    flow.repository.failLoad();
    await tester.pump();

    await tester.tap(find.text('Try again'));
    await tester.pump();
    // Quay lại màn chờ, tải lần 2.
    expect(find.text("Couldn't load ad"), findsNothing);
    expect(find.text('Loading ad'), findsOneWidget);
    expect(flow.repository.loadedKeys, [
      'reward_unlock.reward',
      'reward_unlock.reward',
    ]);

    flow.repository.completeLoad();
    await tester.pump();
    expect(flow.repository.shows, ['reward:reward_unlock.reward']);

    flow.repository.earn();
    flow.repository.completeShow();
    await tester.pumpAndSettle();
    expect(find.byType(AdLoadingView), findsNothing);
    expect(flow.results.single.status, AdRewardStatus.rewarded);

    await tearDownFlow(tester, flow.ads);
  });

  testWidgets('the close button stops waiting: skipped, the load goes on', (
    tester,
  ) async {
    final flow = await pumpRewardButton(tester);

    await tester.tap(find.text('Watch ad'));
    await tester.pump();
    expect(find.byIcon(Icons.close), findsOneWidget);
    // Đang tải thì chưa có Try again.
    expect(find.text('Try again'), findsNothing);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(AdLoadingView), findsNothing);
    expect(flow.results.single.status, AdRewardStatus.skipped);
    expect(flow.repository.shows, isEmpty);
    expect(flow.ads.isFullscreenFlowActive, isFalse);

    // Lượt tải không bị huỷ: ad về thì lần bấm sau hiện ngay, không tải lại.
    flow.repository.completeLoad();
    await tester.pump();
    await tester.tap(find.text('Watch ad'));
    await tester.pump();
    expect(find.byType(AdLoadingView), findsNothing);
    expect(flow.repository.loadedKeys, ['reward_unlock.reward']);
    expect(flow.repository.shows, ['reward:reward_unlock.reward']);

    flow.repository.completeShow();
    await tester.pumpAndSettle();
    await tearDownFlow(tester, flow.ads);
  });

  testWidgets('waits at most 15 seconds, then Try again; the late ad is kept', (
    tester,
  ) async {
    final flow = await pumpRewardButton(tester);

    await tester.tap(find.text('Watch ad'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 14));
    expect(find.text('Loading ad'), findsOneWidget);
    expect(flow.results, isEmpty);

    // Hết giờ: như dialog của base Android, đổi sang báo lỗi + Try again.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text("Couldn't load ad"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(flow.results, isEmpty);
    expect(flow.ads.isFullscreenFlowActive, isTrue);

    // Try again gọi tải lại; ad về thì hiện ngay.
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(find.text('Loading ad'), findsOneWidget);
    expect(flow.repository.loadedKeys, hasLength(2));
    flow.repository.completeLoad();
    await tester.pump();
    expect(flow.repository.shows, ['reward:reward_unlock.reward']);

    flow.repository.completeShow();
    await tester.pumpAndSettle();
    expect(flow.results.single.status, AdRewardStatus.skipped);
    expect(find.byType(AdLoadingView), findsNothing);
    expect(flow.ads.isFullscreenFlowActive, isFalse);

    await tearDownFlow(tester, flow.ads);
  });

  testWidgets('timeout, then close: skipped; the late ad shows on next tap', (
    tester,
  ) async {
    final flow = await pumpRewardButton(tester);

    await tester.tap(find.text('Watch ad'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(AdLoadingView), findsNothing);
    expect(flow.results.single.status, AdRewardStatus.skipped);

    flow.repository.completeLoad();
    await tester.pump();
    await tester.tap(find.text('Watch ad'));
    await tester.pump();
    expect(find.byType(AdLoadingView), findsNothing);
    expect(flow.repository.shows, ['reward:reward_unlock.reward']);

    flow.repository.completeShow();
    await tester.pumpAndSettle();
    await tearDownFlow(tester, flow.ads);
  });

  testWidgets(
    'network cannot reach the internet: failed screen with Try again',
    (tester) async {
      final flow = await pumpRewardButton(tester);
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);

      await tester.tap(find.text('Watch ad'));
      await tester.pump();
      // Không chờ: báo lỗi ngay trên màn chờ, như dialog của base Android.
      expect(find.text("Couldn't load ad"), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(flow.results, isEmpty);
      // Còn đường mạng: lượt tải vẫn đi, ad về để cho lần sau.
      expect(flow.repository.loadedKeys, ['reward_unlock.reward']);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.byType(AdLoadingView), findsNothing);
      expect(flow.results.single.status, AdRewardStatus.skipped);

      flow.repository.failLoad();
      await tearDownFlow(tester, flow.ads);
    },
  );

  testWidgets('network back, Try again loads and shows the ad', (tester) async {
    final flow = await pumpRewardButton(tester);
    AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);

    await tester.tap(find.text('Watch ad'));
    await tester.pump();
    expect(find.text('Try again'), findsOneWidget);
    flow.repository.failLoad();

    AdsNetwork.instance.debugOverride(AdsNetworkStatus.online);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(find.text('Loading ad'), findsOneWidget);
    flow.repository.completeLoad();
    await tester.pump();
    expect(flow.repository.shows, ['reward:reward_unlock.reward']);

    flow.repository.earn();
    flow.repository.completeShow();
    await tester.pumpAndSettle();
    expect(flow.results.single.status, AdRewardStatus.rewarded);

    await tearDownFlow(tester, flow.ads);
  });

  testWidgets('network drops while waiting: failed screen with Try again', (
    tester,
  ) async {
    final flow = await pumpRewardButton(tester);

    await tester.tap(find.text('Watch ad'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Loading ad'), findsOneWidget);

    AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);
    await tester.pump();
    expect(find.text("Couldn't load ad"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(flow.repository.shows, isEmpty);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(AdLoadingView), findsNothing);
    expect(flow.results.single.status, AdRewardStatus.skipped);

    flow.repository.failLoad();
    await tearDownFlow(tester, flow.ads);
  });

  testWidgets('reward_inter placement shows a rewarded interstitial', (
    tester,
  ) async {
    final flow = await pumpRewardButton(tester, key: 'reward_inter_unlock');

    await tester.tap(find.text('Watch ad'));
    await tester.pump();
    expect(find.byType(AdLoadingView), findsOneWidget);
    flow.repository.completeLoad();
    await tester.pump();
    expect(flow.repository.shows, [
      'reward_inter:reward_inter_unlock.reward_inter',
    ]);

    flow.repository.earn();
    flow.repository.completeShow();
    await tester.pumpAndSettle();
    expect(flow.results.single.status, AdRewardStatus.rewarded);

    await tearDownFlow(tester, flow.ads);
  });

  testWidgets('disabled placement: unavailable, nothing loads', (tester) async {
    final flow = await pumpRewardButton(tester, key: 'reward_off');

    await tester.tap(find.text('Watch ad'));
    await tester.pumpAndSettle();
    expect(find.byType(AdLoadingView), findsNothing);
    expect(flow.repository.loadedKeys, isEmpty);
    expect(flow.results.single.status, AdRewardStatus.unavailable);
    expect(flow.results.single.failure, isNull);

    await tearDownFlow(tester, flow.ads);
  });

  testWidgets('one fullscreen flow at a time', (tester) async {
    final flow = await pumpRewardButton(tester);
    final context = tester.element(find.text('Watch ad'));

    await tester.tap(find.text('Watch ad'));
    await tester.pump();
    expect(find.byType(AdLoadingView), findsOneWidget);

    // Bấm lần nữa / luồng inter trong lúc reward đang chờ: bị từ chối.
    final again = await flow.ads.showRewardAds(
      context,
      'reward_unlock',
      onRewardEarned: () {},
    );
    expect(again.status, AdRewardStatus.unavailable);
    expect(again.failure?.code, 'fullscreen_flow_active');
    final inter = await flow.ads.showFullscreenAds(context, 'inter_home');
    expect(
      (inter.fullscreenResult as AdFailed<void>).failure.code,
      'fullscreen_flow_active',
    );
    expect(flow.repository.loadedKeys, ['reward_unlock.reward']);

    flow.repository.failLoad();
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    await tearDownFlow(tester, flow.ads);
  });

  testWidgets('a placement that is not a reward throws', (tester) async {
    final flow = await pumpRewardButton(tester);
    final context = tester.element(find.text('Watch ad'));

    expect(
      () =>
          flow.ads.showRewardAds(context, 'inter_home', onRewardEarned: () {}),
      throwsArgumentError,
    );

    await tearDownFlow(tester, flow.ads);
  });
}

/// Reward tải / hiện theo lệnh của test; mỗi lần tải có thể giữ chờ.
class _RewardRepository implements AdsRepository {
  /// Key của placement đã tải xong, chưa hiện.
  final Set<String> ready = {};
  final List<String> loadedKeys = [];

  /// `reward:<key>` / `reward_inter:<key>` của các lần hiện.
  final List<String> shows = [];
  final List<String> markedShown = [];

  Completer<AdResult<void>>? _load;
  String? _loadingKey;
  Completer<AdResult<void>>? _show;
  void Function()? _onRewardEarned;

  void completeLoad() {
    ready.add(_loadingKey!);
    _load!.complete(const AdResult.success(null));
    _load = null;
  }

  void failLoad() {
    _load!.complete(const AdResult.failure(AdFailure.noFill()));
    _load = null;
  }

  void earn() => _onRewardEarned!();

  void completeShow() {
    _show!.complete(const AdResult.success(null));
    _show = null;
  }

  @override
  Future<AdResult<void>> initialize() async => const AdResult.success(null);

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) {
    loadedKeys.add(placement.key);
    _loadingKey = placement.key;
    return (_load = Completer<AdResult<void>>()).future;
  }

  @override
  AdLoadStatus getStatus(AdPlacement placement) =>
      ready.contains(placement.key) ? AdLoadStatus.ready : AdLoadStatus.idle;

  @override
  bool canShow(AdPlacement placement) => ready.contains(placement.key);

  @override
  bool canAttemptShow(AdPlacement placement) => true;

  Future<AdResult<void>> _startShow(
    String kind,
    AdPlacement placement,
    void Function() onRewardEarned,
  ) {
    shows.add('$kind:${placement.key}');
    ready.remove(placement.key);
    _onRewardEarned = onRewardEarned;
    return (_show = Completer<AdResult<void>>()).future;
  }

  @override
  Future<AdResult<void>> showRewarded({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) => _startShow('reward', placement, onRewardEarned);

  @override
  Future<AdResult<void>> showRewardedInterstitial({
    required AdPlacement placement,
    required void Function() onRewardEarned,
  }) => _startShow('reward_inter', placement, onRewardEarned);

  @override
  void markFullscreenShown(AdPlacement placement) =>
      markedShown.add(placement.key);

  @override
  Future<void> clear(AdPlacement placement) async {}

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
