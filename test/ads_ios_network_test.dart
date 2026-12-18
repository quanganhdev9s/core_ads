import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:core_ads/src/core/network/ads_internet_check.dart';
import 'package:core_ads/src/core/network/ads_network.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const wifi = [ConnectivityResult.wifi];
  const mobile = [ConnectivityResult.mobile];
  const none = [ConnectivityResult.none];

  testWidgets('starts online, then no internet after a failed 1 s check', (
    tester,
  ) async {
    final network = _Harness();
    network.paths.add(wifi);
    await tester.pump();
    expect(network.statuses, [AdsNetworkStatus.online]);
    expect(network.checks.timeouts, [const Duration(seconds: 1)]);

    network.checks.answer(_unreachable);
    await tester.pump();
    expect(network.statuses.last, AdsNetworkStatus.noInternet);
    network.dispose();
  });

  testWidgets('a passing check keeps online and sends no new status', (
    tester,
  ) async {
    final network = _Harness();
    network.paths.add(wifi);
    await tester.pump();
    network.checks.answer(_reachable);
    await tester.pump();
    expect(network.statuses, [AdsNetworkStatus.online]);
    network.dispose();
  });

  testWidgets('one timeout while online checks again at once', (tester) async {
    final network = _Harness();
    network.paths.add(wifi);
    await tester.pump();
    network.checks.answer(_timedOut);
    await tester.pump();
    expect(network.checks.count, 2, reason: 'checked again without delay');
    expect(network.statuses, [AdsNetworkStatus.online]);

    // Lần sau qua (vd lần đầu chậm vì app đang mở): vẫn có mạng.
    network.checks.answer(_reachable);
    await tester.pump();
    expect(network.statuses, [AdsNetworkStatus.online]);

    // Quá hạn lại từ đầu: lại được kiểm thêm 1 lần.
    network.paths.add(mobile);
    await tester.pump();
    network.checks.answer(_timedOut);
    await tester.pump();
    expect(network.checks.count, 4);
    expect(network.statuses, [AdsNetworkStatus.online]);
    network.dispose();
  });

  testWidgets('two timeouts in a row mean no internet, then normal retries', (
    tester,
  ) async {
    final network = _Harness();
    network.paths.add(wifi);
    await tester.pump();
    network.checks.answer(_timedOut);
    await tester.pump();
    network.checks.answer(_timedOut);
    await tester.pump();
    expect(network.statuses.last, AdsNetworkStatus.noInternet);
    expect(network.checks.count, 2);

    // Đang không ra internet: quá hạn chỉ là 1 lần trượt, thử lại sau 2 giây.
    await tester.pump(const Duration(seconds: 2));
    expect(network.checks.count, 3);
    network.checks.answer(_timedOut);
    await tester.pump();
    expect(network.checks.count, 3);
    await tester.pump(const Duration(seconds: 4));
    expect(network.checks.count, 4);
    network.dispose();
  });

  testWidgets('a clear failure means no internet without a second check', (
    tester,
  ) async {
    final network = _Harness();
    network.paths.add(wifi);
    await tester.pump();
    network.checks.answer(_unreachable);
    await tester.pump();
    expect(network.statuses.last, AdsNetworkStatus.noInternet);
    expect(network.checks.count, 1);
    network.dispose();
  });

  testWidgets('starting without a network is offline and checks nothing', (
    tester,
  ) async {
    final network = _Harness();
    network.paths.add(none);
    await tester.pump();
    expect(network.statuses, [AdsNetworkStatus.offline]);
    expect(network.checks.count, 0);
    network.dispose();
  });

  testWidgets('retries after 2, 4, 8, 16, 30, 30 s until a check passes', (
    tester,
  ) async {
    final network = _Harness();
    network.paths.add(wifi);
    await tester.pump();
    network.checks.answer(_unreachable);
    await tester.pump();

    for (final seconds in [2, 4, 8, 16, 30, 30]) {
      final before = network.checks.count;
      await tester.pump(Duration(seconds: seconds) - _ms);
      expect(network.checks.count, before, reason: 'before $seconds s');
      await tester.pump(_ms);
      expect(network.checks.count, before + 1, reason: 'at $seconds s');
      network.checks.answer(_unreachable);
      await tester.pump();
    }
    expect(network.statuses.last, AdsNetworkStatus.noInternet);

    await tester.pump(const Duration(seconds: 30));
    network.checks.answer(_reachable);
    await tester.pump();
    expect(network.statuses.last, AdsNetworkStatus.online);
    final count = network.checks.count;
    await tester.pump(const Duration(minutes: 5));
    expect(network.checks.count, count);
    network.dispose();
  });

  testWidgets('a path change checks again and drops the old result', (
    tester,
  ) async {
    final network = _Harness();
    network.paths.add(wifi);
    await tester.pump();
    network.paths.add(mobile);
    await tester.pump();
    expect(network.checks.count, 2);

    network.checks.answerAt(0, _unreachable);
    await tester.pump();
    expect(network.statuses, [AdsNetworkStatus.online]);

    network.checks.answerAt(1, _reachable);
    await tester.pump();
    network.paths.add(mobile);
    await tester.pump();
    expect(network.checks.count, 2, reason: 'same path, no new check');
    expect(network.statuses, [AdsNetworkStatus.online]);
    network.dispose();
  });

  testWidgets(
    'losing the network is offline at once; back online after a check',
    (tester) async {
      final network = _Harness();
      network.paths.add(wifi);
      await tester.pump();
      network.checks.answer(_reachable);
      await tester.pump();

      network.paths.add(none);
      await tester.pump();
      expect(network.statuses.last, AdsNetworkStatus.offline);
      expect(network.checks.count, 1);

      network.paths.add(wifi);
      await tester.pump();
      expect(network.statuses.last, AdsNetworkStatus.noInternet);
      expect(network.checks.count, 2);
      network.checks.answer(_reachable);
      await tester.pump();
      expect(network.statuses.last, AdsNetworkStatus.online);
      network.dispose();
    },
  );

  testWidgets('a check that cannot run counts as online, with no retry', (
    tester,
  ) async {
    final network = _Harness();
    network.paths.add(wifi);
    await tester.pump();
    network.checks.answer(AdsInternetCheckResult.unknown);
    await tester.pump();
    expect(network.statuses, [AdsNetworkStatus.online]);

    network.paths.add(mobile);
    await tester.pump();
    network.checks.fail(StateError('not supported'));
    await tester.pump();
    expect(network.statuses, [AdsNetworkStatus.online]);
    await tester.pump(const Duration(minutes: 1));
    expect(network.checks.count, 2);
    network.dispose();
  });

  testWidgets(
    'resume checks when there is no internet or the result is over 30 s old',
    (tester) async {
      final network = _Harness();
      network.paths.add(wifi);
      await tester.pump();
      network.checks.answer(_reachable);
      await tester.pump();

      // Vừa kiểm xong (vd đóng 1 ad toàn màn): không kiểm lại.
      network.lifecycle
        ..add(AppLifecycleState.inactive)
        ..add(AppLifecycleState.resumed);
      await tester.pump();
      expect(network.checks.count, 1);

      await tester.pump(const Duration(seconds: 30));
      network.lifecycle
        ..add(AppLifecycleState.hidden)
        ..add(AppLifecycleState.paused);
      await tester.pump();
      network.lifecycle.add(AppLifecycleState.resumed);
      await tester.pump();
      expect(network.checks.count, 2);
      network.checks.answer(_unreachable);
      await tester.pump();
      expect(network.statuses.last, AdsNetworkStatus.noInternet);

      // Vào nền: ngừng thử lại.
      network.lifecycle.add(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 1));
      expect(network.checks.count, 2);

      // Quay lại mà đang không ra internet: kiểm ngay.
      network.lifecycle.add(AppLifecycleState.resumed);
      await tester.pump();
      expect(network.checks.count, 3);
      network.checks.answer(_reachable);
      await tester.pump();
      expect(network.statuses.last, AdsNetworkStatus.online);
      network.dispose();
    },
  );
}

const _ms = Duration(milliseconds: 1);
const _reachable = AdsInternetCheckResult.reachable;
const _unreachable = AdsInternetCheckResult.unreachable;
const _timedOut = AdsInternetCheckResult.timedOut;

final class _Harness {
  _Harness() {
    _subscription = AdsIosNetworkSource(
      paths: paths.stream,
      lifecycle: lifecycle.stream,
      check: checks.call,
    ).statuses.listen(statuses.add);
  }

  final paths = StreamController<List<ConnectivityResult>>();
  final lifecycle = StreamController<AppLifecycleState>();
  final checks = _Checks();
  final statuses = <AdsNetworkStatus>[];
  late final StreamSubscription<AdsNetworkStatus> _subscription;

  // Không await: future huỷ nghe nằm ở zone gốc, đồng hồ giả của testWidgets
  // không chạy tới nên await sẽ treo. Hẹn giờ đã huỷ ngay trong lệnh này.
  void dispose() => unawaited(_subscription.cancel());
}

final class _Checks {
  final _calls = <Completer<AdsInternetCheckResult>>[];
  final timeouts = <Duration>[];

  int get count => _calls.length;

  Future<AdsInternetCheckResult> call(Duration timeout) {
    timeouts.add(timeout);
    final call = Completer<AdsInternetCheckResult>();
    _calls.add(call);
    return call.future;
  }

  void answer(AdsInternetCheckResult result) => _calls.last.complete(result);

  void answerAt(int index, AdsInternetCheckResult result) =>
      _calls[index].complete(result);

  void fail(Object error) => _calls.last.completeError(error);
}
