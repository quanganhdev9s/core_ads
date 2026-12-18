import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../logging/ads_logger.dart';
import 'ads_network.dart';

/// Kết quả 1 lần kiểm internet.
enum AdsInternetCheckResult {
  /// Trả đúng trang "Success": ra internet.
  reachable,

  /// Lỗi mạng (DNS, kết nối), chuyển hướng hoặc trang khác (trang đăng nhập
  /// Wi-Fi): không ra internet.
  unreachable,

  /// Không xong trong hạn. Có thể là Wi-Fi treo, cũng có thể chỉ là máy đang
  /// bận (vd lúc mở app) hoặc mạng chậm.
  timedOut,

  /// Không kiểm được vì lý do khác (không phải lỗi mạng): coi như có mạng,
  /// không chặn quảng cáo chỉ vì không kiểm được.
  unknown,
}

/// Một lần kiểm internet, tối đa `timeout`.
typedef AdsInternetCheck =
    Future<AdsInternetCheckResult> Function(Duration timeout);

/// Địa chỉ iOS dùng để phát hiện Wi-Fi bắt đăng nhập. Ra được internet thì trả
/// 200 kèm trang có chữ "Success"; Wi-Fi bắt đăng nhập thì trả trang của nó.
final Uri appleCaptiveCheckUrl = Uri.parse(
  'http://captive.apple.com/hotspot-detect.html',
);

/// Kiểm internet bằng 1 request GET tới [url] (mặc định
/// [appleCaptiveCheckUrl]); [timeout] tính cả DNS, kết nối và đọc trả lời.
///
/// Ra internet khi trả 200 và nội dung có chữ "Success". Chuyển hướng, mã
/// khác, nội dung khác (trang đăng nhập Wi-Fi) hay lỗi mạng là không ra; quá
/// hạn là [AdsInternetCheckResult.timedOut]; lỗi khác (không phải lỗi mạng) là
/// không kiểm được.
Future<AdsInternetCheckResult> checkInternetReachable(
  Duration timeout, {
  Uri? url,
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final success = await _fetchSuccessPage(
      client,
      url ?? appleCaptiveCheckUrl,
    ).timeout(timeout);
    return success
        ? AdsInternetCheckResult.reachable
        : AdsInternetCheckResult.unreachable;
  } on TimeoutException {
    return AdsInternetCheckResult.timedOut;
  } on SocketException catch (error) {
    // Hết hạn kết nối (connectionTimeout) cũng báo bằng SocketException.
    return error.message.contains('timed out')
        ? AdsInternetCheckResult.timedOut
        : AdsInternetCheckResult.unreachable;
  } on HttpException {
    return AdsInternetCheckResult.unreachable;
  } on TlsException {
    return AdsInternetCheckResult.unreachable;
  } catch (_) {
    return AdsInternetCheckResult.unknown;
  } finally {
    // Quá hạn thì cắt luôn kết nối đang dở.
    client.close(force: true);
  }
}

Future<bool> _fetchSuccessPage(HttpClient client, Uri url) async {
  final request = await client.getUrl(url);
  request.followRedirects = false;
  final response = await request.close();
  if (response.statusCode != HttpStatus.ok) return false;
  final body = await response
      .transform(const Utf8Decoder(allowMalformed: true))
      .join();
  return body.contains('Success');
}

/// Trạng thái mạng hai mức trên iOS. iOS không cho app đọc "mạng đã được xác
/// nhận ra internet" như `NET_CAPABILITY_VALIDATED` của Android, nên package tự
/// kiểm:
/// - `hasInternet`: theo đường mạng của hệ thống ([paths], từ
///   `connectivity_plus` / `NWPathMonitor`);
/// - `isOnline`: theo kết quả [check] gần nhất, tối đa [timeout] mỗi lần.
///
/// Kiểm khi:
/// - có đường mạng lần đầu (lúc bắt đầu nghe) và mỗi khi đường mạng đổi (bật /
///   tắt Wi-Fi, dữ liệu di động, đổi Wi-Fi);
/// - lần kiểm trước không ra internet: thử lại theo [retryDelays] (giá trị
///   cuối lặp lại) cho tới khi ra hoặc đường mạng đổi, vì đăng nhập Wi-Fi xong
///   không làm đường mạng đổi. Ngừng thử khi app vào nền;
/// - app quay lại ([AppLifecycleState.resumed]) mà đang không ra internet,
///   hoặc lần kiểm ra internet gần nhất đã cũ hơn [freshFor].
///
/// Lỗi rõ ràng ([AdsInternetCheckResult.unreachable]) chuyển sang không ra
/// internet ngay. Quá hạn lúc đang coi là có mạng thì kiểm lại ngay 1 lần, quá
/// hạn 2 lần liên tiếp mới chuyển: lần kiểm đầu lúc mở app hay quá 1 giây vì
/// máy đang bận và DNS chưa có sẵn, không được làm Splash mất ad.
///
/// Trong lúc chờ kết quả, `isOnline` giữ giá trị cũ: lúc bắt đầu là có mạng
/// (Splash không bị bỏ ad chỉ vì chưa kiểm xong), vừa có mạng lại sau khi mất
/// thì là chưa ra internet.
final class AdsIosNetworkSource {
  /// Tạo nguồn. [lifecycle] là trạng thái vòng đời của app.
  AdsIosNetworkSource({
    required this.paths,
    required this.lifecycle,
    this.check = checkInternetReachable,
    this.timeout = defaultTimeout,
    this.retryDelays = defaultRetryDelays,
    this.freshFor = defaultFreshFor,
    this.logger = const AdsLogger(enabled: false),
  }) : assert(retryDelays.isNotEmpty);

  /// Hạn mỗi lần kiểm.
  static const defaultTimeout = Duration(seconds: 1);

  /// Khoảng chờ giữa các lần thử lại khi không ra internet.
  static const defaultRetryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 16),
    Duration(seconds: 30),
  ];

  /// Kết quả "ra internet" còn dùng được bao lâu khi app quay lại.
  static const defaultFreshFor = Duration(seconds: 30);

  /// Đường mạng của hệ thống; danh sách chỉ có [ConnectivityResult.none] (hoặc
  /// rỗng) là mất mạng.
  final Stream<List<ConnectivityResult>> paths;

  /// Vòng đời của app.
  final Stream<AppLifecycleState> lifecycle;

  /// Cách kiểm internet.
  final AdsInternetCheck check;

  /// Hạn mỗi lần kiểm.
  final Duration timeout;

  /// Khoảng chờ giữa các lần thử lại.
  final List<Duration> retryDelays;

  /// Xem [defaultFreshFor].
  final Duration freshFor;

  /// Log kết quả kiểm.
  final AdsLogger logger;

  late final StreamController<AdsNetworkStatus> _controller =
      StreamController<AdsNetworkStatus>(onListen: _listen, onCancel: _cancel);
  StreamSubscription<List<ConnectivityResult>>? _pathSubscription;
  StreamSubscription<AppLifecycleState>? _lifecycleSubscription;
  Set<ConnectivityResult>? _path;
  bool _online = true;
  // Tăng mỗi khi đường mạng đổi: kết quả của lần kiểm cũ bị bỏ.
  int _generation = 0;
  int? _checkingGeneration;
  int _failures = 0;
  bool _timedOutOnce = false;
  bool _foreground = true;
  bool _fresh = false;
  Timer? _retryTimer;
  Timer? _freshTimer;

  /// Trạng thái mạng; nghe được 1 lần.
  Stream<AdsNetworkStatus> get statuses => _controller.stream;

  bool get _connected => _path?.isNotEmpty ?? false;

  void _listen() {
    _pathSubscription = paths.listen(_onPath, onError: (Object _) {});
    _lifecycleSubscription = lifecycle.listen(_onLifecycle);
  }

  void _cancel() {
    _generation++;
    _retryTimer?.cancel();
    _freshTimer?.cancel();
    unawaited(_pathSubscription?.cancel());
    unawaited(_lifecycleSubscription?.cancel());
  }

  void _onPath(List<ConnectivityResult> results) {
    final path = results
        .where((result) => result != ConnectivityResult.none)
        .toSet();
    final previous = _path;
    if (previous != null && setEquals(previous, path)) return;
    _path = path;
    _generation++;
    _checkingGeneration = null;
    _failures = 0;
    _timedOutOnce = false;
    _retryTimer?.cancel();
    _freshTimer?.cancel();
    _fresh = false;
    if (path.isEmpty) _online = false;
    _emit();
    unawaited(_runCheck());
  }

  void _onLifecycle(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _foreground = true;
        if (!_online || !_fresh) {
          _failures = 0;
          unawaited(_runCheck());
        }
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _foreground = false;
        _retryTimer?.cancel();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _runCheck() async {
    final generation = _generation;
    if (!_connected || _checkingGeneration == generation) return;
    _retryTimer?.cancel();
    _checkingGeneration = generation;
    final stopwatch = Stopwatch()..start();
    AdsInternetCheckResult result;
    try {
      result = await check(timeout);
    } catch (_) {
      result = AdsInternetCheckResult.unknown;
    }
    if (generation != _generation) return;
    _checkingGeneration = null;
    final confirmTimeout =
        result == AdsInternetCheckResult.timedOut && _online && !_timedOutOnce;
    logger.log(
      'network check: ${switch (result) {
        AdsInternetCheckResult.reachable => 'internet reachable',
        AdsInternetCheckResult.unreachable => 'no internet',
        AdsInternetCheckResult.timedOut when confirmTimeout => 'timed out, checking again',
        AdsInternetCheckResult.timedOut => 'timed out, no internet',
        AdsInternetCheckResult.unknown => 'unknown, treated as online',
      }} (${stopwatch.elapsedMilliseconds} ms)',
    );
    if (confirmTimeout) {
      _timedOutOnce = true;
      unawaited(_runCheck());
      return;
    }
    _timedOutOnce = false;
    final online = switch (result) {
      AdsInternetCheckResult.reachable ||
      AdsInternetCheckResult.unknown => true,
      AdsInternetCheckResult.unreachable ||
      AdsInternetCheckResult.timedOut => false,
    };
    if (online) {
      _failures = 0;
      _fresh = true;
      _freshTimer?.cancel();
      _freshTimer = Timer(freshFor, () => _fresh = false);
    } else if (_foreground) {
      final delay = retryDelays[math.min(_failures, retryDelays.length - 1)];
      _failures++;
      _retryTimer = Timer(delay, () => unawaited(_runCheck()));
    }
    if (online != _online) {
      _online = online;
      _emit();
    }
  }

  AdsNetworkStatus? _emitted;

  void _emit() {
    final status = AdsNetworkStatus(hasInternet: _connected, isOnline: _online);
    if (status == _emitted) return;
    _emitted = status;
    _controller.add(status);
  }
}
