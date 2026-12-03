// Chạy trên máy / emulator thật (AdWidget và native ad thật). Lấy id thiết bị
// bằng `flutter devices` rồi thay emulator-5556 bằng id đó:
//   cd example && flutter test integration_test/shared_placement_screens_test.dart -d emulator-5556
//
// Một placement native dùng ở nhiều màn cùng tồn tại (màn dưới vẫn trong
// stack). Mỗi frame của mỗi lần điều hướng: không có lỗi
// "This AdWidget is already in the Widget tree" và chỉ có 1 AdWidget.
import 'package:core_ads/core_ads.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Ad unit native test của Google (Android).
const _testNativeUnit = 'ca-app-pub-3940256099942544/2247696110';

const _native = AdPlacement(
  key: 'it_shared_native',
  type: AdType.native,
  nativeFactoryId: 'Small1',
);

const _collapsible = AdPlacement(
  key: 'it_shared_collap',
  type: AdType.native,
  nativeFactoryId: 'Collap1Expanded',
);

final _adWidget = find.byWidgetPredicate(
  (widget) => widget.runtimeType.toString() == 'AdWidget',
  skipOffstage: false,
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final result = await CoreAds.initialize(
      AdsConfig(
        environment: AdsEnvironment.test,
        adUnitIds: AdUnitIds({
          _native: _testNativeUnit,
          _collapsible: _testNativeUnit,
        }),
        consent: const AdsConsentConfig(enabled: false),
      ),
    );
    expect(result.isSuccess, isTrue, reason: 'CoreAds.initialize failed');
  });

  testWidgets('push and pop', (tester) async {
    final navigator = await _open(tester, _nativeScreen('A'));
    navigator.currentState!.push(_route(_nativeScreen('B')));
    await _frames(tester, 'push B');
    _expectAdIn('B');

    navigator.currentState!.pop();
    await _frames(tester, 'pop B');
    _expectAdIn('A');
  });

  testWidgets('three screens, then popUntil the first', (tester) async {
    final navigator = await _open(tester, _nativeScreen('A'));
    for (final name in ['B', 'C']) {
      navigator.currentState!.push(_route(_nativeScreen(name)));
      await _frames(tester, 'push $name');
      _expectAdIn(name);
    }
    navigator.currentState!.popUntil((route) => route.isFirst);
    await _frames(tester, 'popUntil A');
    _expectAdIn('A');
  });

  testWidgets('pushReplacement and pushAndRemoveUntil', (tester) async {
    final navigator = await _open(tester, _nativeScreen('A'));
    navigator.currentState!.pushReplacement(_route(_nativeScreen('B')));
    await _frames(tester, 'replace A by B');
    _expectAdIn('B');

    navigator.currentState!.push(_route(_nativeScreen('C')));
    await _frames(tester, 'push C');
    navigator.currentState!.pushAndRemoveUntil(
      _route(_nativeScreen('D')),
      (_) => false,
    );
    await _frames(tester, 'go D');
    _expectAdIn('D');
  });

  testWidgets('pop while the ad is moving to the pushed screen', (
    tester,
  ) async {
    final navigator = await _open(tester, _nativeScreen('A'));
    for (var popAfter = 0; popAfter < 4; popAfter++) {
      navigator.currentState!.push(_route(_nativeScreen('B')));
      await _frames(tester, 'push B', count: popAfter);
      navigator.currentState!.pop();
      await _frames(tester, 'pop after $popAfter frames');
      _expectAdIn('A');
    }
  });

  testWidgets('a transparent route over a screen with the placement', (
    tester,
  ) async {
    final navigator = await _open(tester, _nativeScreen('A'));
    navigator.currentState!.push(
      PageRouteBuilder<void>(
        opaque: false,
        pageBuilder: (_, _, _) => _nativeScreen('B'),
      ),
    );
    await _frames(tester, 'push transparent B');
    _expectAdIn('B');

    navigator.currentState!.pop();
    await _frames(tester, 'pop transparent B');
    _expectAdIn('A');
  });

  testWidgets('refresh while both screens exist', (tester) async {
    final navigator = await _open(tester, _nativeScreen('A'));
    navigator.currentState!.push(_route(_nativeScreen('B')));
    await _frames(tester, 'push B');

    // Như refresh_ms: xoá ad, cả 2 AdsNative tải ad mới cùng lúc.
    await CoreAds.clear(_native);
    await _waitForAd(tester, 'refresh');
    _expectAdIn('B');

    navigator.currentState!.pop();
    await _frames(tester, 'pop B');
    _expectAdIn('A');
  });

  testWidgets('collapsible native: collapse on A, push B, pop', (tester) async {
    final navigator = await _open(
      tester,
      _collapsibleScreen('A'),
      placement: _collapsible,
    );
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await _frames(tester, 'collapse A');

    navigator.currentState!.push(_route(_collapsibleScreen('B')));
    await _frames(tester, 'push B');
    _expectAdIn('B');

    navigator.currentState!.pop();
    await _frames(tester, 'pop B');
    _expectAdIn('A');
  });
}

MaterialPageRoute<void> _route(Widget screen) =>
    MaterialPageRoute<void>(builder: (_) => screen);

Widget _nativeScreen(String name) => Scaffold(
  key: ValueKey(name),
  appBar: AppBar(title: Text('Screen $name')),
  body: const Column(children: [AdsNative(placement: _native, height: 140)]),
);

Widget _collapsibleScreen(String name) => Scaffold(
  key: ValueKey(name),
  appBar: AppBar(title: Text('Screen $name')),
  body: const Column(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      AdsCollapsibleNative(
        nativePlacement: _collapsible,
        nativeHeight: 300,
        // Như CoreAdSlot: ad giữ trong cache khi rời màn.
        nativeClearOnDispose: false,
      ),
    ],
  ),
);

/// Mở màn đầu tiên và đợi ad thật hiện.
Future<GlobalKey<NavigatorState>> _open(
  WidgetTester tester,
  Widget home, {
  AdPlacement placement = _native,
}) async {
  final load = await CoreAds.load(placement);
  expect(load.isSuccess, isTrue, reason: 'native test ad did not load: $load');
  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(MaterialApp(navigatorKey: navigator, home: home));
  await _waitForAd(tester, 'open');
  return navigator;
}

/// Pump [count] frame thật (~16ms). Frame nào cũng phải không có lỗi trùng
/// AdWidget và có nhiều nhất 1 AdWidget trong cây.
Future<void> _frames(
  WidgetTester tester,
  String label, {
  int count = 45,
}) async {
  for (var frame = 0; frame < count; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull, reason: '$label, frame $frame');
    expect(
      _adWidget.evaluate().length,
      lessThanOrEqualTo(1),
      reason: '$label, frame $frame',
    );
  }
}

/// Đợi tới khi có đúng 1 AdWidget (tải ad thật qua mạng).
Future<void> _waitForAd(WidgetTester tester, String label) async {
  for (var i = 0; i < 40; i++) {
    await _frames(tester, label, count: 30);
    if (_adWidget.evaluate().length == 1) return;
  }
  fail('$label: no AdWidget after waiting for the test ad');
}

void _expectAdIn(String name) {
  expect(_adWidget, findsOneWidget);
  expect(
    find.descendant(
      of: find.byKey(ValueKey(name), skipOffstage: false),
      matching: _adWidget,
    ),
    findsOneWidget,
    reason: 'the ad should be on screen $name',
  );
}
