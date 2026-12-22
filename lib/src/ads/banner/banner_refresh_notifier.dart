import '../../core/config/ad_placement.dart';
import '../../core/results/ad_failure.dart';

/// Kết quả một lượt SDK tự refresh banner đang hiện: [failure] null là refresh
/// thành công.
typedef BannerRefreshListener =
    void Function(AdPlacement placement, AdFailure? failure);

/// Báo nội bộ cho `AdsBanner` mỗi lượt SDK tự refresh banner (refresh bật trên
/// AdMob console). Trạng thái hiện tại đọc qua `CoreAds.bannerRefreshFailure`.
class BannerRefreshNotifier {
  BannerRefreshNotifier._();

  /// Notifier dùng chung.
  static final BannerRefreshNotifier instance = BannerRefreshNotifier._();

  final List<BannerRefreshListener> _listeners = [];

  /// Thêm listener.
  void addListener(BannerRefreshListener listener) {
    _listeners.add(listener);
  }

  /// Bỏ listener.
  void removeListener(BannerRefreshListener listener) {
    _listeners.remove(listener);
  }

  /// Báo kết quả refresh của [placement].
  void notify(AdPlacement placement, AdFailure? failure) {
    for (final listener in List.of(_listeners)) {
      listener(placement, failure);
    }
  }
}
