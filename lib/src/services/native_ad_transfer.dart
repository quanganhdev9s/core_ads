import '../core/config/ad_placement.dart';

/// Service đọc được headline của native đã tải và chuyển native đó sang
/// placement khác. Dùng cho `native_check`: đọc headline để nhận diện máy test,
/// rồi đưa ad cho placement app chỉ định dùng lại (như kho ad theo ID của base
/// Android).
abstract interface class NativeAdTransfer {
  /// Headline của native đang giữ cho [placement]; null khi không có ad hoặc
  /// không đọc được.
  Future<String?> nativeHeadline(AdPlacement placement);

  /// Chuyển native đã tải của [from] sang [to], vẽ lại bằng factory / style
  /// của [to] trên cùng view, không gửi request mới. Sự kiện impression,
  /// click, doanh thu sau đó tính cho [to]. Trả false (ad vẫn ở [from]) khi
  /// không chuyển được.
  Future<bool> transferNative({
    required AdPlacement from,
    required AdPlacement to,
  });
}
