import 'dart:async';
import 'dart:math' as math;

import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/ads/native/collapse_open_ad.dart';
import 'package:core_ads/src/core/events/ad_click_signal.dart';
import 'package:core_ads/src/core/load/load_backoff.dart';
import 'package:core_ads/src/core/network/ads_network.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/ad_config_json.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await CoreAds.dispose();
    CollapseOpenAdCounter.resetForTest();
  });

  tearDown(() async {
    await CoreAds.dispose();
    CollapseOpenAdCounter.resetForTest();
  });

  testWidgets('AdsBanner clears old placement when placement changes', (
    tester,
  ) async {
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: AdsBanner(
          key: ValueKey('ad'),
          placement: _bannerA,
          clearOnDispose: true,
        ),
      ),
    );
    await tester.pump();

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: AdsBanner(
          key: ValueKey('ad'),
          placement: _bannerB,
          clearOnDispose: true,
        ),
      ),
    );
    await tester.pump();

    expect(repository.clearedPlacements, [_bannerA]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(repository.clearedPlacements, [_bannerA, _bannerB]);
  });

  testWidgets('AdsBanner refresh_ms reloads after the configured interval', (
    tester,
  ) async {
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AdsBanner(
            placement: _bannerA,
            refreshRate: Duration(seconds: 2),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(repository.clearedPlacements, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(repository.clearedPlacements, [_bannerA]);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
    expect(repository.clearedPlacements, [_bannerA]);
  });

  testWidgets('AdsNative clears old placement when placement changes', (
    tester,
  ) async {
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: AdsNative(
          key: ValueKey('ad'),
          placement: _nativeA,
          clearOnDispose: true,
        ),
      ),
    );
    await tester.pump();

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: AdsNative(
          key: ValueKey('ad'),
          placement: _nativeB,
          clearOnDispose: true,
        ),
      ),
    );
    await tester.pump();

    expect(repository.clearedPlacements, [_nativeA]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(repository.clearedPlacements, [_nativeA, _nativeB]);
  });

  testWidgets('inline native refresh counts from each render', (tester) async {
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AdsNative(
            placement: _nativeA,
            refreshRate: Duration(seconds: 2),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(repository.clearedPlacements, isEmpty);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(repository.clearedPlacements, [_nativeA]);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(repository.clearedPlacements, [_nativeA, _nativeA]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    expect(repository.clearedPlacements, [_nativeA, _nativeA]);
  });

  testWidgets('native load does not start refresh while offstage', (
    tester,
  ) async {
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);
    var loaded = 0;
    var visible = 0;

    Widget page(bool offstage) => MaterialApp(
      home: Scaffold(
        body: Offstage(
          offstage: offstage,
          child: AdsNative(
            placement: _nativeA,
            refreshRate: const Duration(seconds: 2),
            onLoaded: () => loaded++,
            onVisible: () => visible++,
          ),
        ),
      ),
    );

    await tester.pumpWidget(page(true));
    await tester.pump();
    expect(loaded, 1);
    expect(visible, 0);
    await tester.pump(const Duration(seconds: 3));
    expect(repository.clearedPlacements, isEmpty);

    await tester.pumpWidget(page(false));
    await tester.pump();
    expect(visible, 1);
    await tester.pump(const Duration(seconds: 2));
    expect(repository.clearedPlacements, [_nativeA]);
  });

  testWidgets('native refresh starts when scrolled into view', (tester) async {
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);
    var visible = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 700),
                AdsNative(
                  placement: _nativeA,
                  refreshRate: const Duration(seconds: 2),
                  onVisible: () => visible++,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(visible, 0);
    await tester.pump(const Duration(seconds: 3));
    expect(repository.clearedPlacements, isEmpty);

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(visible, 1);
    await tester.pump(const Duration(seconds: 2));
    expect(repository.clearedPlacements, [_nativeA]);
  });

  testWidgets(
    'clearOnDispose false keeps old placement when placement changes',
    (tester) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);

      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: AdsBanner(
            key: ValueKey('ad'),
            placement: _bannerA,
            clearOnDispose: false,
          ),
        ),
      );
      await tester.pump();

      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: AdsBanner(
            key: ValueKey('ad'),
            placement: _bannerB,
            clearOnDispose: false,
          ),
        ),
      );
      await tester.pump();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      expect(repository.clearedPlacements, isEmpty);
    },
  );

  group('banner collapsible rời màn', () {
    // Trên Android SDK chỉ đóng phần bung ra khi banner bị huỷ, nên banner
    // collapsible luôn bị xoá khỏi cache khi widget cuối cùng rời đi.
    final collapsible = const BannerAdConfig.banner().withCollapsible(true);

    Route<void> bannerScreen() => MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: AdsBanner(placement: _bannerA, config: collapsible),
        ),
      ),
    );

    testWidgets('pop màn thì xoá banner dù không bật clearOnDispose', (
      tester,
    ) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: const Text('Home')),
      );
      navigator.currentState!.push(bannerScreen());
      await tester.pumpAndSettle();
      expect(repository.bannerLoadCount, 1);
      expect(repository.clearedPlacements, isEmpty);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(repository.clearedPlacements, [_bannerA]);
    });

    testWidgets('màn dưới còn dùng placement thì chờ màn đó rời đi', (
      tester,
    ) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      final navigator = GlobalKey<NavigatorState>();
      Widget app({required bool homeBanner}) => MaterialApp(
        navigatorKey: navigator,
        home: Scaffold(
          body: homeBanner
              ? AdsBanner(placement: _bannerA, config: collapsible)
              : const Text('Home'),
        ),
      );
      await tester.pumpWidget(app(homeBanner: true));
      navigator.currentState!.push(bannerScreen());
      await tester.pumpAndSettle();

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(repository.clearedPlacements, isEmpty);

      await tester.pumpWidget(app(homeBanner: false));
      await tester.pump();
      expect(repository.clearedPlacements, [_bannerA]);
    });

    testWidgets('banner thường không bật clearOnDispose thì giữ khi pop', (
      tester,
    ) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: const Text('Home')),
      );
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: AdsBanner(placement: _bannerA)),
        ),
      );
      await tester.pumpAndSettle();
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(repository.clearedPlacements, isEmpty);
    });
  });

  group('banner collapsible bị UI khác đè lên', () {
    // Phần bung ra nằm ngoài Flutter nên luôn nổi trên dialog / màn khác: bị
    // che thì bỏ AdWidget và huỷ ad, hết che thì tải banner mới.
    final collapsible = const BannerAdConfig.banner().withCollapsible(true);
    const adKey = Key('ad');

    Future<_FakeAdsRepository> setUpAds() async {
      final repository = _FakeAdsRepository()
        ..bannerAdWidget = const SizedBox(key: adKey, width: 320, height: 50);
      await CoreAds.initialize(_config(), repository: repository);
      return repository;
    }

    Widget bottomBanner({BannerAdConfig? config, Duration? refreshRate}) =>
        Align(
          alignment: Alignment.bottomCenter,
          child: AdsBanner(
            placement: _bannerA,
            config: config ?? collapsible,
            refreshRate: refreshRate,
          ),
        );

    /// Banner nằm trong Navigator lồng (như mỗi tab một Navigator); trả về
    /// context trong Navigator lồng.
    Future<BuildContext> pumpNestedBanner(
      WidgetTester tester, {
      Duration? refreshRate,
    }) async {
      late BuildContext tabContext;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (context) {
                  tabContext = context;
                  return bottomBanner(refreshRate: refreshRate);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tabContext;
    }

    Future<void> openDialog(BuildContext context, {bool root = false}) async {
      unawaited(
        showDialog<void>(
          context: context,
          useRootNavigator: root,
          builder: (_) => const AlertDialog(content: Text('dialog')),
        ),
      );
    }

    testWidgets('dialog cùng Navigator: bỏ AdWidget ngay, huỷ ad, đóng thì '
        'tải banner mới', (tester) async {
      final repository = await setUpAds();
      late BuildContext homeContext;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              homeContext = context;
              return Scaffold(body: bottomBanner());
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(adKey), findsOneWidget);
      expect(repository.bannerLoadCount, 1);

      await openDialog(homeContext);
      await tester.pump();
      // Ngay frame mở dialog (route không còn trên cùng), huỷ sau frame đó.
      expect(find.byKey(adKey), findsNothing);
      expect(repository.clearedPlacements, [_bannerA]);
      await tester.pumpAndSettle();
      // Đang che thì không tải lại (kể cả khi xoá cache báo tải lại).
      expect(repository.bannerLoadCount, 1);
      expect(find.byKey(adKey), findsNothing);

      Navigator.of(homeContext).pop();
      await tester.pumpAndSettle();
      expect(repository.bannerLoadCount, 2);
      expect(find.byKey(adKey), findsOneWidget);
      expect(repository.clearedPlacements, [_bannerA]);
    });

    testWidgets('dialog ở Navigator gốc che banner trong Navigator lồng: hit '
        'test bắt được', (tester) async {
      final repository = await setUpAds();
      final tabContext = await pumpNestedBanner(tester);
      expect(find.byKey(adKey), findsOneWidget);

      await openDialog(tabContext, root: true);
      await tester.pump();
      // Route lồng vẫn trên cùng: chưa biết bị che tới khi hit test xác nhận.
      expect(find.byKey(adKey), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(adKey), findsNothing);
      expect(repository.clearedPlacements, [_bannerA]);
      expect(repository.bannerLoadCount, 1);

      Navigator.of(tabContext, rootNavigator: true).pop();
      await tester.pumpAndSettle();
      expect(repository.bannerLoadCount, 2);
      expect(find.byKey(adKey), findsOneWidget);
    });

    testWidgets('bottom sheet ở Navigator gốc cũng bị bắt', (tester) async {
      final repository = await setUpAds();
      final tabContext = await pumpNestedBanner(tester);

      unawaited(
        showModalBottomSheet<void>(
          context: tabContext,
          useRootNavigator: true,
          builder: (_) => const SizedBox(height: 100, child: Text('sheet')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(adKey), findsNothing);
      expect(repository.clearedPlacements, [_bannerA]);
    });

    testWidgets(
      'banner thường (không collapsible) không bị huỷ khi dialog mở',
      (tester) async {
        final repository = await setUpAds();
        late BuildContext homeContext;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                homeContext = context;
                return Scaffold(
                  body: bottomBanner(config: const BannerAdConfig.banner()),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        await openDialog(homeContext);
        await tester.pumpAndSettle();
        expect(find.byKey(adKey), findsOneWidget);
        expect(repository.clearedPlacements, isEmpty);
      },
    );

    testWidgets('lớp phủ không nhận chạm, hoặc chỉ đè 1 góc, không tính là '
        'che', (tester) async {
      final repository = await setUpAds();
      final overlay = GlobalKey<OverlayState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Overlay(
              key: overlay,
              initialEntries: [OverlayEntry(builder: (_) => bottomBanner())],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final banner = tester.getRect(find.byType(AdsBanner));

      // Toast kiểu IgnorePointer phủ kín dải banner.
      final toast = OverlayEntry(
        builder: (_) => Positioned.fromRect(
          rect: banner,
          child: const IgnorePointer(child: ColoredBox(color: Colors.black)),
        ),
      );
      // Nút nổi nhận chạm nhưng chỉ đè góc phải (1 trong 3 điểm thử).
      final corner = OverlayEntry(
        builder: (_) => Positioned(
          left: banner.right - banner.width * 0.2,
          top: banner.top,
          width: banner.width * 0.2,
          height: banner.height,
          child: GestureDetector(onTap: () {}),
        ),
      );
      overlay.currentState!.insertAll([toast, corner]);
      await tester.pumpAndSettle();
      expect(find.byKey(adKey), findsOneWidget);
      expect(repository.clearedPlacements, isEmpty);

      // Lớp phủ nhận chạm che kín thì tính.
      final cover = OverlayEntry(
        builder: (_) => Positioned.fromRect(
          rect: banner,
          child: GestureDetector(onTap: () {}),
        ),
      );
      overlay.currentState!.insert(cover);
      await tester.pumpAndSettle();
      expect(find.byKey(adKey), findsNothing);
      expect(repository.clearedPlacements, [_bannerA]);

      for (final entry in [toast, corner, cover]) {
        entry.remove();
      }
    });

    testWidgets('banner nằm trên vùng nhận chạm (Stack trên list) vẫn gắn ad, '
        'chạm vẫn đi xuống dưới', (tester) async {
      final repository = await setUpAds();
      var backgroundTaps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => backgroundTaps++,
                  ),
                ),
                bottomBanner(),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(adKey), findsOneWidget);
      expect(repository.clearedPlacements, isEmpty);

      // Ad giả không nhận chạm: chạm đi xuống lớp dưới như khi không có lớp
      // đo của banner.
      await tester.tapAt(tester.getCenter(find.byType(AdsBanner)));
      expect(backgroundTaps, 1);
    });

    testWidgets('ad tải xong lúc đang bị che: chờ, hết che mới gắn, không tải '
        'lại', (tester) async {
      final repository = await setUpAds();
      final load = Completer<AdResult<void>>();
      repository.nextBannerLoad = load.future;
      late BuildContext homeContext;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              homeContext = context;
              return Scaffold(body: bottomBanner());
            },
          ),
        ),
      );
      await tester.pump();
      await openDialog(homeContext);
      // Ô đang tải có shimmer chạy mãi: không pumpAndSettle được.
      await tester.pump(const Duration(milliseconds: 500));

      load.complete(const AdResult.success(null));
      await tester.pumpAndSettle();
      expect(find.byKey(adKey), findsNothing);
      expect(repository.clearedPlacements, isEmpty);

      Navigator.of(homeContext).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(adKey), findsOneWidget);
      expect(repository.bannerLoadCount, 1);
      expect(repository.clearedPlacements, isEmpty);
    });

    testWidgets('dialog ở Navigator gốc mở đúng lúc ad tải xong: không gắn '
        'ad nên không phải huỷ', (tester) async {
      final repository = await setUpAds();
      final load = Completer<AdResult<void>>();
      repository.nextBannerLoad = load.future;
      late BuildContext tabContext;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (context) {
                  tabContext = context;
                  return bottomBanner();
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      // Cùng 1 frame: hit test chưa kịp xác nhận bị che.
      await openDialog(tabContext, root: true);
      load.complete(const AdResult.success(null));
      await tester.pump();
      expect(find.byKey(adKey), findsNothing);
      await tester.pumpAndSettle();
      expect(find.byKey(adKey), findsNothing);
      expect(repository.clearedPlacements, isEmpty);

      Navigator.of(tabContext, rootNavigator: true).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(adKey), findsOneWidget);
      expect(repository.bannerLoadCount, 1);
      expect(repository.clearedPlacements, isEmpty);
    });

    testWidgets('màn mới dùng chung placement: ad chuyển sang màn mới, không '
        'huỷ', (tester) async {
      final repository = await setUpAds();
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: Scaffold(body: bottomBanner()),
        ),
      );
      await tester.pumpAndSettle();

      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => Scaffold(body: bottomBanner())),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(adKey), findsOneWidget);
      expect(repository.clearedPlacements, isEmpty);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byKey(adKey), findsOneWidget);
      expect(repository.clearedPlacements, isEmpty);
    });

    testWidgets('pop màn có banner: huỷ ngay khi bắt đầu pop', (tester) async {
      final repository = await setUpAds();
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: const Text('Home')),
      );
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => Scaffold(body: bottomBanner())),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(adKey), findsOneWidget);

      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump();
      // Màn còn đang trượt ra nhưng ad đã bị bỏ và huỷ.
      expect(find.byType(AdsBanner), findsOneWidget);
      expect(find.byKey(adKey), findsNothing);
      expect(repository.clearedPlacements, contains(_bannerA));
      await tester.pumpAndSettle();
    });

    testWidgets('tới hạn refresh lúc bị che: hết che tải lại 1 lần', (
      tester,
    ) async {
      final repository = await setUpAds();
      final tabContext = await pumpNestedBanner(
        tester,
        refreshRate: const Duration(seconds: 2),
      );
      await openDialog(tabContext, root: true);
      await tester.pumpAndSettle();
      expect(repository.clearedPlacements, [_bannerA]);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(repository.bannerLoadCount, 1);

      Navigator.of(tabContext, rootNavigator: true).pop();
      await tester.pumpAndSettle();
      expect(repository.bannerLoadCount, 2);
      expect(find.byKey(adKey), findsOneWidget);
    });
  });

  group('open_ad_* của native thu gọn được', () {
    const policy = CollapseOpenAdPolicy(
      clickFrom: 2,
      percent: 50,
      percentStep: 5,
      counterKey: 'banner_home',
    );
    late _FakeAdsRepository repository;
    var collapsed = 0;

    Widget collapsible({
      bool? expanded,
      AdPlacement placement = _nativeA,
      CollapseOpenAdPolicy openAd = policy,
    }) => MaterialApp(
      home: Scaffold(
        body: AdsCollapsibleNative(
          nativePlacement: placement,
          bannerPlacement: _bannerA,
          nativeHeight: 120,
          expanded: expanded,
          openAd: openAd,
          closeButton: const SizedBox.square(
            dimension: 24,
            child: Text('collapse'),
          ),
          onCollapsed: () => collapsed++,
        ),
      ),
    );

    Future<void> start(
      WidgetTester tester, {
      AdPlacement placement = _nativeA,
      CollapseOpenAdPolicy openAd = policy,
    }) async {
      await tester.pumpWidget(
        collapsible(placement: placement, openAd: openAd),
      );
      await tester.pump();
    }

    /// Mở rộng lại sau khi đã thu gọn (prop `expanded` phải đổi giá trị).
    Future<void> expandAgain(
      WidgetTester tester, {
      CollapseOpenAdPolicy openAd = policy,
    }) async {
      await tester.pumpWidget(collapsible(expanded: false, openAd: openAd));
      await tester.pumpWidget(collapsible(expanded: true, openAd: openAd));
      await tester.pump();
    }

    /// Bấm nút collapse; nút đang bỏ qua pointer thì lượt bấm xuống native.
    Future<void> tapCollapse(WidgetTester tester) async {
      await tester.tapAt(tester.getCenter(find.text('collapse')));
      await tester.pump();
    }

    setUp(() async {
      collapsed = 0;
      repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
    });

    testWidgets('trúng tỉ lệ thì lượt bấm đi xuống native, không thu gọn', (
      tester,
    ) async {
      CollapseOpenAdCounter.roll = () => 49;
      // Lần 1 chưa tới click_from: chỉ thu gọn.
      await start(tester);
      await tapCollapse(tester);
      expect(collapsed, 1);

      // Lần 2: 50 %, roll 49 → mở quảng cáo.
      await expandAgain(tester);
      await tapCollapse(tester);
      expect(collapsed, 1);
      expect(repository.nativeTapCount, 1);

      // Mở được thì đếm lại: lần sau lại là lần 1, chỉ thu gọn.
      await tapCollapse(tester);
      expect(collapsed, 2);
      expect(repository.nativeTapCount, 1);
    });

    testWidgets('mỗi lần trượt cộng percent_step tới khi mở', (tester) async {
      // Từ lần 2: 50, 55, 60 % với roll 57 → trượt 2 lần, mở ở lần bấm 4.
      CollapseOpenAdCounter.roll = () => 57;
      await start(tester);
      await tapCollapse(tester);
      for (var tap = 2; tap <= 3; tap++) {
        await expandAgain(tester);
        await tapCollapse(tester);
        expect(collapsed, tap, reason: 'lần $tap thu gọn');
      }
      await expandAgain(tester);
      await tapCollapse(tester);
      expect(collapsed, 3);
      expect(repository.nativeTapCount, 1);
    });

    testWidgets('bấm thẻ / CTA của native thì đếm lại từ đầu', (tester) async {
      CollapseOpenAdCounter.roll = () => 0;
      await start(tester);
      await tapCollapse(tester);
      expect(collapsed, 1);

      // SDK báo native được bấm (thẻ / CTA): lần bấm X kế lại là lần 1.
      await expandAgain(tester);
      AdClickSignal.notify(_nativeA.key);
      await tester.pump();
      await tapCollapse(tester);
      expect(collapsed, 2);
      expect(repository.nativeTapCount, 0);

      // Click của placement khác không làm đếm lại: lần 2 mở quảng cáo.
      await expandAgain(tester);
      AdClickSignal.notify(_nativeB.key);
      await tester.pump();
      await tapCollapse(tester);
      expect(collapsed, 2);
      expect(repository.nativeTapCount, 1);
    });

    testWidgets('đếm theo vị trí trong phiên, không theo widget', (
      tester,
    ) async {
      CollapseOpenAdCounter.roll = () => 0;
      await start(tester);
      await tapCollapse(tester);
      expect(collapsed, 1);

      // Widget mới (màn khác, template khác) của cùng vị trí: tiếp ở lần 2.
      await tester.pumpWidget(const SizedBox.shrink());
      await start(tester, placement: _nativeB);
      await tapCollapse(tester);
      expect(collapsed, 1);
      expect(repository.nativeTapCount, 1);
    });

    testWidgets('version 1: lượt bấm trong open_ad_on_clicks đi xuống native', (
      tester,
    ) async {
      const clickList = CollapseOpenAdPolicy(openOnClicks: {2});
      await start(tester, openAd: clickList);
      await tapCollapse(tester);
      expect(collapsed, 1);

      // Lần 2 đi xuống native; bấm thẻ (SDK báo click) không đếm lại.
      await expandAgain(tester, openAd: clickList);
      await tapCollapse(tester);
      expect(collapsed, 1);
      expect(repository.nativeTapCount, 1);
      AdClickSignal.notify(_nativeA.key);
      await tester.pump();

      // Lần 3 thu gọn.
      await tapCollapse(tester);
      expect(collapsed, 2);
      expect(repository.nativeTapCount, 1);
    });

    testWidgets('tắt thì nút luôn thu gọn', (tester) async {
      CollapseOpenAdCounter.roll = () => 0;
      await start(tester, openAd: CollapseOpenAdPolicy.off);
      await tapCollapse(tester);
      for (var tap = 2; tap <= 3; tap++) {
        await expandAgain(tester, openAd: CollapseOpenAdPolicy.off);
        await tapCollapse(tester);
      }
      expect(collapsed, 3);
      expect(repository.nativeTapCount, 0);
    });
  });

  testWidgets('native mở rộng không cao quá 75% màn', (tester) async {
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdsCollapsibleNative(
            nativePlacement: _nativeA,
            bannerPlacement: _bannerA,
            nativeHeight: 1000,
          ),
        ),
      ),
    );
    await tester.pump();

    // Màn thử 800×600: trần 600 × 0.75 = 450.
    expect(tester.getSize(find.byType(AdsCollapsibleNative)).height, 450);
    expect(tester.getSize(find.byType(AdsNative)).height, 450);
  });

  testWidgets('native collapse changes from large to small native placement', (
    tester,
  ) async {
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AdsCollapsibleNative(
            nativePlacement: _nativeA,
            collapsedNativePlacement: _nativeB,
            nativeHeight: 170,
            collapsedNativeHeight: 60,
            closeButton: SizedBox.square(
              dimension: 24,
              child: Text('collapse'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      tester.widget<AdsNative>(find.byType(AdsNative)).placement,
      _nativeA,
    );

    await tester.tap(find.text('collapse'));
    await tester.pump();
    expect(
      tester.widget<AdsNative>(find.byType(AdsNative)).placement,
      _nativeB,
    );
    expect(find.byType(AdsBanner), findsNothing);
  });

  testWidgets('iOS Collap1: nút X cùng cỡ nút thu gọn của Collap2', (
    tester,
  ) async {
    const channel = MethodChannel('core_ads/collapsible_native');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => null,
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      );
    });
    const placement = AdPlacement(
      key: 'collap1_preview',
      type: AdType.native,
      nativeFactoryId: 'Collap1Expanded',
    );
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(
      AdsConfig(
        environment: AdsEnvironment.test,
        adUnitIds: AdUnitIds({placement: 'native-a'}),
      ),
      repository: repository,
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AdsCollapsibleNative(
            nativePlacement: placement,
            nativeHeight: 300,
          ),
        ),
      ),
    );
    await tester.pump();

    final button = tester.widget<NativeAdCloseButton>(
      find.byType(NativeAdCloseButton),
    );
    debugDefaultTargetPlatformOverride = null;
    expect(button.circleDimension, NativeAdCollapseButton.circleDimension);
    expect(button.circleDimension, 22);
  });

  testWidgets('native collapse keeps the loaded ad when placement is shared', (
    tester,
  ) async {
    final layoutCalls = <MethodCall>[];
    const channel = MethodChannel('core_ads/collapsible_native');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      layoutCalls.add(call);
      return null;
    });
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      );
    });
    const expandedPlacement = AdPlacement(
      key: 'collap_preview',
      type: AdType.native,
      nativeFactoryId: 'Collap2Expanded',
    );
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(
      AdsConfig(
        environment: AdsEnvironment.test,
        adUnitIds: AdUnitIds({expandedPlacement: 'native-a'}),
      ),
      repository: repository,
    );
    var expanded = true;
    Widget page() => MaterialApp(
      home: Scaffold(
        body: AdsCollapsibleNative(
          nativePlacement: expandedPlacement,
          nativeHeight: 170,
          nativeRefreshRate: const Duration(seconds: 2),
          expanded: expanded,
          onCollapsed: () => expanded = false,
        ),
      ),
    );

    await tester.pumpWidget(page());
    await tester.pump();
    expect(
      repository.loadedNativePlacements.single.nativeFactoryId,
      'Collap2Expanded',
    );

    await tester.tap(find.byType(NativeAdCloseButton));
    await tester.pump();
    // Dải thu gọn nhân theo chiều rộng ô như mẫu native (màn thử 800×600:
    // cạnh ngắn 600 nên tỉ lệ kẹp ở 1,5).
    expect(
      tester.getSize(find.byType(AdsCollapsibleNative)).height,
      NativeAdType.collap2Collapsed.resolveHeight(
        600,
        screenWidth: 800,
        slotWidth: 800,
      ),
    );
    expect(
      tester.getSize(find.byType(AdsCollapsibleNative)).height,
      (NativeAdType.collap2Collapsed.height! * 1.5).ceilToDouble(),
    );
    expect(repository.loadedNativePlacements.length, 1);
    expect(repository.clearedPlacements, isEmpty);
    expect(
      (layoutCalls.last.arguments as Map<Object?, Object?>)['collapsed'],
      true,
    );
    expect(
      (layoutCalls.last.arguments
          as Map<Object?, Object?>)['collapsedFactoryId'],
      'Collap2Collapsed',
    );

    // Mở rộng lại bằng prop: không tải lại ad.
    await tester.pumpWidget(page());
    expanded = true;
    await tester.pumpWidget(page());
    await tester.pump();
    expect(repository.loadedNativePlacements.length, 1);
    expect(repository.clearedPlacements, isEmpty);
    expect(
      (layoutCalls.last.arguments as Map<Object?, Object?>)['collapsed'],
      false,
    );

    // Thu gọn lại rồi tới refresh_ms (tính từ lúc native hiện): tải ad mới và
    // mở rộng lại.
    await tester.tap(find.byType(NativeAdCloseButton));
    await tester.pump();
    expect(
      (layoutCalls.last.arguments as Map<Object?, Object?>)['collapsed'],
      true,
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(repository.clearedPlacements, [expandedPlacement]);
    expect(repository.loadedNativePlacements.length, 2);
    expect(tester.getSize(find.byType(AdsCollapsibleNative)).height, 170);
    expect(
      (layoutCalls.last.arguments as Map<Object?, Object?>)['collapsed'],
      false,
    );
  });

  testWidgets('collapse to banner shows the banner when the native fails', (
    tester,
  ) async {
    final repository = _FakeAdsRepository()
      ..nextNativeLoad = Future.value(
        const AdResult.failure(AdFailure(code: 'no_fill', message: 'No fill')),
      );
    await CoreAds.initialize(_config(), repository: repository);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AdsCollapsibleNative(
            nativePlacement: _nativeA,
            bannerPlacement: _bannerA,
            nativeHeight: 120,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(AdsNative), findsNothing);
    expect(
      tester.widget<AdsBanner>(find.byType(AdsBanner)).placement,
      _bannerA,
    );
  });

  testWidgets('collapse to banner expands a new native at refresh time', (
    tester,
  ) async {
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AdsCollapsibleNative(
            nativePlacement: _nativeA,
            bannerPlacement: _bannerA,
            nativeHeight: 120,
            nativeRefreshRate: Duration(seconds: 2),
            closeButton: SizedBox.square(
              dimension: 24,
              child: Text('collapse'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('collapse'));
    await tester.pump();
    expect(find.byType(AdsBanner), findsOneWidget);
    expect(repository.loadedNativePlacements.length, 1);

    // Tới refresh_ms khi đang hiện banner: tải native mới và mở rộng lại.
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.byType(AdsBanner), findsNothing);
    expect(find.byType(AdsNative), findsOneWidget);
    expect(repository.clearedPlacements, containsAll([_nativeA, _bannerA]));
    expect(repository.loadedNativePlacements.length, 2);
  });

  testWidgets(
    'collapse control stays hidden during initial and refresh loads',
    (tester) async {
      final repository = _FakeAdsRepository();
      final initialLoad = Completer<AdResult<void>>();
      repository.nextNativeLoad = initialLoad.future;
      await CoreAds.initialize(_config(), repository: repository);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdsCollapsibleNative(
              nativePlacement: _nativeA,
              bannerPlacement: _bannerA,
              nativeHeight: 120,
            ),
          ),
        ),
      );
      expect(find.byType(NativeAdShimmer), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);

      initialLoad.complete(const AdResult.success(null));
      await tester.pump();
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);

      final refreshLoad = Completer<AdResult<void>>();
      repository.nextNativeLoad = refreshLoad.future;
      await CoreAds.clear(_nativeA);
      await tester.pump();
      expect(find.byType(NativeAdShimmer), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);

      refreshLoad.complete(const AdResult.success(null));
      await tester.pump();
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsOneWidget);
    },
  );

  testWidgets('native retries after refresh_ms when the load fails', (
    tester,
  ) async {
    final repository = _FakeAdsRepository()
      ..nextNativeLoad = Future.value(
        const AdResult.failure(AdFailure(code: 'no_fill', message: 'No fill')),
      );
    await CoreAds.initialize(_config(), repository: repository);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AdsNative(
            placement: _nativeA,
            refreshRate: Duration(seconds: 2),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(repository.nativeLoadCount, 1);

    final retryLoad = Completer<AdResult<void>>();
    repository.nextNativeLoad = retryLoad.future;
    await tester.pump(const Duration(seconds: 1));
    expect(repository.nativeLoadCount, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(repository.nativeLoadCount, 2);
    // Thử lại sau lỗi: giữ phần lỗi, không hiện shimmer.
    await tester.pump();
    expect(find.byType(NativeAdShimmer), findsNothing);

    retryLoad.complete(const AdResult.success(null));
    await tester.pump();
    await tester.pump();
    // Ad mới hiện: chu kỳ refresh bình thường bắt đầu từ đây.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(repository.clearedPlacements, [_nativeA]);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('native retry after a failure waits until the app resumes', (
    tester,
  ) async {
    final repository = _FakeAdsRepository()
      ..nextNativeLoad = Future.value(
        const AdResult.failure(AdFailure(code: 'no_fill', message: 'No fill')),
      );
    await CoreAds.initialize(_config(), repository: repository);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AdsNative(
            placement: _nativeA,
            refreshRate: Duration(seconds: 2),
          ),
        ),
      ),
    );
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 3));
    expect(repository.nativeLoadCount, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(repository.nativeLoadCount, 2);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shared collapsible native hides on failure until a retry', (
    tester,
  ) async {
    final repository = _FakeAdsRepository()
      ..nextNativeLoad = Future.value(
        const AdResult.failure(AdFailure(code: 'no_fill', message: 'No fill')),
      );
    await CoreAds.initialize(_config(), repository: repository);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AdsCollapsibleNative(
            nativePlacement: _nativeA,
            nativeHeight: 120,
            nativeRefreshRate: Duration(seconds: 2),
            closeButton: SizedBox.square(
              dimension: 24,
              child: Text('collapse'),
            ),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(AdsCollapsibleNative)).height, 120);
    await tester.pump();
    expect(tester.getSize(find.byType(AdsCollapsibleNative)).height, 0);
    expect(find.text('collapse'), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(repository.nativeLoadCount, 2);
    expect(tester.getSize(find.byType(AdsCollapsibleNative)).height, 120);
    expect(find.text('collapse'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the last shared collapsible native resets the cached view', (
    tester,
  ) async {
    final layoutCalls = _recordCollapseLayout(tester);
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: _sharedCollapsible('home'))),
    );
    await tester.pump();
    await tester.tap(find.text('home'));
    await tester.pump();
    expect(_lastCollapsed(layoutCalls), isTrue);

    // Ad còn trong cache, không còn ai dùng view: view về layout mở rộng và
    // giữ binding cho lần mount sau.
    await tester.pumpWidget(const SizedBox.shrink());
    expect(layoutCalls.last.method, 'reset');
    expect(layoutCalls.map((call) => call.method), isNot(contains('clear')));
    expect(repository.clearedPlacements, isEmpty);
  });

  testWidgets('a slot leaving keeps the remaining slot state', (tester) async {
    final layoutCalls = _recordCollapseLayout(tester);
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);
    Widget page({required bool second}) => MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            _sharedCollapsible('first'),
            if (second) _sharedCollapsible('second'),
          ],
        ),
      ),
    );

    await tester.pumpWidget(page(second: true));
    await tester.pump();
    await tester.tap(find.text('first'));
    await tester.pump();
    expect(_slotHeight(tester, 'first'), lessThan(300));
    expect(_lastCollapsed(layoutCalls), isTrue);
    layoutCalls.clear();

    await tester.pumpWidget(page(second: false));
    await tester.pump();
    expect(layoutCalls, isEmpty);
    expect(_slotHeight(tester, 'first'), lessThan(300));
  });

  testWidgets('back gives the view the lower screen state during the pop', (
    tester,
  ) async {
    final layoutCalls = _recordCollapseLayout(tester);
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: Scaffold(body: _sharedCollapsible('home')),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('home'));
    await tester.pump();
    expect(_lastCollapsed(layoutCalls), isTrue);
    layoutCalls.clear();

    // Push: màn mới chưa giữ view thì không đổi layout của view Home đang hiện.
    unawaited(
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(body: _sharedCollapsible('guide')),
        ),
      ),
    );
    await tester.pump();
    expect(layoutCalls, isEmpty);
    await tester.pumpAndSettle();
    expect(_lastCollapsed(layoutCalls), isFalse);
    expect(_slotHeight(tester, 'guide'), 300);
    layoutCalls.clear();

    // Back: ngay khi animation pop bắt đầu, view về trạng thái thu gọn của
    // Home, lúc màn Guide còn chưa bị huỷ.
    navigator.currentState!.pop();
    for (var frame = 0; frame < 4; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.byKey(const ValueKey('guide')), findsOneWidget);
    expect(_lastCollapsed(layoutCalls), isTrue);

    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('guide')), findsNothing);
    expect(_lastCollapsed(layoutCalls), isTrue);
    expect(
      layoutCalls.map((call) => call.method),
      everyElement('setCollapsed'),
    );
    expect(_slotHeight(tester, 'home'), lessThan(300));
  });

  testWidgets('switching tabs gives the view the visible tab state', (
    tester,
  ) async {
    final layoutCalls = _recordCollapseLayout(tester);
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);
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
                  _sharedCollapsible('tab0'),
                  _sharedCollapsible('tab1'),
                ],
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('tab0'));
    await tester.pump();
    expect(_lastCollapsed(layoutCalls), isTrue);

    setTab(() => tab = 1);
    await tester.pumpAndSettle();
    expect(_lastCollapsed(layoutCalls), isFalse);
    expect(_slotHeight(tester, 'tab1'), 300);

    setTab(() => tab = 0);
    await tester.pumpAndSettle();
    expect(_lastCollapsed(layoutCalls), isTrue);
    expect(_slotHeight(tester, 'tab0'), lessThan(300));
  });

  testWidgets(
    'disposing a collapsible native that clears its ad drops the view',
    (tester) async {
      final layoutCalls = <MethodCall>[];
      const channel = MethodChannel('core_ads/collapsible_native');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        layoutCalls.add(call);
        return null;
      });
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        );
      });
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdsCollapsibleNative(
              nativePlacement: _nativeA,
              nativeHeight: 120,
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.pumpWidget(const SizedBox.shrink());
      expect(repository.clearedPlacements, [_nativeA]);
      expect(layoutCalls.last.method, 'clear');
    },
  );

  testWidgets('language selection loads a separate native placement', (
    tester,
  ) async {
    final repository = _FakeAdsRepository();
    final controller = AdScenarioController(
      initialScript: AdScript.parse(
        adConfigJson(
          full: {
            'native_language': {
              'type': 'native',
              'ad_type': 'native',
              'template': 'Big1',
            },
            'native_language_2': {
              'type': 'native',
              'ad_type': 'native',
              'template': 'Big2',
            },
          },
        ),
      ),
      resolveAdUnitIds: (name, type) => [name],
      buildAdsConfig: (ids) =>
          AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
      initializeAds: (config) =>
          CoreAds.initialize(config, repository: repository),
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    Widget page(bool selected) => MaterialApp(
      home: Scaffold(
        body: AdsLanguageStartNative(
          controller: controller,
          placementKey: 'native_language',
          selectedPlacementKey: 'native_language_2',
          hasSelectedLanguage: selected,
        ),
      ),
    );
    await tester.pumpWidget(page(false));
    await tester.pump();
    expect(repository.nativeLoadCount, 1);
    expect(find.byType(AdsNative), findsOneWidget);

    await tester.pumpWidget(page(true));
    await tester.pump();
    expect(repository.nativeLoadCount, 2);
    expect(
      tester.widget<AdsNative>(find.byType(AdsNative)).placement.key,
      'native_language_2.native',
    );
  });

  testWidgets('language slot loads the second placement only once', (
    tester,
  ) async {
    final repository = _FakeAdsRepository();
    final controller = AdScenarioController(
      initialScript: AdScript.parse(
        adConfigJson(
          full: {
            'native_language': {
              'type': 'native',
              'ad_type': 'native',
              'template': 'Big1',
              'ad_ids': {
                'native': ['first'],
              },
            },
            'native_language_2': {
              'type': 'native',
              'ad_type': 'native',
              'template': 'Big2',
              'ad_ids': {
                'native': ['second'],
              },
            },
          },
        ),
      ),
      resolveAdUnitIds: (name, type) => [name],
      buildAdsConfig: (ids) =>
          AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
      initializeAds: (config) =>
          CoreAds.initialize(config, repository: repository),
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(controller.resolve('native_language').native!.ids, ['first']);
    expect(controller.resolve('native_language_2').native!.ids, ['second']);

    Widget page(bool selected) => MaterialApp(
      home: Scaffold(
        body: CoreAdSlot(
          controller: controller,
          placementKey: selected ? 'native_language_2' : 'native_language',
        ),
      ),
    );

    await tester.pumpWidget(page(false));
    await tester.pump();
    expect(repository.nativeLoadCount, 1);
    expect(
      tester.widget<AdsNative>(find.byType(AdsNative)).placement.key,
      'native_language.native',
    );

    await tester.pumpWidget(page(true));
    await tester.pump();
    expect(repository.nativeLoadCount, 2);
    expect(
      tester.widget<AdsNative>(find.byType(AdsNative)).placement.key,
      'native_language_2.native',
    );

    await tester.pumpWidget(page(true));
    await tester.pump();
    expect(repository.nativeLoadCount, 2);
  });

  testWidgets(
    'slot fits native height to free space, then shrinks the template',
    (tester) async {
      tester.view.physicalSize = const Size(400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repository = _FakeAdsRepository();
      final controller = AdScenarioController(
        initialScript: AdScript.parse(
          adConfigJson(
            full: {
              'native_big': {
                'type': 'native',
                'ad_type': 'native',
                'template': 'Big1',
                'ad_ids': {
                  'native': ['big'],
                },
              },
              'native_small': {
                'type': 'native',
                'ad_type': 'native',
                'template': 'Small1',
                'ad_ids': {
                  'native': ['small'],
                },
              },
              'native_media': {
                'type': 'native',
                'ad_type': 'native',
                'template': 'short_media',
                'ad_ids': {
                  'native': ['media'],
                },
              },
            },
            templates: {
              'short_media': {'base': 'Big1', 'media_height_dp': 120},
            },
          ),
        ),
        resolveAdUnitIds: (name, type) => [name],
        buildAdsConfig: (ids) =>
            AdsConfig(environment: AdsEnvironment.test, adUnitIds: ids),
        initializeAds: (config) =>
            CoreAds.initialize(config, repository: repository),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      // Big1 trên Android: phần cố định 144 + media 120.
      final floor = NativeAdType.big1.minHeight(
        platform: TargetPlatform.android,
      )!;
      expect(floor, 264);
      expect(NativeAdType.big1.minHeight(platform: TargetPlatform.iOS), 258);
      // Big2 trên Android: CTA cùng hàng thông tin, phần cố định 104.
      expect(
        NativeAdType.big2.minHeight(platform: TargetPlatform.android),
        224,
      );
      expect(NativeAdType.big9.minHeight(platform: TargetPlatform.iOS), 202);
      expect(
        NativeAdType.collap2Expanded.minHeight(
          platform: TargetPlatform.android,
        ),
        302,
      );
      expect(NativeAdType.small1.minHeight(), isNull);

      // Ô bị giới hạn (Flexible) còn [free] chỗ trống ở chân màn.
      Future<void> pump(
        String key, {
        double? free,
        double? nativeHeight,
      }) async {
        final slot = CoreAdSlot(
          controller: controller,
          placementKey: key,
          nativeHeight: nativeHeight,
          safeAreaBottom: false,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (free == null)
                    slot
                  else ...[
                    SizedBox(height: 1000 - free),
                    Flexible(child: slot),
                  ],
                ],
              ),
            ),
          ),
        );
        await tester.pump();
      }

      double nativeHeight() =>
          tester.widget<AdsNative>(find.byType(AdsNative)).height;
      double slotHeight() => tester.getSize(find.byType(CoreAdSlot)).height;

      // Màn rộng 400: mẫu nhân 400 / 360.
      const scale = 400 / 360;
      final comfortable = (144 * scale + 120).ceilToDouble();
      final fitFloor = NativeAdType.big1.fitMinHeight(
        platform: TargetPlatform.android,
      )!;
      expect(fitFloor, 149);

      // Không giới hạn: chiều cao template (36% của 1000).
      await pump('native_big');
      expect(nativeHeight(), 360);

      // Chỗ trống 300: native thấp xuống vừa chỗ trống (media còn trên 120).
      await pump('native_big', free: 300);
      expect(nativeHeight(), 300);
      expect(slotHeight(), 300);

      // Chỗ trống 200, thấp hơn phần cố định + media 120: native vẫn vừa chỗ
      // trống, mẫu Kotlin / Swift thu nhỏ phần cố định.
      await pump('native_big', free: 200);
      expect(nativeHeight(), 200);
      expect(slotHeight(), 200);

      // Chỗ trống 100, thấp hơn cả mức mẫu thu nhỏ hết cỡ: native giữ mức đó,
      // ô chỉ cao 100 và cắt phần đáy.
      await pump('native_big', free: 100);
      expect(nativeHeight(), fitFloor);
      expect(slotHeight(), 100);
      expect(tester.takeException(), isNull);

      // App truyền chiều cao quá thấp mà ô không bị giới hạn: không dưới phần
      // cố định (đã nhân tỉ lệ) + media 120.
      await pump('native_big', nativeHeight: 100);
      expect(nativeHeight(), comfortable);

      // Small có nội dung cố định: chiều cao nhân theo tỉ lệ, không co theo chỗ
      // trống.
      await pump('native_small', free: 100);
      expect(nativeHeight(), (136 * scale).ceilToDouble());
      expect(slotHeight(), 100);

      // Template riêng có media_height_dp 120: media không cao quá 120 nên ô
      // thu lại vừa phần cố định + media (cùng nhân tỉ lệ), không chừa khoảng
      // trống dưới CTA.
      await pump('native_media');
      expect(nativeHeight(), ((144 + 120) * scale).ceilToDouble());
      // Chỗ trống ít hơn: vẫn vừa chỗ trống như template thường.
      await pump('native_media', free: 200);
      expect(nativeHeight(), 200);
      expect(slotHeight(), 200);
    },
  );

  testWidgets('full-screen native close and refresh timers start on display', (
    tester,
  ) async {
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);
    var closed = 0;
    var visible = 0;
    const step = AdScenarioStep(
      branch: 'native_inter',
      placement: _nativeA,
      ids: ['native-a'],
      waitTime: Duration(seconds: 3),
      refreshRate: Duration(seconds: 2),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdsFullScreenNative(
            step: step,
            onClose: () => closed++,
            onVisible: () => visible++,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(visible, 1);
    expect(find.byIcon(Icons.close), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    expect(repository.clearedPlacements, [_nativeA]);
    await tester.pump();
    expect(visible, 2);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byIcon(Icons.close), findsOneWidget);
    final adBounds = tester.getRect(find.byType(AdsNative));
    final closeBounds = tester.getRect(find.byIcon(Icons.close));
    expect(closeBounds.top, greaterThanOrEqualTo(adBounds.top));
    expect(closeBounds.bottom, lessThanOrEqualTo(adBounds.bottom));
    await tester.tap(find.byIcon(Icons.close));
    expect(closed, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    final cleared = repository.clearedPlacements.length;
    await tester.pump(const Duration(seconds: 4));
    expect(repository.clearedPlacements.length, cleared);
  });

  testWidgets(
    'full-screen native counts wait_ms down before the close button',
    (tester) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      const step = AdScenarioStep(
        branch: 'native_inter',
        placement: _nativeA,
        ids: ['native-a'],
        waitTime: Duration(milliseconds: 2500),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdsFullScreenNative(step: step, onClose: () {}),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      // Góc cung tiến trình quanh số đếm (0 khi chưa vẽ cung).
      double ringSweep() {
        var sweep = 0.0;
        expect(
          find.descendant(
            of: find.byType(NativeAdCountdown),
            matching: find.byType(CustomPaint),
          ),
          paints..everything((method, arguments) {
            if (method == #drawArc) sweep = arguments[2] as double;
            return true;
          }),
        );
        return sweep;
      }

      // 2500 ms: số đầu giữ phần lẻ (0,5 s), các số sau mỗi số 1 giây.
      expect(find.text('3'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(ringSweep(), lessThan(0.1));
      await tester.pump(const Duration(milliseconds: 499));
      expect(find.text('3'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('2'), findsOneWidget);
      // Vòng chạy đều, không nhảy theo số: 1250 / 2500 ms là nửa vòng.
      await tester.pump(const Duration(milliseconds: 750));
      expect(ringSweep(), closeTo(math.pi, 0.1));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('1'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('1'), findsNothing);
      expect(find.byIcon(Icons.close), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('full-screen native refresh pauses while the app is inactive', (
    tester,
  ) async {
    final repository = _FakeAdsRepository();
    await CoreAds.initialize(_config(), repository: repository);
    const step = AdScenarioStep(
      branch: 'native_inter',
      placement: _nativeA,
      ids: ['native-a'],
      refreshRate: Duration(seconds: 2),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdsFullScreenNative(step: step, onClose: () {}),
        ),
      ),
    );
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 3));
    expect(repository.clearedPlacements, isEmpty);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 2));
    expect(repository.clearedPlacements, [_nativeA]);
  });

  for (final (platform, type, textButton) in [
    (TargetPlatform.android, NativeAdType.full1, false),
    (TargetPlatform.android, NativeAdType.full2, false),
    (TargetPlatform.android, NativeAdType.full3, false),
    (TargetPlatform.android, NativeAdType.full4, false),
    (TargetPlatform.android, NativeAdType.full5, true),
    (TargetPlatform.iOS, NativeAdType.full1, false),
    (TargetPlatform.iOS, NativeAdType.full2, false),
    (TargetPlatform.iOS, NativeAdType.full3, true),
  ]) {
    testWidgets('${platform.name} ${type.factoryId} uses its close control', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final placement = AdPlacement(
        key: 'native_full',
        type: AdType.native,
        nativeFactoryId: type.factoryId,
      );
      await CoreAds.initialize(
        AdsConfig(
          environment: AdsEnvironment.test,
          adUnitIds: AdUnitIds({placement: 'native-a'}),
        ),
        repository: _FakeAdsRepository(),
      );
      var closed = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdsFullScreenNative(
              step: AdScenarioStep(
                branch: 'native_inter',
                placement: placement,
                ids: const ['native-a'],
              ),
              onClose: () => closed++,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      final backgroundColor =
          platform == TargetPlatform.android &&
              (type == NativeAdType.full2 || type == NativeAdType.full4)
          ? const Color(0xFF1B1B1B)
          : Colors.white;
      expect(
        find.descendant(
          of: find.byType(AdsFullScreenNative),
          matching: find.byWidgetPredicate(
            (widget) => widget is ColoredBox && widget.color == backgroundColor,
          ),
        ),
        findsWidgets,
      );
      expect(find.text('Next'), textButton ? findsOneWidget : findsNothing);
      expect(
        find.byIcon(Icons.close),
        textButton ? findsNothing : findsOneWidget,
      );
      final android = platform == TargetPlatform.android;
      // Android (base 1.1.1): vòng tròn 40 nền tối đậm viền trắng, nút chữ 72.
      final expectedColor = textButton
          ? const Color(0xFF017FE6)
          : android
          ? const Color(0xE6303438)
          : const Color(0x66000000);
      final control = find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).color == expectedColor,
      );
      expect(control, findsOneWidget);
      expect(
        tester.getSize(control),
        textButton
            ? Size(android ? 72 : 56, 40)
            : android
            ? const Size(40, 40)
            : const Size(28, 28),
      );
      expect(
        find.byType(FullScreenCloseRing),
        android ? findsOneWidget : findsNothing,
      );
      await tester.tap(
        textButton ? find.text('Next') : find.byIcon(Icons.close),
      );
      expect(closed, 1);
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('android: nút đóng native toàn màn nằm trong dải 72 trên cùng, '
      'vành đệm nuốt chạm', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final repository = _FakeAdsRepository();
    final placement = AdPlacement(
      key: 'native_full',
      type: AdType.native,
      nativeFactoryId: NativeAdType.full1.factoryId,
    );
    await CoreAds.initialize(
      AdsConfig(
        environment: AdsEnvironment.test,
        adUnitIds: AdUnitIds({placement: 'native-a'}),
      ),
      repository: repository,
    );
    var closed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdsFullScreenNative(
            step: AdScenarioStep(
              branch: 'native_inter',
              placement: placement,
              ids: const ['native-a'],
              waitTime: const Duration(seconds: 2),
            ),
            onClose: () => closed++,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // Đếm ngược và nút đóng cùng chỗ: vành 72 ở góc trên phải, nút 56 giữa vành.
    final screen = tester.getSize(find.byType(AdsFullScreenNative));
    final ring = find.byType(FullScreenCloseRing);
    expect(find.byType(NativeAdCountdown), findsOneWidget);
    expect(tester.getRect(ring), Rect.fromLTWH(screen.width - 72, 0, 72, 72));
    expect(
      tester.getRect(find.byType(NativeAdCountdown)),
      Rect.fromLTWH(screen.width - 64, 8, 56, 56),
    );

    // Chạm vào vành (ngoài nút) không xuống quảng cáo.
    await tester.tapAt(Offset(screen.width - 4, 4));
    await tester.pump();
    expect(repository.nativeTapCount, 0);
    expect(closed, 0);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    final close = find.byType(NativeAdCloseButton);
    expect(tester.getRect(close), Rect.fromLTWH(screen.width - 64, 8, 56, 56));
    await tester.tapAt(Offset(screen.width - 4, 4));
    await tester.pump();
    expect(closed, 0);
    expect(repository.nativeTapCount, 0);
    // Cả vùng bấm 56 (không chỉ vòng tròn 40) đóng được.
    await tester.tapAt(tester.getTopLeft(close) + const Offset(3, 3));
    expect(closed, 1);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('full native uses custom card background around Safe Area', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final placement = AdPlacement(
      key: 'native_full_custom',
      type: AdType.native,
      nativeFactoryId: NativeAdType.full2.factoryId,
      nativeStyle: NativeAdStyle.fromJson({'card_bg': '#123456'}),
    );
    await CoreAds.initialize(
      AdsConfig(
        environment: AdsEnvironment.test,
        adUnitIds: AdUnitIds({placement: 'native-a'}),
      ),
      repository: _FakeAdsRepository(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdsFullScreenNative(
            step: AdScenarioStep(
              branch: 'native_inter',
              placement: placement,
              ids: const ['native-a'],
            ),
            onClose: () {},
          ),
        ),
      ),
    );
    expect(
      find.descendant(
        of: find.byType(AdsFullScreenNative),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox && widget.color == const Color(0xFF123456),
        ),
      ),
      findsWidgets,
    );
    debugDefaultTargetPlatformOverride = null;
  });

  group('offline', () {
    tearDown(AdsNetwork.instance.debugReset);

    testWidgets('native refresh keeps the ad while offline, then refreshes', (
      tester,
    ) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdsNative(
              placement: _nativeA,
              refreshRate: Duration(seconds: 2),
              error: Text('native error'),
            ),
          ),
        ),
      );
      await tester.pump();
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);

      // Tới hạn refresh lúc mạng chưa ra internet: không xoá, ô giữ ad.
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(repository.clearedPlacements, isEmpty);
      expect(repository.nativeLoadCount, 1);
      expect(find.text('native error'), findsNothing);
      expect(find.byType(NativeAdShimmer), findsNothing);

      // Hẹn lại sau refreshRate; có mạng rồi thì refresh như thường.
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.online);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(repository.clearedPlacements, [_nativeA]);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('an empty native slot loads as soon as the network is back', (
      tester,
    ) async {
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);
      final repository = _FakeAdsRepository()
        ..nextNativeLoad = Future.value(
          const AdResult.failure(AdFailure.offline()),
        );
      await CoreAds.initialize(_config(), repository: repository);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            // Không có refreshRate: chỉ mạng về mới làm ô tải lại.
            body: AdsNative(placement: _nativeA, error: Text('native error')),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('native error'), findsOneWidget);
      expect(repository.nativeLoadCount, 1);

      // Mạng có đường nhưng chưa ra internet: chưa tải.
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);
      await tester.pump();
      expect(repository.nativeLoadCount, 1);

      AdsNetwork.instance.debugOverride(AdsNetworkStatus.online);
      await tester.pump();
      expect(repository.nativeLoadCount, 2);
      await tester.pump();
      expect(find.text('native error'), findsNothing);

      // Ô đã có ad: mạng chập chờn không làm tải lại.
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);
      await tester.pump();
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.online);
      await tester.pump();
      expect(repository.nativeLoadCount, 2);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('an empty native slot behind another route loads when shown', (
      tester,
    ) async {
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);
      final repository = _FakeAdsRepository()
        ..nextNativeLoad = Future.value(
          const AdResult.failure(AdFailure.offline()),
        );
      await CoreAds.initialize(_config(), repository: repository);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: const Scaffold(body: AdsNative(placement: _nativeA)),
        ),
      );
      await tester.pump();
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Text('other screen')),
      );
      await tester.pumpAndSettle();

      AdsNetwork.instance.debugOverride(AdsNetworkStatus.online);
      await tester.pump();
      expect(repository.nativeLoadCount, 1);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(repository.nativeLoadCount, 2);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('banner refresh keeps the banner while offline', (
      tester,
    ) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdsBanner(
              placement: _bannerA,
              refreshRate: Duration(seconds: 2),
              error: Text('banner error'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(repository.bannerLoadCount, 1);
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);

      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(repository.clearedPlacements, isEmpty);
      expect(repository.bannerLoadCount, 1);
      expect(find.text('banner error'), findsNothing);

      AdsNetwork.instance.debugOverride(AdsNetworkStatus.online);
      // Ô đang có banner: mạng về không tải lại ngay, chờ hạn refresh kế.
      await tester.pump();
      expect(repository.bannerLoadCount, 1);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(repository.clearedPlacements, [_bannerA]);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('an empty banner slot loads as soon as the network is back', (
      tester,
    ) async {
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);
      final repository = _FakeAdsRepository()
        ..nextBannerLoad = Future.value(
          const AdResult.failure(AdFailure.offline()),
        );
      await CoreAds.initialize(_config(), repository: repository);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdsBanner(
              placement: _bannerA,
              refreshRate: Duration(seconds: 30),
              error: Text('banner error'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('banner error'), findsOneWidget);

      AdsNetwork.instance.debugOverride(AdsNetworkStatus.online);
      await tester.pump();
      expect(repository.bannerLoadCount, 2);
      await tester.pump();
      expect(find.text('banner error'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('full-screen native refresh keeps the ad while offline', (
      tester,
    ) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      const step = AdScenarioStep(
        branch: 'native_inter',
        placement: _nativeA,
        ids: ['native-a'],
        waitTime: Duration.zero,
        refreshRate: Duration(seconds: 2),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdsFullScreenNative(step: step, onClose: () {}),
          ),
        ),
      );
      await tester.pump();
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.noInternet);

      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(repository.clearedPlacements, isEmpty);

      AdsNetwork.instance.debugOverride(AdsNetworkStatus.online);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(repository.clearedPlacements, [_nativeA]);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('collapsed native keeps the banner while offline', (
      tester,
    ) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdsCollapsibleNative(
              nativePlacement: _nativeA,
              bannerPlacement: _bannerA,
              nativeHeight: 120,
              nativeRefreshRate: Duration(seconds: 2),
              closeButton: SizedBox.square(
                dimension: 24,
                child: Text('collapse'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('collapse'));
      await tester.pump();
      expect(find.byType(AdsBanner), findsOneWidget);
      // Native lớn được dọn lúc thu gọn; từ đây không được xoá thêm gì.
      final clearedAtCollapse = [...repository.clearedPlacements];
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);

      // Tới hạn refresh lúc mất mạng: vẫn thu gọn, không tải native mới.
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.byType(AdsBanner), findsOneWidget);
      expect(repository.clearedPlacements, clearedAtCollapse);
      expect(repository.loadedNativePlacements.length, 1);

      AdsNetwork.instance.debugOverride(AdsNetworkStatus.online);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.byType(AdsBanner), findsNothing);
      expect(repository.loadedNativePlacements.length, 2);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('nghỉ sau no-fill', () {
    tearDown(AdsLoadBackoff.instance.reset);

    /// Khoảng nghỉ đếm theo đồng hồ giả của test; đặt chuỗi [id] vào nghỉ
    /// 30 giây kể từ bây giờ. Repository giả không qua lớp chặn request nên
    /// test tự ghi lượt no-fill.
    void backOff(WidgetTester tester, AdType type, String id) {
      final backoff = AdsLoadBackoff.instance;
      if (backoff.debugNow == null) {
        final start = tester.binding.clock.now();
        backoff.debugNow = () => tester.binding.clock.now().difference(start);
      }
      backoff.onFailed(type, [id], const AdFailure.noFill());
    }

    testWidgets('native tải lỗi: thử lại lúc hết nghỉ, không theo refresh_ms', (
      tester,
    ) async {
      final repository = _FakeAdsRepository()
        ..nextNativeLoad = Future.value(
          const AdResult.failure(AdFailure.noFill()),
        );
      await CoreAds.initialize(_config(), repository: repository);
      backOff(tester, AdType.native, 'native-a');
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdsNative(
              placement: _nativeA,
              // Không chia hết 30 giây: thử lại theo refresh_ms thì lệch.
              refreshRate: Duration(seconds: 7),
              error: Text('native error'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(repository.nativeLoadCount, 1);

      await tester.pump(const Duration(seconds: 29));
      expect(repository.nativeLoadCount, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(repository.nativeLoadCount, 2);
      await tester.pump();
      expect(find.text('native error'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('native tới hạn refresh lúc chuỗi ID đang nghỉ: giữ ad, hết '
        'nghỉ mới refresh', (tester) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdsNative(
              placement: _nativeA,
              refreshRate: Duration(seconds: 2),
              error: Text('native error'),
            ),
          ),
        ),
      );
      await tester.pump();
      // Ô khác cùng chuỗi ID vừa không ra ad.
      await tester.pump(const Duration(seconds: 1));
      backOff(tester, AdType.native, 'native-a');

      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(repository.clearedPlacements, isEmpty);
      expect(find.text('native error'), findsNothing);
      expect(find.byType(NativeAdShimmer), findsNothing);

      // Hẹn lại lúc hết nghỉ (còn 29 giây), không theo refresh_ms.
      await tester.pump(const Duration(seconds: 28));
      expect(repository.clearedPlacements, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(repository.clearedPlacements, [_nativeA]);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('banner tải lỗi: hẹn tải lại theo khoảng nghỉ nếu dài hơn', (
      tester,
    ) async {
      final repository = _FakeAdsRepository()
        ..nextBannerLoad = Future.value(
          const AdResult.failure(AdFailure.noFill()),
        );
      await CoreAds.initialize(_config(), repository: repository);
      backOff(tester, AdType.banner, 'banner-a');
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdsBanner(
              placement: _bannerA,
              refreshRate: Duration(seconds: 2),
              error: Text('banner error'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(repository.bannerLoadCount, 1);

      await tester.pump(const Duration(seconds: 29));
      expect(repository.bannerLoadCount, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(repository.bannerLoadCount, greaterThan(1));

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('banner tới hạn refresh lúc đang nghỉ: giữ banner', (
      tester,
    ) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdsBanner(
              placement: _bannerA,
              refreshRate: Duration(seconds: 2),
              error: Text('banner error'),
            ),
          ),
        ),
      );
      await tester.pump();
      backOff(tester, AdType.banner, 'banner-a');

      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(repository.clearedPlacements, isEmpty);
      expect(repository.bannerLoadCount, 1);
      expect(find.text('banner error'), findsNothing);

      await tester.pump(const Duration(seconds: 27));
      expect(repository.clearedPlacements, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(repository.clearedPlacements, [_bannerA]);
      expect(repository.bannerLoadCount, greaterThan(1));

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('native toàn màn tới hạn refresh lúc đang nghỉ: giữ ad', (
      tester,
    ) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      const step = AdScenarioStep(
        branch: 'native_inter',
        placement: _nativeA,
        ids: ['native-a'],
        waitTime: Duration.zero,
        refreshRate: Duration(seconds: 2),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdsFullScreenNative(step: step, onClose: () {}),
          ),
        ),
      );
      await tester.pump();
      backOff(tester, AdType.native, 'native-a');

      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(repository.clearedPlacements, isEmpty);

      await tester.pump(const Duration(seconds: 28));
      await tester.pump();
      expect(repository.clearedPlacements, [_nativeA]);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('native đang thu gọn tới hạn refresh lúc đang nghỉ: giữ khung '
        'thu gọn', (tester) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdsCollapsibleNative(
              nativePlacement: _nativeA,
              bannerPlacement: _bannerA,
              nativeHeight: 120,
              nativeRefreshRate: Duration(seconds: 2),
              closeButton: SizedBox.square(
                dimension: 24,
                child: Text('collapse'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('collapse'));
      await tester.pump();
      expect(find.byType(AdsBanner), findsOneWidget);
      final clearedAtCollapse = [...repository.clearedPlacements];
      backOff(tester, AdType.native, 'native-a');

      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.byType(AdsBanner), findsOneWidget);
      expect(repository.clearedPlacements, clearedAtCollapse);
      expect(repository.loadedNativePlacements.length, 1);

      await tester.pump(const Duration(seconds: 27));
      await tester.pump();
      expect(find.byType(AdsBanner), findsNothing);
      expect(repository.loadedNativePlacements.length, 2);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('refresh chỉ khi màn đang hiện', () {
    tearDown(AdsNetwork.instance.debugReset);

    // Mỗi lần refresh, CoreAds.clear còn báo tải lại placement nên widget gọi
    // load 2 lần; repository thật gộp 2 lượt này thành 1 request. Vì vậy test
    // đếm lần xoá (mỗi refresh 1 lần) và chỉ so số lần load lúc không tải.

    Route<void> otherScreen() =>
        MaterialPageRoute<void>(builder: (_) => const Text('other screen'));

    testWidgets('banner tới hạn lúc bị màn khác che: chờ, Back về mới tải', (
      tester,
    ) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: const Scaffold(
            body: AdsBanner(
              placement: _bannerA,
              refreshRate: Duration(seconds: 2),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(repository.bannerLoadCount, 1);

      navigator.currentState!.push(otherScreen());
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(repository.clearedPlacements, isEmpty);
      expect(repository.bannerLoadCount, 1);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(repository.clearedPlacements, [_bannerA]);
      expect(repository.bannerLoadCount, greaterThan(1));

      // Đếm lại từ lần tải mới.
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(repository.clearedPlacements, [_bannerA, _bannerA]);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('banner tới hạn lúc app ở nền: chờ, app mở lại mới tải', (
      tester,
    ) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdsBanner(
              placement: _bannerA,
              refreshRate: Duration(seconds: 2),
            ),
          ),
        ),
      );
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 5));
      expect(repository.clearedPlacements, isEmpty);
      expect(repository.bannerLoadCount, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(repository.clearedPlacements, [_bannerA]);
      expect(repository.bannerLoadCount, greaterThan(1));

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('ô banner trống có mạng lại lúc bị che: Back về mới tải', (
      tester,
    ) async {
      AdsNetwork.instance.debugOverride(AdsNetworkStatus.offline);
      final repository = _FakeAdsRepository()
        ..nextBannerLoad = Future.value(
          const AdResult.failure(AdFailure.offline()),
        );
      await CoreAds.initialize(_config(), repository: repository);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: const Scaffold(body: AdsBanner(placement: _bannerA)),
        ),
      );
      await tester.pump();
      expect(repository.bannerLoadCount, 1);
      navigator.currentState!.push(otherScreen());
      await tester.pumpAndSettle();

      AdsNetwork.instance.debugOverride(AdsNetworkStatus.online);
      await tester.pump();
      expect(repository.bannerLoadCount, 1);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(repository.bannerLoadCount, greaterThan(1));

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('native đang thu gọn tới hạn lúc bị che: Back về mới tải', (
      tester,
    ) async {
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: const Scaffold(
            body: AdsCollapsibleNative(
              nativePlacement: _nativeA,
              bannerPlacement: _bannerA,
              nativeHeight: 120,
              nativeRefreshRate: Duration(seconds: 2),
              closeButton: SizedBox.square(
                dimension: 24,
                child: Text('collapse'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('collapse'));
      await tester.pump();
      expect(find.byType(AdsBanner), findsOneWidget);
      final clearedAtCollapse = [...repository.clearedPlacements];

      navigator.currentState!.push(otherScreen());
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(repository.loadedNativePlacements.length, 1);
      expect(repository.clearedPlacements, clearedAtCollapse);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byType(AdsBanner), findsNothing);
      expect(repository.loadedNativePlacements.length, 2);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('native đang thu gọn tới hạn lúc app ở nền: mở lại mới tải', (
      tester,
    ) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      final repository = _FakeAdsRepository();
      await CoreAds.initialize(_config(), repository: repository);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdsCollapsibleNative(
              nativePlacement: _nativeA,
              bannerPlacement: _bannerA,
              nativeHeight: 120,
              nativeRefreshRate: Duration(seconds: 2),
              closeButton: SizedBox.square(
                dimension: 24,
                child: Text('collapse'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('collapse'));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.byType(AdsBanner), findsOneWidget);
      expect(repository.loadedNativePlacements.length, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(find.byType(AdsBanner), findsNothing);
      expect(repository.loadedNativePlacements.length, 2);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}

/// Ghi lại lệnh gửi xuống `core_ads/collapsible_native`.
List<MethodCall> _recordCollapseLayout(WidgetTester tester) {
  final calls = <MethodCall>[];
  const channel = MethodChannel('core_ads/collapsible_native');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    call,
  ) async {
    calls.add(call);
    return null;
  });
  addTearDown(() {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      null,
    );
  });
  return calls;
}

/// `collapsed` của lệnh `setCollapsed` cuối cùng; null nếu chưa có.
bool? _lastCollapsed(List<MethodCall> calls) {
  for (final call in calls.reversed) {
    if (call.method != 'setCollapsed') continue;
    return (call.arguments as Map<Object?, Object?>)['collapsed'] as bool?;
  }
  return null;
}

/// Collapsible dùng chung native của `_nativeA`; nút thu gọn có chữ [label].
Widget _sharedCollapsible(String label) => AdsCollapsibleNative(
  key: ValueKey(label),
  nativePlacement: _nativeA,
  nativeHeight: 300,
  nativeClearOnDispose: false,
  closeButton: SizedBox.square(dimension: 24, child: Text(label)),
);

double _slotHeight(WidgetTester tester, String label) =>
    tester.getSize(find.byKey(ValueKey(label), skipOffstage: false)).height;

const _bannerA = AdPlacement(key: 'banner_a', type: AdType.banner);
const _bannerB = AdPlacement(key: 'banner_b', type: AdType.banner);
const _nativeA = AdPlacement(key: 'native_a', type: AdType.native);
const _nativeB = AdPlacement(key: 'native_b', type: AdType.native);

AdsConfig _config() {
  return AdsConfig(
    environment: AdsEnvironment.test,
    adUnitIds: AdUnitIds({
      _bannerA: 'banner-a',
      _bannerB: 'banner-b',
      _nativeA: 'native-a',
      _nativeB: 'native-b',
    }),
  );
}

class _FakeAdsRepository implements AdsRepository {
  final List<AdPlacement> clearedPlacements = [];
  final List<AdPlacement> loadedNativePlacements = [];
  int nativeLoadCount = 0;
  int nativeTapCount = 0;
  Future<AdResult<void>>? nextNativeLoad;
  int bannerLoadCount = 0;
  Future<AdResult<void>>? nextBannerLoad;

  @override
  Future<AdResult<void>> initialize() async {
    return const AdResult.success(null);
  }

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async {
    if (placement.type == AdType.native) {
      nativeLoadCount++;
      loadedNativePlacements.add(placement);
    }
    if (placement.type == AdType.native && nextNativeLoad != null) {
      final load = nextNativeLoad!;
      nextNativeLoad = null;
      return load;
    }
    if (placement.type == AdType.banner) {
      _clearedBanners.remove(placement);
      bannerLoadCount++;
      final load = nextBannerLoad;
      nextBannerLoad = null;
      if (load != null) return load;
    }
    return const AdResult.success(null);
  }

  /// Banner đã bị xoá và chưa tải lại: [getStatus] trả idle như repository
  /// thật.
  final Set<AdPlacement> _clearedBanners = {};

  @override
  AdLoadStatus getStatus(AdPlacement placement) =>
      _clearedBanners.contains(placement)
      ? AdLoadStatus.idle
      : AdLoadStatus.ready;

  @override
  bool canAttemptShow(AdPlacement placement) => false;

  @override
  bool canShow(AdPlacement placement) => false;

  @override
  void updateFullscreenCooldown(FullscreenAdCooldownConfig cooldown) {}

  @override
  void markFullscreenShown(AdPlacement placement) {}

  /// Widget [banner] trả về (thay cho `AdWidget`).
  Widget bannerAdWidget = const SizedBox.shrink();

  @override
  Widget banner(AdPlacement placement) => bannerAdWidget;

  @override
  Widget nativeAd(AdPlacement placement) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => nativeTapCount++,
    child: const SizedBox.expand(),
  );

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
  Future<void> clear(AdPlacement placement) {
    clearedPlacements.add(placement);
    if (placement.type == AdType.banner) _clearedBanners.add(placement);
    return Future.value();
  }

  @override
  Future<void> clearType(AdType type) async {}

  @override
  Future<void> dispose() async {}
}
