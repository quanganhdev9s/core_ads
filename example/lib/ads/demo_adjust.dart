import 'package:adjust_sdk/adjust.dart';
import 'package:adjust_sdk/adjust_config.dart';
import 'package:flutter/foundation.dart';

/// Adjust của example: khởi tạo đầu tiên trong `main()` (trước mọi await), giữ
/// `network` của attribution mới nhất và chuyển cho controller quảng cáo khi
/// controller có mặt ([listen]).
///
/// Chạy với `--dart-define=ADJUST_APP_TOKEN=<token>` (token của app trên
/// dashboard Adjust). Không có token thì không khởi tạo Adjust: package chỉ
/// dựa vào Install Referrer, chip Marketing user ở Overview vẫn giả lập được.
abstract final class DemoAdjust {
  static const appToken = String.fromEnvironment('ADJUST_APP_TOKEN');

  /// Có Adjust: truyền vào `adjustEnabled` của controller để Splash lần cài
  /// đầu chờ attribution.
  static bool get enabled => appToken.isNotEmpty;

  static bool _started = false;
  static String? _network;
  static ValueChanged<String?>? _listener;

  /// `network` của attribution gần nhất (null = chưa có).
  static String? get network => _network;

  /// Nơi nhận các attribution về từ giờ (controller quảng cáo của example).
  /// Attribution về trước đó vẫn giữ ở [network]: controller mới đọc từ đó.
  static void listen(ValueChanged<String?>? listener) => _listener = listener;

  /// Khởi tạo Adjust (bỏ qua nếu không có token hoặc đã khởi tạo). Gọi ở đầu
  /// `main()`, ngay sau khi có binding
  /// (`WidgetsFlutterBinding.ensureInitialized()`).
  static void start() {
    if (!enabled || _started) return;
    _started = true;
    final config =
        AdjustConfig(
            appToken,
            // Cấu hình của app: debug ghi vào sandbox, release vào production.
            kReleaseMode
                ? AdjustEnvironment.production
                : AdjustEnvironment.sandbox,
          )
          ..logLevel = kReleaseMode ? null : AdjustLogLevel.verbose
          // Server Adjust trả attribution (lần đầu hoặc khi đổi).
          ..attributionCallback = (attribution) =>
              _deliver(attribution.network);
    Adjust.initSdk(config);
    // Lần mở sau SDK đã lưu attribution, callback không gọi lại: đọc bản
    // đã lưu. Không await, package tự chờ ở Splash.
    Adjust.getAttribution().then(
      (attribution) => _deliver(attribution.network),
      onError: (Object error) =>
          debugPrint('[DemoAdjust] getAttribution failed: $error'),
    );
  }

  static void _deliver(String? network) {
    if (network == null || network.trim().isEmpty) return;
    _network = network;
    _listener?.call(network);
  }
}
