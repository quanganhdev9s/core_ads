import '../core/config/ad_placement.dart';

/// Service chuyển ad toàn màn đã tải (inter, App Open, reward, reward inter)
/// giữa hai placement cùng loại, không gửi request mới: placement chưa có ad
/// lấy ad chưa hiện của placement khác cùng chuỗi ID (như kho ad theo ID của
/// base Android), inter lặp lại lấy inter Splash về muộn.
abstract interface class FullScreenAdTransfer {
  /// Đưa ad đã tải của [from] sang [to]; ad đang có của [to] (nếu có) sang
  /// [from]. Sự kiện impression, click, doanh thu sau đó tính cho placement
  /// đang giữ ad; placement nhận ad được báo `onLoaded`. Trả false, không đổi
  /// gì, khi [from] không có ad hoặc hai placement khác loại.
  bool swapFullScreenAd({required AdPlacement from, required AdPlacement to});
}
