/// Nhận diện lượt cài từ quảng cáo bằng chuỗi Google Play Install Referrer,
/// như `InstallReferrerSource` của base Android. Đọc ngay trên máy ở lần mở
/// đầu, không phải chờ server Adjust:
/// - Google Ads: click quảng cáo Google (auto-tagging) gắn `gclid` (hoặc
///   `gbraid` / `wbraid` khi user hạn chế theo dõi). Google Ads không liên kết
///   với Adjust nên Adjust không gán được lượt cài này, chỉ đọc được ở đây.
/// - Mạng chạy qua link tracker Adjust (Mintegral, AppLovin, Unity…): Play giữ
///   `adjust_reftag` / `adjust_tracker`.
///
/// Chỉ bắt được lượt cài sau click; lượt cài view-through / khớp theo thiết bị
/// không có các tham số này, với chúng phải chờ attribution của Adjust.
abstract final class InstallReferrerSource {
  static const _googleAdsKeys = {'gclid', 'gbraid', 'wbraid'};
  static const _adjustKeys = {'adjust_reftag', 'adjust_tracker'};

  /// [referrer]: chuỗi của Play, vd `gclid=Cj0K...&utm_source=google` hoặc
  /// `utm_source=google-play&utm_medium=organic` (có thể còn mã hoá URL). True
  /// khi có một tham số Google Ads khác rỗng.
  static bool isGoogleAds(String? referrer) =>
      _hasAnyKey(referrer, _googleAdsKeys);

  /// True khi lượt cài đi qua link tracker của Adjust (`adjust_reftag` /
  /// `adjust_tracker` khác rỗng).
  static bool isAdjustTracker(String? referrer) =>
      _hasAnyKey(referrer, _adjustKeys);

  /// Lượt cài từ quảng cáo (Google Ads hoặc tracker Adjust).
  static bool isPaid(String? referrer) =>
      isGoogleAds(referrer) || isAdjustTracker(referrer);

  /// Nguồn để ghi log: `google_ads` / `adjust_tracker` / `none`.
  static String source(String? referrer) => isGoogleAds(referrer)
      ? 'google_ads'
      : isAdjustTracker(referrer)
      ? 'adjust_tracker'
      : 'none';

  static bool _hasAnyKey(String? referrer, Set<String> keys) {
    if (referrer == null || referrer.trim().isEmpty) return false;
    String decoded;
    try {
      decoded = Uri.decodeQueryComponent(referrer);
    } on ArgumentError {
      decoded = referrer;
    } on FormatException {
      decoded = referrer;
    }
    for (final pair in decoded.split(RegExp('[&?]'))) {
      final separator = pair.indexOf('=');
      final key = (separator < 0 ? pair : pair.substring(0, separator))
          .trim()
          .toLowerCase();
      final value = separator < 0 ? '' : pair.substring(separator + 1).trim();
      if (keys.contains(key) && value.isNotEmpty) return true;
    }
    return false;
  }
}
