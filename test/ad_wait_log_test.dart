import 'dart:async';

import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/consent/consent_manager.dart';
import 'package:core_ads/src/core/network/ads_network.dart';
import 'package:core_ads/src/data/repositories/ads_repository_impl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/ad_config_json.dart';

/// Log debug thời gian chờ ad (như log thời gian chờ Splash / Onboarding của
/// base Android): mỗi lần luồng toàn màn / reward chờ tải ad xong thì ghi
/// placement, đã chờ bao lâu, hạn chờ, kết quả và có mạng không.
void main() {
  tearDown(AdsNetwork.instance.debugReset);

  final source = adConfigJson(
    full: {
      'inter_home': {'type': 'inter', 'ad_type': 'inter'},
      'reward_unlock': {'type': 'reward', 'ad_type': 'reward'},
    },
  );

  AdScenarioController controller(_HeldService service, {bool logs = true}) =>
      AdScenarioController(
        initialScript: AdScript.parse(source),
        resolveAdUnitIds: (name, type) => [name],
        buildAdsConfig: (ids) => AdsConfig(
          environment: AdsEnvironment.test,
          adUnitIds: ids,
          enableDebugLogs: logs,
        ),
        initializeAds: (config) => CoreAds.initialize(
          config,
          repository: AdsRepositoryImpl(
            config: config,
            service: service,
            consentManager: ConsentManager(),
          ),
        ),
      );

  /// Chạy [body] và gom các dòng log thời gian chờ nó in ra.
  Future<List<String>> waitLogs(Future<void> Function() body) async {
    final lines = <String>[];
    await runZoned(
      body,
      zoneSpecification: ZoneSpecification(
        print: (self, parent, zone, line) {
          if (line.contains(': waited ')) lines.add(line);
        },
      ),
    );
    return lines;
  }

  Future<void> pumpButton(
    WidgetTester tester,
    String label,
    Future<void> Function(BuildContext context) onPressed,
  ) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () => onPressed(context),
            child: Text(label),
          ),
        ),
      ),
    ),
  );

  Future<void> pumpInterButton(WidgetTester tester, AdScenarioController ads) =>
      pumpButton(
        tester,
        'Show',
        (context) => ads.showFullscreenAds(
          context,
          'inter_home',
          readyTimeout: const Duration(milliseconds: 100),
        ),
      );

  Future<void> cleanUp(WidgetTester tester, AdScenarioController ads) async {
    await tester.pumpWidget(const SizedBox.shrink());
    ads.dispose();
    await CoreAds.dispose();
  }

  final waitedLine = RegExp(
    r'^\[App Ads\] inter_home\.inter: waited \d+ ms \(limit 100 ms\) → ',
  );

  testWidgets('the wait runs out: timeout', (tester) async {
    final service = _HeldService();
    final ads = controller(service);
    expect((await ads.initialize()).isSuccess, isTrue);
    await pumpInterButton(tester, ads);

    final logs = await waitLogs(() async {
      await tester.tap(find.text('Show'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
    });
    expect(logs, hasLength(1));
    expect(logs.single, matches(waitedLine));
    expect(logs.single, endsWith('→ timeout · online=true'));

    // Lượt tải về sau khi luồng đã thôi chờ: không ghi thêm.
    final late = await waitLogs(() async {
      service.finishAll(const AdResult.success(null));
      await tester.pump();
    });
    expect(late, isEmpty);
    await cleanUp(tester, ads);
  });

  testWidgets('the ad loads in time: ready', (tester) async {
    final service = _HeldService();
    final ads = controller(service);
    expect((await ads.initialize()).isSuccess, isTrue);
    await pumpInterButton(tester, ads);

    final logs = await waitLogs(() async {
      await tester.tap(find.text('Show'));
      await tester.pump(const Duration(milliseconds: 50));
      service.finishAll(const AdResult.success(null));
      await tester.pumpAndSettle();
    });
    expect(logs.single, matches(waitedLine));
    expect(logs.single, endsWith('→ ready · online=true'));
    await cleanUp(tester, ads);
  });

  testWidgets('the load fails: the failure code', (tester) async {
    final service = _HeldService();
    final ads = controller(service);
    expect((await ads.initialize()).isSuccess, isTrue);
    await pumpInterButton(tester, ads);

    final logs = await waitLogs(() async {
      await tester.tap(find.text('Show'));
      await tester.pump(const Duration(milliseconds: 20));
      service.finishAll(const AdResult.failure(AdFailure.noFill()));
      await tester.pumpAndSettle();
    });
    expect(logs.single, matches(waitedLine));
    expect(logs.single, endsWith('→ no_fill · online=true'));
    await tester.pump(const Duration(seconds: 1));
    await cleanUp(tester, ads);
  });

  testWidgets('no internet: no wait, logged as offline', (tester) async {
    final service = _HeldService();
    final ads = controller(service);
    expect((await ads.initialize()).isSuccess, isTrue);
    await pumpInterButton(tester, ads);
    AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);

    final logs = await waitLogs(() async {
      await tester.tap(find.text('Show'));
      await tester.pumpAndSettle();
    });
    expect(logs, [
      '[App Ads] inter_home.inter: waited 0 ms (limit 100 ms) → offline · '
          'online=false',
    ]);
    await cleanUp(tester, ads);
  });

  testWidgets('the network drops while waiting: offline', (tester) async {
    final service = _HeldService();
    final ads = controller(service);
    expect((await ads.initialize()).isSuccess, isTrue);
    await pumpInterButton(tester, ads);

    final logs = await waitLogs(() async {
      await tester.tap(find.text('Show'));
      await tester.pump(const Duration(milliseconds: 30));
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);
      await tester.pumpAndSettle();
    });
    expect(logs.single, matches(waitedLine));
    expect(logs.single, endsWith('→ offline · online=false'));
    await cleanUp(tester, ads);
  });

  testWidgets('off unless enableDebugLogs', (tester) async {
    final service = _HeldService();
    final ads = controller(service, logs: false);
    expect((await ads.initialize()).isSuccess, isTrue);
    await pumpInterButton(tester, ads);

    final logs = await waitLogs(() async {
      await tester.tap(find.text('Show'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
    });
    expect(logs, isEmpty);
    await cleanUp(tester, ads);
  });

  testWidgets('reward: the user closes the wait, logged as stopped', (
    tester,
  ) async {
    final service = _HeldService();
    final ads = controller(service);
    expect((await ads.initialize()).isSuccess, isTrue);
    await pumpButton(
      tester,
      'Watch ad',
      (context) =>
          ads.showRewardAds(context, 'reward_unlock', onRewardEarned: () {}),
    );

    final logs = await waitLogs(() async {
      await tester.tap(find.text('Watch ad'));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      // Ad về sau khi user đã đóng: không ghi thêm.
      service.finishAll(const AdResult.success(null));
      await tester.pump();
    });
    expect(logs, hasLength(1));
    expect(
      logs.single,
      matches(
        RegExp(
          r'^\[App Ads\] reward_unlock\.reward: waited \d+ ms '
          r'\(limit 15000 ms\) → stopped · online=true$',
        ),
      ),
    );
    await cleanUp(tester, ads);
  });
}

/// Service giữ mọi lượt tải tới khi test gọi [finishAll].
class _HeldService implements AdsService {
  final List<Completer<AdResult<void>>> _loads = [];

  void finishAll(AdResult<void> result) {
    for (final load in _loads) {
      if (!load.isCompleted) load.complete(result);
    }
  }

  @override
  Future<AdResult<void>> initialize(AdsConfig config) async =>
      const AdResult.success(null);

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) {
    final load = Completer<AdResult<void>>();
    _loads.add(load);
    return load.future;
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
  Widget nativeAd(AdPlacement placement) => const SizedBox.shrink();

  @override
  Future<void> clear(AdPlacement placement) async {}

  @override
  Future<void> clearType(AdType type) async {}

  @override
  Future<void> dispose() async {}
}
