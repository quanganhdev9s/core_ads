import 'dart:async';

/// Click trên quảng cáo, theo key placement, cho phần trong package cần biết
/// mà không qua `AdsCallbacks.onClicked` của app (vd. native thu gọn được đếm
/// lại `open_ad_*` từ đầu khi trang quảng cáo mở). Không export.
abstract final class AdClickSignal {
  static final _controller = StreamController<String>.broadcast();

  /// Key placement của quảng cáo vừa được bấm.
  static Stream<String> get stream => _controller.stream;

  /// SDK báo quảng cáo của [placementKey] vừa được bấm.
  static void notify(String placementKey) => _controller.add(placementKey);
}
