import 'package:core_ads/src/core/fullscreen/fullscreen_cover_watch.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('gives up after 5 s when nothing covers the app', (tester) async {
    var notCovered = 0;
    final watch = FullscreenCoverWatch(onNotCovered: () => notCovered++)
      ..start();

    await tester.pump(const Duration(milliseconds: 4999));
    expect(notCovered, 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(notCovered, 1);

    // Đã dừng: không gọi lại lần nữa.
    await tester.pump(const Duration(seconds: 10));
    expect(notCovered, 1);
    watch.stop();
  });

  testWidgets('leaving the resumed state counts as covered', (tester) async {
    var notCovered = 0;
    FullscreenCoverWatch(onNotCovered: () => notCovered++).start();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 6));
    expect(notCovered, 0);
  });

  testWidgets('an impression counts as covered', (tester) async {
    var notCovered = 0;
    FullscreenCoverWatch(onNotCovered: () => notCovered++)
      ..start()
      ..markCovered();

    await tester.pump(const Duration(seconds: 6));
    expect(notCovered, 0);
  });

  testWidgets('stop cancels the check (ad closed or failed)', (tester) async {
    var notCovered = 0;
    FullscreenCoverWatch(onNotCovered: () => notCovered++)
      ..start()
      ..stop();

    await tester.pump(const Duration(seconds: 6));
    expect(notCovered, 0);
  });

  testWidgets('does nothing when started in the background', (tester) async {
    var notCovered = 0;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    FullscreenCoverWatch(onNotCovered: () => notCovered++).start();

    await tester.pump(const Duration(seconds: 6));
    expect(notCovered, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
}
