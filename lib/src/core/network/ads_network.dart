import 'dart:async';
import 'dart:io' show Platform;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../logging/ads_logger.dart';
import 'ads_internet_check.dart';

/// Trạng thái mạng cho quyết định tải / chờ quảng cáo, hai mức như
/// `NetworkState` của base Android.
@immutable
final class AdsNetworkStatus {
  /// Tạo trạng thái mạng. [isOnline] chỉ đúng khi [hasInternet] đúng.
  const AdsNetworkStatus({required bool hasInternet, required bool isOnline})
    : hasInternet = hasInternet,
      isOnline = hasInternet && isOnline;

  /// Có mạng, đã được xác nhận ra internet.
  static const online = AdsNetworkStatus(hasInternet: true, isOnline: true);

  /// Mất mạng hẳn: chế độ máy bay, tắt cả Wi-Fi lẫn dữ liệu.
  static const offline = AdsNetworkStatus(hasInternet: false, isOnline: false);

  /// Có đường mạng mà chưa được xác nhận ra internet: Wi-Fi không ra
  /// internet, Wi-Fi bắt đăng nhập, hoặc máy không xác nhận được.
  static const noInternet = AdsNetworkStatus(
    hasInternet: true,
    isOnline: false,
  );

  /// Có đường mạng: Android là mạng mặc định có `NET_CAPABILITY_INTERNET`,
  /// iOS là `NWPath.status == .satisfied`. Sai nghĩa là chắc chắn mất mạng.
  ///
  /// Quyết định có gửi request không: chỉ chặn khi chắc chắn mất mạng, để máy
  /// có internet mà hệ thống không xác nhận được (ROM lạ, mạng chặn địa chỉ
  /// kiểm tra) vẫn tải được quảng cáo.
  final bool hasInternet;

  /// Mạng ra được internet: Android là `NET_CAPABILITY_VALIDATED` (hệ thống
  /// xác nhận); iOS không cho app đọc mức này nên package tự kiểm bằng 1
  /// request tới `captive.apple.com`, hạn 1 giây (xem [AdsIosNetworkSource]).
  ///
  /// Quyết định có bắt user chờ quảng cáo không, và ô banner / native có huỷ
  /// ad đang hiện để tải lại không: Wi-Fi không ra internet làm SDK treo tới
  /// hết giờ chứ không báo lỗi ngay.
  final bool isOnline;

  @override
  bool operator ==(Object other) =>
      other is AdsNetworkStatus &&
      other.hasInternet == hasInternet &&
      other.isOnline == isOnline;

  @override
  int get hashCode => Object.hash(hasInternet, isOnline);

  @override
  String toString() =>
      'AdsNetworkStatus(hasInternet: $hasInternet, isOnline: $isOnline)';
}

/// Giả lập mạng cho bản debug, như `debug.ads.ad_sim` của base Android. Bản
/// release luôn theo mạng thật.
enum AdsNetworkSimulation {
  /// Theo mạng thật.
  off,

  /// Mất mạng hẳn (như chế độ máy bay): không gửi request, không chờ ad.
  offline,

  /// Wi-Fi không ra internet: vẫn gửi request nhưng lượt tải treo
  /// [AdsNetwork.simulatedHang] rồi lỗi; không chờ ad.
  noInternet,
}

/// Nguồn trạng thái mạng dùng chung của package.
///
/// Đọc đồng bộ qua [hasInternet] / [isOnline]; báo listener mỗi khi trạng
/// thái đổi. Chưa đọc được trạng thái (chưa [start], kênh nền tảng lỗi, thiếu
/// quyền) thì coi là có mạng: không chặn quảng cáo chỉ vì không đọc được.
class AdsNetwork extends ChangeNotifier {
  AdsNetwork._();

  /// Nguồn dùng chung.
  static final AdsNetwork instance = AdsNetwork._();

  /// Lượt tải khi giả lập [AdsNetworkSimulation.noInternet] treo chừng này
  /// rồi lỗi, như SDK gặp Wi-Fi không ra internet.
  static const simulatedHang = Duration(seconds: 20);

  static const _channel = EventChannel('core_ads/network');

  AdsNetworkStatus _platform = AdsNetworkStatus.online;
  AdsNetworkStatus? _override;
  AdsNetworkSimulation _simulation = AdsNetworkSimulation.off;
  StreamSubscription<AdsNetworkStatus>? _subscription;

  /// Trạng thái hiện tại (đã tính giả lập / giá trị test).
  AdsNetworkStatus get status =>
      _override ??
      switch (_simulation) {
        AdsNetworkSimulation.off => _platform,
        AdsNetworkSimulation.offline => AdsNetworkStatus.offline,
        AdsNetworkSimulation.noInternet => AdsNetworkStatus.noInternet,
      };

  /// Xem [AdsNetworkStatus.hasInternet].
  bool get hasInternet => status.hasInternet;

  /// Xem [AdsNetworkStatus.isOnline].
  bool get isOnline => status.isOnline;

  /// Giả lập đang bật (chỉ bản debug).
  AdsNetworkSimulation get simulation => _simulation;

  /// Bật / tắt giả lập. Bản release bỏ qua mọi giá trị khác
  /// [AdsNetworkSimulation.off].
  set simulation(AdsNetworkSimulation value) {
    if (!kDebugMode && value != AdsNetworkSimulation.off) return;
    _change(() => _simulation = value);
  }

  /// Lượt tải phải giả lập treo rồi lỗi ([AdsNetworkSimulation.noInternet]).
  bool get simulatesHangingLoads =>
      _override == null && _simulation == AdsNetworkSimulation.noInternet;

  /// Bắt đầu theo dõi mạng thật; gọi nhiều lần được. Android đọc từ plugin
  /// của package (callback mạng mặc định); iOS lấy đường mạng từ
  /// `connectivity_plus` và tự kiểm internet ([AdsIosNetworkSource]), log kết
  /// quả kiểm qua [logger].
  void start({AdsLogger logger = const AdsLogger(enabled: false)}) {
    if (_subscription != null) return;
    final Stream<AdsNetworkStatus> source;
    if (kIsWeb) return;
    if (Platform.isAndroid) {
      source = _channel.receiveBroadcastStream().map(_parseAndroid);
    } else if (Platform.isIOS) {
      final lifecycle = StreamController<AppLifecycleState>();
      // Listener tự đăng ký với WidgetsBinding và sống suốt phiên, như
      // AdsNetwork.
      AppLifecycleListener(onStateChange: lifecycle.add);
      source = AdsIosNetworkSource(
        paths: _connectivityPaths(),
        lifecycle: lifecycle.stream,
        logger: logger,
      ).statuses;
    } else {
      return;
    }
    _subscription = source.listen(
      (status) {
        if (status != _platform) logger.log('network: $status');
        _change(() => _platform = status);
      },
      // Kênh lỗi: giữ giá trị cuối (mặc định là có mạng).
      onError: (Object _) {},
    );
  }

  /// Android gửi `{hasInternet, isOnline}`; thiếu trường thì coi là có.
  static AdsNetworkStatus _parseAndroid(Object? event) {
    if (event is! Map) return AdsNetworkStatus.online;
    return AdsNetworkStatus(
      hasInternet: event['hasInternet'] != false,
      isOnline: event['isOnline'] != false,
    );
  }

  /// iOS: đường mạng từ `connectivity_plus` (`NWPathMonitor`).
  static Stream<List<ConnectivityResult>> _connectivityPaths() async* {
    final connectivity = Connectivity();
    yield await connectivity.checkConnectivity();
    yield* connectivity.onConnectivityChanged;
  }

  void _change(VoidCallback update) {
    final before = status;
    update();
    if (status != before) notifyListeners();
  }

  /// Ép trạng thái cho test; null = bỏ ép.
  @visibleForTesting
  void debugOverride(AdsNetworkStatus? status) =>
      _change(() => _override = status);

  /// Đưa về mặc định cho test: bỏ ép, tắt giả lập, coi là có mạng.
  @visibleForTesting
  void debugReset() => _change(() {
    _override = null;
    _simulation = AdsNetworkSimulation.off;
    _platform = AdsNetworkStatus.online;
  });
}
