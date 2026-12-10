import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Thử lại việc khởi tạo quảng cáo sau khi lỗi (xin đồng ý UMP, khởi tạo SDK).
///
/// Lịch thử lại, giống base Android:
/// - sau lần lỗi: thử lại sau [delays] (mặc định 2, 4 rồi 8 giây);
/// - hết lượt mà vẫn lỗi: chờ tới khi máy có mạng mới (tắt rồi bật mạng, đổi
///   Wi-Fi / 4G) thì chạy lại cả lịch trên;
/// - tới lượt mà app đang ở nền: để dành, thử ngay khi app quay lại.
///
/// [attempt] trả `true` khi khởi tạo xong; khi đó lịch dừng hẳn.
final class AdsInitRetry with WidgetsBindingObserver {
  AdsInitRetry({
    required this.attempt,
    Stream<List<ConnectivityResult>> Function()? connectivityChanges,
    this.delays = defaultDelays,
  }) : _connectivityChanges =
           connectivityChanges ?? (() => Connectivity().onConnectivityChanged);

  /// Khoảng chờ trước mỗi lần thử lại trong một lượt.
  static const defaultDelays = [
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
  ];

  final Future<bool> Function() attempt;
  final List<Duration> delays;
  final Stream<List<ConnectivityResult>> Function() _connectivityChanges;

  bool _active = false;
  bool _running = false;
  bool _due = false;
  bool _waitingForNetwork = false;
  int _nextDelay = 0;
  Timer? _timer;
  StreamSubscription<List<ConnectivityResult>>? _connectivity;
  Set<ConnectivityResult>? _network;

  /// Lịch thử lại đang chạy (chưa khởi tạo xong, chưa [stop]).
  bool get isActive => _active;

  /// Đang chờ có mạng mới vì đã hết lượt thử lại.
  @visibleForTesting
  bool get isWaitingForNetwork => _waitingForNetwork;

  /// Bắt đầu lượt thử lại sau một lần khởi tạo lỗi. Gọi lại khi đang chạy thì
  /// lượt đếm lại từ đầu.
  void start() {
    _timer?.cancel();
    _due = false;
    _waitingForNetwork = false;
    _nextDelay = 0;
    if (!_active) {
      _active = true;
      WidgetsBinding.instance.addObserver(this);
      // Theo dõi mạng ngay từ đầu: sự kiện đầu tiên (trạng thái hiện tại) tới
      // trong lúc đang đếm giờ nên chỉ được ghi lại, không gây thử lại.
      _connectivity = _connectivityChanges().listen(
        _onConnectivityChanged,
        onError: (Object _) {},
      );
    }
    _scheduleNext();
  }

  /// Dừng hẳn: huỷ hẹn giờ và thôi theo dõi mạng.
  void stop() {
    if (!_active) return;
    _active = false;
    _due = false;
    _waitingForNetwork = false;
    _timer?.cancel();
    _timer = null;
    _connectivity?.cancel();
    _connectivity = null;
    _network = null;
    WidgetsBinding.instance.removeObserver(this);
  }

  void _scheduleNext() {
    _timer?.cancel();
    if (_nextDelay >= delays.length) {
      _waitingForNetwork = true;
      return;
    }
    _timer = Timer(delays[_nextDelay++], _attempt);
  }

  Future<void> _attempt() async {
    _timer = null;
    if (!_active || _running) return;
    if (!_inForeground) {
      _due = true;
      return;
    }

    _running = true;
    bool initialized;
    try {
      initialized = await attempt();
    } catch (_) {
      initialized = false;
    }
    _running = false;
    if (!_active) return;
    if (initialized) {
      stop();
    } else {
      _scheduleNext();
    }
  }

  void _onConnectivityChanged(List<ConnectivityResult> results) {
    final network = {
      for (final result in results)
        if (result != ConnectivityResult.none) result,
    };
    final previous = _network;
    _network = network;
    if (network.isEmpty || setEquals(previous, network)) return;
    if (!_waitingForNetwork) return;

    _waitingForNetwork = false;
    _nextDelay = 0;
    unawaited(_attempt());
  }

  bool get _inForeground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !_due) return;
    _due = false;
    unawaited(_attempt());
  }
}
