import 'dart:async';

import 'package:flutter/widgets.dart';

/// Theo dõi một lần hiện quảng cáo toàn màn (inter, App Open) sau khi gọi show.
///
/// Adapter mediation lỗi có thể nhận lệnh show (thậm chí báo đã hiện) mà
/// không có gì phủ lên app, và cũng không bao giờ báo đóng. Không xử lý thì
/// luồng toàn màn và khoá toàn màn bị giữ mãi, mọi quảng cáo toàn màn sau đó
/// bị bỏ qua. Sau [timeout] (mặc định 5 giây, như base Android) mà chưa thấy
/// quảng cáo phủ màn thì gọi [onNotCovered] để coi như không hiện được.
///
/// Coi là đã phủ khi:
/// - app rời trạng thái `resumed` (màn quảng cáo che màn Flutter làm app
///   chuyển sang inactive / paused), hoặc
/// - SDK báo impression ([markCovered]).
///
/// Lúc bắt đầu mà app đã không ở `resumed` (đang ở nền) thì không can thiệp.
final class FullscreenCoverWatch with WidgetsBindingObserver {
  FullscreenCoverWatch({
    required this.onNotCovered,
    this.timeout = defaultTimeout,
  });

  /// Mức chờ của base Android (`SHOW_TIMEOUT_MS`).
  static const defaultTimeout = Duration(seconds: 5);

  final VoidCallback onNotCovered;
  final Duration timeout;

  Timer? _timer;
  bool _covered = false;
  bool _watching = false;

  /// Bắt đầu đếm giờ; gọi ngay sau khi gọi show của SDK.
  void start() {
    if (_watching) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    _watching = true;
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer(timeout, _check);
  }

  /// SDK báo impression: quảng cáo đã lên màn.
  void markCovered() => _covered = true;

  /// Thôi theo dõi (quảng cáo đã đóng hoặc báo lỗi).
  void stop() {
    if (!_watching) return;
    _watching = false;
    _timer?.cancel();
    _timer = null;
    WidgetsBinding.instance.removeObserver(this);
  }

  void _check() {
    _timer = null;
    final covered = _covered;
    stop();
    if (!covered) onNotCovered();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _covered = true;
  }
}
