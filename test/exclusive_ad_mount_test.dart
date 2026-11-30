import 'package:core_ads/core_ads.dart';
import 'package:core_ads/src/ads/exclusive_ad_mount.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _p = AdPlacement(key: 'native_inapp.native', type: AdType.native);
const _q = AdPlacement(key: 'native_dialog.native', type: AdType.native);

/// Mô phỏng đúng `AdWidget` của google_mobile_ads: đánh dấu ad đã mount ở
/// `initState`, gỡ ở `dispose`, ném lỗi khi build nếu ad đã được gắn nơi khác.
class _FakeAdWidget extends StatefulWidget {
  const _FakeAdWidget(this.adId);

  final String adId;

  static final Set<String> mountedIds = {};

  @override
  State<_FakeAdWidget> createState() => _FakeAdWidgetState();
}

class _FakeAdWidgetState extends State<_FakeAdWidget> {
  bool _alreadyMounted = false;

  @override
  void initState() {
    super.initState();
    _alreadyMounted = _FakeAdWidget.mountedIds.contains(widget.adId);
    _FakeAdWidget.mountedIds.add(widget.adId);
  }

  @override
  void dispose() {
    _FakeAdWidget.mountedIds.remove(widget.adId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_alreadyMounted) {
      throw FlutterError('This AdWidget is already in the Widget tree');
    }
    return SizedBox(width: 320, height: 50, child: Text('ad:${widget.adId}'));
  }
}

/// Trang giữ state khi cuộn khỏi màn (AutomaticKeepAliveClientMixin).
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child, super.key});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

Widget _slot(AdPlacement placement, {Key? key}) => ExclusiveAdMount(
  key: key,
  placement: placement,
  child: _FakeAdWidget(placement.key),
);

Finder _adIn(String pageKey, AdPlacement placement) => find.descendant(
  of: find.byKey(ValueKey(pageKey), skipOffstage: false),
  matching: find.text('ad:${placement.key}', skipOffstage: false),
);

Widget _page(String name, List<Widget> slots) => Scaffold(
  key: ValueKey(name),
  body: Column(children: [Text(name), ...slots]),
);

void main() {
  setUp(_FakeAdWidget.mountedIds.clear);

  testWidgets('the fake rejects one ad in two places like AdWidget', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(children: [_FakeAdWidget('x'), _FakeAdWidget('x')]),
      ),
    );
    // AdWidget thật ném lỗi khi build; ở đây kèm cả lỗi render của ErrorWidget.
    expect(tester.takeException(), isNotNull);
  });

  testWidgets('a pushed screen takes the ad and gives it back on pop', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigator, home: _page('A', [_slot(_p)])),
    );
    expect(_adIn('A', _p), findsOneWidget);

    navigator.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => _page('B', [_slot(_p)])),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_adIn('B', _p), findsOneWidget);
    expect(_adIn('A', _p), findsNothing);
    expect(_FakeAdWidget.mountedIds, {_p.key});

    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_adIn('A', _p), findsOneWidget);
    expect(_FakeAdWidget.mountedIds, {_p.key});
  });

  testWidgets('every frame of the hand-off mounts the ad at most once', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigator, home: _page('A', [_slot(_p)])),
    );
    navigator.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => _page('B', [_slot(_p)])),
    );
    for (var frame = 0; frame < 6; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull, reason: 'frame $frame');
      final shown =
          _adIn('A', _p).evaluate().length + _adIn('B', _p).evaluate().length;
      expect(shown, lessThanOrEqualTo(1), reason: 'frame $frame');
    }
    await tester.pumpAndSettle();
    expect(_adIn('B', _p), findsOneWidget);
  });

  testWidgets('popping hands the ad back while the pop animation runs', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigator, home: _page('A', [_slot(_p)])),
    );
    navigator.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => _page('B', [_slot(_p)])),
    );
    await tester.pumpAndSettle();
    expect(_adIn('B', _p), findsOneWidget);

    navigator.currentState!.pop();
    for (var frame = 0; frame < 4; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull, reason: 'frame $frame');
    }
    // B vẫn đang trượt ra (còn trong cây) nhưng ad đã về A.
    expect(
      find.byKey(const ValueKey('B'), skipOffstage: false),
      findsOneWidget,
    );
    expect(_adIn('A', _p), findsOneWidget);
    expect(_adIn('B', _p), findsNothing);
    await tester.pumpAndSettle();
    expect(_adIn('A', _p), findsOneWidget);
  });

  testWidgets('a dialog with another placement leaves the page ad alone', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigator, home: _page('A', [_slot(_p)])),
    );
    showDialog<void>(
      context: navigator.currentContext!,
      builder: (_) => Dialog(key: const ValueKey('D'), child: _slot(_q)),
    );
    await tester.pumpAndSettle();
    expect(_adIn('A', _p), findsOneWidget);
    expect(_adIn('D', _q), findsOneWidget);
  });

  testWidgets('a dialog with the same placement borrows the ad', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigator, home: _page('A', [_slot(_p)])),
    );
    showDialog<void>(
      context: navigator.currentContext!,
      builder: (_) => Dialog(key: const ValueKey('D'), child: _slot(_p)),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_adIn('D', _p), findsOneWidget);
    expect(_adIn('A', _p), findsNothing);
    // Chỗ đã nhường giữ đúng kích thước ad, layout màn dưới không nhảy.
    expect(
      tester.getSize(
        find.descendant(
          of: find.byKey(const ValueKey('A')),
          matching: find.byType(ExclusiveAdMount),
        ),
      ),
      const Size(320, 50),
    );

    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(_adIn('A', _p), findsOneWidget);
  });

  testWidgets('the tab with TickerMode on gets the ad', (tester) async {
    var tab = 0;
    late StateSetter setTab;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            setTab = setState;
            return Column(
              children: [
                for (final index in [0, 1])
                  TickerMode(
                    enabled: tab == index,
                    child: KeyedSubtree(
                      key: ValueKey('tab$index'),
                      child: _slot(_p),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_adIn('tab0', _p), findsOneWidget);

    setTab(() => tab = 1);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_adIn('tab1', _p), findsOneWidget);
    expect(_adIn('tab0', _p), findsNothing);
  });

  testWidgets('the visible IndexedStack tab gets the ad', (tester) async {
    // IndexedStack để TickerMode của tab ẩn vẫn bật, chỉ báo ẩn qua
    // Visibility.of. Placement riêng để cảnh báo chưa từng in ở test khác.
    const tabs = AdPlacement(key: 'native_tabs.native', type: AdType.native);
    final logs = <String>[];
    final previous = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    try {
      var tab = 0;
      late StateSetter setTab;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              setTab = setState;
              return IndexedStack(
                index: tab,
                children: [
                  for (final index in [0, 1])
                    KeyedSubtree(
                      key: ValueKey('tab$index'),
                      child: _slot(tabs),
                    ),
                ],
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_adIn('tab0', tabs), findsOneWidget);
      expect(_adIn('tab1', tabs), findsNothing);

      for (final next in [1, 0]) {
        setTab(() => tab = next);
        // Từng frame của lần đổi tab: ad không bao giờ gắn 2 chỗ.
        for (var frame = 0; frame < 4; frame++) {
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
        expect(_adIn('tab$next', tabs), findsOneWidget);
        expect(_adIn('tab${1 - next}', tabs), findsNothing);
      }
    } finally {
      debugPrint = previous;
    }
    expect(logs.where((log) => log.contains('places at once')), isEmpty);
  });

  testWidgets('the visible keep-alive TabBarView tab gets the ad', (
    tester,
  ) async {
    // Tab keep-alive cuộn khỏi màn vẫn mounted, TickerMode vẫn bật.
    const tabs = AdPlacement(
      key: 'native_keep_tabs.native',
      type: AdType.native,
    );
    final logs = <String>[];
    final previous = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    try {
      late TabController controller;
      await tester.pumpWidget(
        MaterialApp(
          home: DefaultTabController(
            length: 2,
            child: Builder(
              builder: (context) {
                controller = DefaultTabController.of(context);
                return TabBarView(
                  children: [
                    for (final index in [0, 1])
                      _KeepAlive(
                        key: ValueKey('tab$index'),
                        child: Column(children: [_slot(tabs)]),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_adIn('tab0', tabs), findsOneWidget);

      for (final next in [1, 0]) {
        controller.animateTo(next);
        // Từng frame của lần chuyển tab: ad không bao giờ gắn 2 chỗ.
        for (var frame = 0; frame < 60; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.takeException(), isNull);
        }
        await tester.pumpAndSettle();
        // Tab vừa rời vẫn còn trong cây nhờ keep-alive.
        expect(
          find.byKey(ValueKey('tab${1 - next}'), skipOffstage: false),
          findsOneWidget,
        );
        expect(_adIn('tab$next', tabs), findsOneWidget);
        expect(_adIn('tab${1 - next}', tabs), findsNothing);
      }
    } finally {
      debugPrint = previous;
    }
    expect(logs.where((log) => log.contains('places at once')), isEmpty);
  });

  testWidgets('two active slots of one placement show the ad once and warn', (
    tester,
  ) async {
    const shared = AdPlacement(key: 'banner_all.banner', type: AdType.banner);
    final logs = <String>[];
    final previous = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Column(
            children: [
              _slot(shared, key: const ValueKey('first')),
              _slot(shared, key: const ValueKey('second')),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
    } finally {
      debugPrint = previous;
    }
    expect(tester.takeException(), isNull);
    expect(_adIn('first', shared), findsOneWidget);
    expect(_adIn('second', shared), findsNothing);
    // Chỗ chưa từng giữ ad không chiếm chỗ.
    expect(tester.getSize(find.byKey(const ValueKey('second'))), Size.zero);
    expect(logs.where((log) => log.contains(shared.key)), hasLength(1));
  });

  testWidgets('switching screens does not warn about sharing', (tester) async {
    final logs = <String>[];
    final previous = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    try {
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: _page('A', [_slot(_p)])),
      );
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => _page('B', [_slot(_p)])),
      );
      await tester.pumpAndSettle();
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
    } finally {
      debugPrint = previous;
    }
    expect(logs.where((log) => log.contains('places at once')), isEmpty);
  });

  testWidgets(
    'clearOnDispose waits for the last screen using a shared placement',
    (tester) async {
      const banner = AdPlacement(key: 'banner_all.banner', type: AdType.banner);
      final repository = _FakeRepository();
      await CoreAds.initialize(
        AdsConfig(environment: AdsEnvironment.test, adUnitIds: AdUnitIds({})),
        repository: repository,
      );
      addTearDown(CoreAds.dispose);
      // App chủ động xoá ad khỏi cache khi widget rời đi.
      Widget page(String name) => _page(name, [
        const AdsBanner(placement: banner, clearOnDispose: true),
      ]);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: page('A')),
      );
      await tester.pumpAndSettle();
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => page('B')),
      );
      await tester.pumpAndSettle();
      expect(_adIn('B', banner), findsOneWidget);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(repository.cleared, isEmpty);
      expect(_adIn('A', banner), findsOneWidget);

      // Màn cuối cùng dùng placement rời đi thì mới xoá.
      await tester.pumpWidget(const SizedBox.shrink());
      expect(repository.cleared, [banner.key]);
    },
  );

  testWidgets('AdsNative on stacked screens shares one cached native ad', (
    tester,
  ) async {
    await CoreAds.initialize(
      AdsConfig(environment: AdsEnvironment.test, adUnitIds: AdUnitIds({})),
      repository: _FakeRepository(),
    );
    addTearDown(CoreAds.dispose);
    Widget native(String name) =>
        _page(name, [const AdsNative(placement: _p, height: 50)]);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigator, home: native('A')),
    );
    await tester.pumpAndSettle();
    expect(_adIn('A', _p), findsOneWidget);

    navigator.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => native('B')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_adIn('B', _p), findsOneWidget);

    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(_adIn('A', _p), findsOneWidget);
  });
}

class _FakeRepository implements AdsRepository {
  final List<String> cleared = [];

  @override
  Future<AdResult<void>> initialize() async => const AdResult.success(null);

  @override
  Future<AdResult<void>> load(
    AdPlacement placement, {
    BannerAdConfig? bannerConfig,
  }) async => const AdResult.success(null);

  @override
  AdLoadStatus getStatus(AdPlacement placement) => AdLoadStatus.ready;

  @override
  Widget nativeAd(AdPlacement placement) => _FakeAdWidget(placement.key);

  @override
  Widget banner(AdPlacement placement) => _FakeAdWidget(placement.key);

  @override
  Future<void> clear(AdPlacement placement) async => cleared.add(placement.key);

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
