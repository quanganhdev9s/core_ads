import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/ads/banner/banner_refresh_notifier.dart';
import 'package:core_ads/src/core/load/load_backoff.dart';
import 'package:core_ads/src/core/network/ads_network.dart';
import 'package:core_ads/src/data/repositories/ads_repository_impl.dart';
import 'package:core_ads/src/services/memory_ads_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:google_mobile_ads/src/ad_instance_manager.dart' as plugin;

// SDK tự refresh banner (bật trên AdMob console) gọi lại listener của cùng
// BannerAd: onAdLoaded khi refresh thành công, onAdFailedToLoad khi refresh
// lỗi. Refresh lỗi thì SDK vẫn giữ banner cũ và thử lại ở chu kỳ sau.

const _placement = AdPlacement(key: 'banner_test', type: AdType.banner);
const _ids = ['high', 'fallback'];

LoadAdError _noFill() => LoadAdError(
  3,
  'test',
  'no fill',
  ResponseInfo(
    responseId: '',
    mediationAdapterClassName: '',
    adapterResponses: [],
    loadedAdapterResponseInfo: null,
    responseExtras: {},
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('GoogleAdsService: SDK tự refresh banner', _serviceTests);
  group('AdsBanner: callback refresh', _widgetTests);
}

void _serviceTests() {
  late GoogleAdsService service;
  late AdsRepositoryImpl repository;
  late List<MethodCall> calls;
  late List<AdsEvent> loadedEvents;
  late List<AdsFailureEvent> failedEvents;
  late List<(AdPlacement, AdFailure?)> notified;

  void onRefresh(AdPlacement placement, AdFailure? failure) =>
      notified.add((placement, failure));

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AdsNetwork.instance.debugReset();
    AdsLoadBackoff.instance.reset();
    plugin.instanceManager = plugin.AdInstanceManager(
      'plugins.flutter.io/google_mobile_ads',
    );
    calls = [];
    loadedEvents = [];
    failedEvents = [];
    notified = [];
    BannerRefreshNotifier.instance.addListener(onRefresh);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(plugin.instanceManager.channel, (call) async {
          calls.add(call);
          if (call.method == 'MobileAds#initialize') {
            return InitializationStatus(<String, AdapterStatus>{});
          }
          return null;
        });
    final config = AdsConfig(
      environment: AdsEnvironment.test,
      adUnitIds: AdUnitIds.typed({_placement: const AdUnitId.waterfall(_ids)}),
      callbacks: AdsCallbacks(
        onLoaded: loadedEvents.add,
        onFailed: failedEvents.add,
      ),
    );
    service = GoogleAdsService();
    repository = AdsRepositoryImpl(config: config, service: service);
    expect((await repository.initialize()).isSuccess, isTrue);
  });

  tearDown(() async {
    BannerRefreshNotifier.instance.removeListener(onRefresh);
    await repository.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(plugin.instanceManager.channel, null);
    AdsLoadBackoff.instance.reset();
    AdsNetwork.instance.debugReset();
    debugDefaultTargetPlatformOverride = null;
  });

  /// Tải banner, ID đầu ra ad; trả về BannerAd đang hiện.
  Future<BannerAd> loadBanner() async {
    final loading = repository.load(_placement);
    await Future<void>.delayed(Duration.zero);
    final ad = plugin.instanceManager.adFor(0)! as BannerAd;
    ad.listener.onAdLoaded!(ad);
    expect((await loading).isSuccess, isTrue);
    return ad;
  }

  BannerAd? shownAd() {
    final widget = service.banner(_placement);
    if (widget is! SizedBox) return null;
    final child = widget.child;
    return child is AdWidget ? child.ad as BannerAd : null;
  }

  int disposeCalls() => calls.where((c) => c.method == 'disposeAd').length;

  test('refresh lỗi giữ banner đang hiện, báo lỗi, status vẫn ready', () async {
    final ad = await loadBanner();
    loadedEvents.clear();

    ad.listener.onAdFailedToLoad!(ad, _noFill());

    expect(shownAd(), same(ad));
    expect(plugin.instanceManager.adFor(0), same(ad));
    expect(disposeCalls(), 0);
    expect(repository.getStatus(_placement), AdLoadStatus.ready);
    expect(repository.bannerRefreshFailure(_placement)?.code, 'no_fill');
    expect(failedEvents, hasLength(1));
    expect(failedEvents.single.isRefresh, isTrue);
    expect(failedEvents.single.placement, _placement);
    expect(notified.single.$1, _placement);
    expect(notified.single.$2?.code, 'no_fill');
    // Lượt refresh do SDK gửi, không phải request của app: không nghỉ.
    expect(
      AdsLoadBackoff.instance.remaining(AdType.banner, _ids),
      Duration.zero,
    );
    // Tải lại cùng cấu hình vẫn dùng banner đang hiện, không gửi request mới.
    expect((await repository.load(_placement)).isSuccess, isTrue);
    expect(calls.where((c) => c.method == 'loadBannerAd'), hasLength(1));
    expect(shownAd(), same(ad));
  });

  test('refresh thành công sau lượt lỗi xoá lỗi và báo thành công', () async {
    final ad = await loadBanner();
    ad.listener.onAdFailedToLoad!(ad, _noFill());
    loadedEvents.clear();
    notified.clear();

    ad.listener.onAdLoaded!(ad);

    expect(shownAd(), same(ad));
    expect(repository.getStatus(_placement), AdLoadStatus.ready);
    expect(repository.bannerRefreshFailure(_placement), isNull);
    expect(loadedEvents.single.isRefresh, isTrue);
    expect(notified.single.$1, _placement);
    expect(notified.single.$2, isNull);
  });

  test('lượt tải đầu: onLoaded không đánh dấu refresh', () async {
    await loadBanner();

    expect(loadedEvents.single.isRefresh, isFalse);
    expect(notified, isEmpty);
    expect(repository.bannerRefreshFailure(_placement), isNull);
  });

  test('lượt tải đầu lỗi vẫn huỷ ad và chạy ID kế tiếp', () async {
    final loading = repository.load(_placement);
    await Future<void>.delayed(Duration.zero);
    final first = plugin.instanceManager.adFor(0)! as BannerAd;
    first.listener.onAdFailedToLoad!(first, _noFill());
    await Future<void>.delayed(Duration.zero);

    expect(plugin.instanceManager.adFor(0), isNull);
    expect(notified, isEmpty);
    final second = plugin.instanceManager.adFor(1)! as BannerAd;
    second.listener.onAdFailedToLoad!(second, _noFill());

    final result = await loading;
    expect(result.isFailure, isTrue);
    expect(repository.getStatus(_placement), AdLoadStatus.failed);
    expect(repository.bannerRefreshFailure(_placement), isNull);
    expect(failedEvents.single.isRefresh, isFalse);
    expect(notified, isEmpty);
  });

  test('tải mới hoặc xoá placement bỏ lỗi refresh cũ', () async {
    final ad = await loadBanner();
    ad.listener.onAdFailedToLoad!(ad, _noFill());
    expect(repository.bannerRefreshFailure(_placement), isNotNull);

    await repository.clear(_placement);

    expect(repository.bannerRefreshFailure(_placement), isNull);
    expect(plugin.instanceManager.adFor(0), isNull);
  });
}

void _widgetTests() {
  late _RefreshingService service;
  late List<String> calls;

  setUp(() async {
    await CoreAds.dispose();
    AdsNetwork.instance.debugReset();
    AdsLoadBackoff.instance.reset();
    calls = [];
    service = _RefreshingService();
    await CoreAds.initialize(
      AdsConfig(
        environment: AdsEnvironment.test,
        adUnitIds: AdUnitIds.typed({
          _placement: const AdUnitId.waterfall(_ids),
        }),
      ),
      service: service,
    );
  });

  tearDown(() async {
    await CoreAds.dispose();
    AdsLoadBackoff.instance.reset();
    AdsNetwork.instance.debugReset();
  });

  Widget banner() => MaterialApp(
    home: Scaffold(
      body: AdsBanner(
        placement: _placement,
        onLoaded: () => calls.add('loaded'),
        onFailed: (failure) => calls.add('failed ${failure.code}'),
        onRefreshed: () => calls.add('refreshed'),
        onRefreshFailed: (failure) =>
            calls.add('refresh_failed ${failure.code}'),
      ),
    ),
  );

  testWidgets('refresh lỗi rồi thành công: ô giữ banner, báo đúng callback', (
    tester,
  ) async {
    await tester.pumpWidget(banner());
    await tester.pump();
    expect(calls, ['loaded']);
    expect(find.byKey(_RefreshingService.adKey), findsOneWidget);

    service.refresh(_placement, const AdFailure(code: 'no_fill', message: ''));
    await tester.pump();

    expect(calls, ['loaded', 'refresh_failed no_fill']);
    expect(find.byKey(_RefreshingService.adKey), findsOneWidget);
    expect(CoreAds.getStatus(_placement), AdLoadStatus.ready);
    expect(CoreAds.bannerRefreshFailure(_placement)?.code, 'no_fill');

    service.refresh(_placement, null);
    await tester.pump();

    expect(calls, ['loaded', 'refresh_failed no_fill', 'refreshed']);
    expect(find.byKey(_RefreshingService.adKey), findsOneWidget);
    expect(CoreAds.bannerRefreshFailure(_placement), isNull);
  });

  testWidgets('refresh của placement khác không gọi callback của ô', (
    tester,
  ) async {
    await tester.pumpWidget(banner());
    await tester.pump();

    service.refresh(
      const AdPlacement(key: 'banner_other', type: AdType.banner),
      const AdFailure(code: 'no_fill', message: ''),
    );
    await tester.pump();

    expect(calls, ['loaded']);
  });
}

/// Service bộ nhớ có hiện banner (để thấy ô còn giữ ad) và giả lượt SDK tự
/// refresh qua callback như GoogleAdsService.
class _RefreshingService extends MemoryAdsService {
  static const adKey = ValueKey('banner_ad');

  AdsConfig? _config;

  @override
  Future<AdResult<void>> initialize(AdsConfig config) {
    _config = config;
    return super.initialize(config);
  }

  @override
  Widget banner(AdPlacement placement) =>
      const SizedBox(key: adKey, width: 320, height: 50);

  /// SDK tự refresh banner của [placement]: [failure] null là thành công.
  void refresh(AdPlacement placement, AdFailure? failure) {
    final callbacks = _config!.callbacks;
    if (failure == null) {
      callbacks.onLoaded?.call(
        AdsEvent(
          placement: placement,
          network: AdNetwork.google,
          isRefresh: true,
        ),
      );
    } else {
      callbacks.onFailed?.call(
        AdsFailureEvent(
          placement: placement,
          network: AdNetwork.google,
          failure: failure,
          isRefresh: true,
        ),
      );
    }
  }
}
