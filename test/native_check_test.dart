import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/core/load/load_backoff.dart';
import 'package:core_ads/src/core/network/ads_network.dart';
import 'package:core_ads/src/services/memory_ads_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/ad_config_json.dart';

/// Service trong bộ nhớ, ghi lại các request đã gửi. Mỗi lần khởi tạo
/// CoreAds dùng một service mới (như GoogleAdsService thật), chung danh sách
/// request.
class _CountingService extends MemoryAdsService {
  _CountingService(this.loads, {super.nativeAdHeadline});

  final List<String> loads;

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) {
    loads.add(placement.key);
    return super.load(placement, bannerConfig: bannerConfig);
  }
}

const _checkKey = AdScenarioCoordinator.nativeCheckPlacementKey;

String _source({
  int adsProfile = 3,
  Map<String, Object?>? fullCheck = const {},
  Map<String, Object?>? basicCheck,
}) => adConfigJson(
  adsProfile: adsProfile,
  full: {
    if (fullCheck != null)
      'native_check': {
        'type': 'native',
        'ad_type': 'native',
        'template': 'Tiny1',
        ...fullCheck,
      },
    'native_home': {'type': 'native', 'ad_type': 'native', 'template': 'Big1'},
  },
  basic: {
    if (basicCheck != null)
      'native_check': {
        'type': 'native',
        'ad_type': 'native',
        'template': 'Tiny1',
        ...basicCheck,
      },
    'native_home': {
      'type': 'native',
      'ad_type': 'native',
      'template': 'Small1',
    },
  },
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() async {
    AdsNetwork.instance.debugReset();
    AdsLoadBackoff.instance.reset();
    await CoreAds.dispose();
  });

  final configs = <AdsConfig>[];
  setUp(configs.clear);

  final loads = <String>[];
  setUp(loads.clear);

  AdScenarioController controller(
    String? source, {
    String? headline,
    String? reuseKey,
    bool premium = false,
  }) => AdScenarioController(
    initialScript: source == null ? null : AdScript.parse(source),
    resolveAdUnitIds: (name, type) => [name],
    buildAdsConfig: (ids) =>
        AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
    initializeAds: (config) {
      configs.add(config);
      return CoreAds.initialize(
        config,
        service: _CountingService(loads, nativeAdHeadline: headline),
      );
    },
    nativeCheckReuseKey: reuseKey,
    isPremium: premium,
    audience: AdAudience(readInstallReferrer: () async => null),
  );

  group('native_check ids', () {
    AdScenarioCoordinator coordinator(String source) => AdScenarioCoordinator(
      script: AdScript.parse(source),
      resolveAdUnitIds: (name, type) => [name],
    );

    test('full first, its own template, a key of its own', () {
      final step = coordinator(
        _source(
          fullCheck: {
            'ad_ids': {
              'native': ['full-check'],
            },
          },
          basicCheck: {
            'ad_ids': {
              'native': ['basic-check'],
            },
          },
        ),
      ).nativeCheckStep!;
      expect(step.placement.key, _checkKey);
      expect(step.placement.type, AdType.native);
      expect(step.placement.nativeFactoryId, 'Tiny1');
      expect(step.ids, ['full-check']);
    });

    test('basic when full has none, is off or has no native id', () {
      for (final fullCheck in <Map<String, Object?>?>[
        null,
        {'enable': false},
        {
          'ad_ids': {'native': <String>[]},
        },
      ]) {
        final source = _source(
          fullCheck: fullCheck,
          basicCheck: {
            'ad_ids': {
              'native': ['basic-check'],
            },
          },
        );
        late AdScenarioCoordinator built;
        built = coordinator(source);
        expect(built.nativeCheckStep?.ids, [
          'basic-check',
        ], reason: '$fullCheck');
        expect(
          built.buildAdUnitIds().idsFor(built.nativeCheckStep!.placement),
          ['basic-check'],
        );
      }
    });

    test('only for ads_profile 3 and a scenario that is not off', () {
      expect(coordinator(_source(adsProfile: 1)).nativeCheckStep, isNull);
      expect(coordinator(_source(adsProfile: 2)).nativeCheckStep, isNull);
      expect(
        AdScenarioCoordinator(
          script: AdScript.parse(_source(), scenario: AdScriptScenario.off),
          resolveAdUnitIds: (name, type) => [name],
        ).nativeCheckStep,
        isNull,
      );
      expect(coordinator(_source(fullCheck: null)).nativeCheckStep, isNull);
    });
  });

  group('native_check run', () {
    test(
      'a Test Ad headline marks a test device and switches to basic',
      () async {
        final ads = controller(_source(), headline: 'Test Ad : Google');
        expect((await ads.initialize()).isSuccess, isTrue);
        await pumpEventQueue();

        expect(loads.where((key) => key == _checkKey), hasLength(1));
        expect(ads.audience.isTestAdDevice, isTrue);
        expect(ads.script.scenario, AdScriptScenario.basic);
        // Đổi bộ (khởi tạo lại) không chạy check lần nữa.
        expect(configs, hasLength(2));
        expect(configs.last.nativeCheck?.placement.key, _checkKey);
        ads.dispose();
      },
    );

    test('a real headline keeps full and the reuse placement takes the ad '
        'without a new request', () async {
      final ads = controller(
        _source(),
        headline: 'Buy shoes',
        reuseKey: 'native_home',
      );
      expect((await ads.initialize()).isSuccess, isTrue);
      await pumpEventQueue();
      expect(ads.audience.isTestAdDevice, isFalse);
      expect(ads.script.scenario, AdScriptScenario.full);

      final home = ads.resolve('native_home').steps.single.placement;
      expect(home.nativeFactoryId, 'Big1');
      expect((await CoreAds.load(home)).isSuccess, isTrue);
      expect(loads, [_checkKey]);
      expect(CoreAds.getStatus(home), AdLoadStatus.ready);
      expect(
        CoreAds.getStatus(configs.last.nativeCheck!.placement),
        isNot(AdLoadStatus.ready),
      );

      // Ad check đã được lấy: lần tải sau của placement khác tự gửi request.
      await CoreAds.clear(home);
      expect((await CoreAds.load(home)).isSuccess, isTrue);
      expect(loads, [_checkKey, 'native_home.native']);
      ads.dispose();
    });

    test('without a reuse key the check ad is not given away', () async {
      final ads = controller(_source(), headline: 'Buy shoes');
      expect((await ads.initialize()).isSuccess, isTrue);
      await pumpEventQueue();
      final home = ads.resolve('native_home').steps.single.placement;
      expect((await CoreAds.load(home)).isSuccess, isTrue);
      expect(loads, [_checkKey, 'native_home.native']);
      ads.dispose();
    });

    test('a stored test device result picks basic before the first init, '
        'and the check still runs once this launch', () async {
      SharedPreferences.setMockInitialValues({
        AdAudience.testAdDeviceKey: true,
      });
      final ads = controller(_source(), headline: 'Test Ad : Google');
      expect((await ads.initialize()).isSuccess, isTrue);
      expect(ads.script.scenario, AdScriptScenario.basic);
      expect(configs, hasLength(1));
      await pumpEventQueue();
      expect(loads.where((key) => key == _checkKey), hasLength(1));
      // Cùng kết quả: không khởi tạo lại.
      expect(configs, hasLength(1));
      ads.dispose();
    });

    test('iOS: a "Test mode" headline marks a test device', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final ads = controller(_source(), headline: 'Test mode: Flood–It!');
      expect((await ads.initialize()).isSuccess, isTrue);
      await pumpEventQueue();
      expect(ads.audience.isTestAdDevice, isTrue);
      expect(ads.script.scenario, AdScriptScenario.basic);
      ads.dispose();
    });

    test('no check for other profiles or Premium users', () async {
      for (final (source, premium) in [
        (_source(adsProfile: 1), false),
        (_source(adsProfile: 2), false),
        (_source(), true),
      ]) {
        final ads = controller(source, headline: 'Test Ad', premium: premium);
        await pumpEventQueue();
        expect((await ads.initialize()).isSuccess, isTrue);
        await pumpEventQueue();
        expect(loads, isNot(contains(_checkKey)));
        expect(ads.audience.isTestAdDevice, isNull);
        expect(configs.last.nativeCheck, isNull);
        ads.dispose();
        await CoreAds.dispose();
      }
    });

    test('offline: no request, the old result is kept and the check does '
        'not run again in this launch', () async {
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);
      final ads = controller(_source(), headline: 'Test Ad');
      expect((await ads.initialize()).isSuccess, isTrue);
      await pumpEventQueue();
      expect(loads, isEmpty);
      expect(ads.audience.isTestAdDevice, isNull);

      AdsNetwork.instance.debugOverride(AdsNetworkStatus.online);
      expect((await ads.applyRemoteJson(_source())).isSuccess, isTrue);
      await pumpEventQueue();
      expect(loads, isEmpty);
      ads.dispose();
    });

    test(
      'a check that starts after the config arrives still runs once',
      () async {
        final ads = controller(null, headline: 'Buy shoes');
        expect((await ads.initialize()).isSuccess, isTrue);
        expect(loads, isEmpty);
        expect((await ads.applyRemoteJson(_source())).isSuccess, isTrue);
        await pumpEventQueue();
        expect((await ads.applyRemoteJson(_source())).isSuccess, isTrue);
        await pumpEventQueue();
        expect(loads, [_checkKey]);
        expect(ads.audience.isTestAdDevice, isFalse);
        ads.dispose();
      },
    );
  });
}
