import 'package:flutter/foundation.dart';

/// Dòng thời gian nhận diện user (nguồn user, máy test, chọn bộ quảng cáo) để
/// xem luồng trên màn Overview. Chỉ phục vụ example.
///
/// Gồm 2 nguồn, mốc tính từ lúc mở app:
/// - bước của app: [DemoAdsController] ghi bằng [app];
/// - log debug của package (`[App Ads] audience: …`, `native_check: …`), chép
///   lại bằng [onPrint] (main() chuyển mọi `print` qua đây).
class DemoAudienceTimeline extends ChangeNotifier {
  DemoAudienceTimeline._();

  static final instance = DemoAudienceTimeline._();

  final Stopwatch _clock = Stopwatch()..start();
  final List<String> _entries = [];

  /// Các dòng theo thứ tự thời gian.
  List<String> get entries => List.unmodifiable(_entries);

  /// Bước do app làm.
  void app(String message) => _add('app', message);

  /// Bước do package làm, app chỉ quan sát được (vd kết quả đọc lưu).
  void package(String message) => _add('pkg', message);

  /// Dòng `print` của app: chỉ giữ log nhận diện user của package.
  void onPrint(String line) {
    const prefix = '[App Ads] ';
    if (!line.startsWith(prefix)) return;
    final message = line.substring(prefix.length);
    if (message.startsWith('audience: ')) {
      _add('pkg', message.substring('audience: '.length));
    } else if (message.startsWith('native_check: ') ||
        message.contains('reused native_check ad')) {
      _add('pkg', message);
    }
  }

  void _add(String source, String message) {
    final ms = _clock.elapsedMilliseconds.toString().padLeft(6);
    _entries.add('+$ms ms [$source] $message');
    if (_entries.length > 60) _entries.removeAt(0);
    notifyListeners();
  }
}
